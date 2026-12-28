-- Fails when the statement rendered from the definition below differs from the reference statement.
{%- set definition -%}
nodes:
  - table: "`p`.`d`.`fct_orders`"
    alias: Orders
    key: order_id
    description: One row per "order".
    synonyms: [purchases]
    properties:
      - order_id
      - amount
      - name: order_month
        expr: DATE_TRUNC(order_date, MONTH)
        description: Month of the order.
    measures:
      - name: total_amount
        expr: SUM(amount)
        description: 注文金額の合計
        synonyms: [売上, 売上高]
        extensions: { unit: JPY }
      - name: order_count
        expr: COUNT(DISTINCT order_id)
      - name: avg_order_value
        expr: SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))
  - table: "`p`.`d`.`dim_customers`"
    alias: Customers
    key: customer_id
    labels: [Customers, Party]
    description: A customer.
    properties_except: [email]
  - table: "`p`.`d`.`dim_stores`"
    alias: Stores
    key: store_id
  - table: "`p`.`d`.`order_lines`"
    alias: Lines
    key: [order_id, line_no]
    labels: [Item]
    properties: [order_id, line_no]
edges:
  - name: OrdersCustomers
    from: Orders
    to: Customers
    on: { customer_id: customer_id }
    description: The customer who placed the order.
  - name: Referred
    table: "`p`.`d`.`referrals`"
    key: [referrer_id, referred_id]
    source: { node: Customers, on: { referrer_id: customer_id } }
    destination: { node: Customers, on: { referred_id: customer_id } }
    properties: [referred_on]
  - name: Visited
    table: "`p`.`d`.`visits`"
    key: visit_id
    source: { node: Customers, on: { customer_id: customer_id } }
    destination: { node: Stores, on: { store_id: store_id } }
    properties: all
{%- endset -%}

{%- set reference -%}
CREATE OR REPLACE PROPERTY GRAPH `p`.`d`.`g`
NODE TABLES (
  `p`.`d`.`fct_orders` AS Orders KEY (order_id)
    DEFAULT LABEL OPTIONS (description = "One row per \"order\".", synonyms = ["purchases"])
    PROPERTIES (
      order_id,
      amount,
      DATE_TRUNC(order_date, MONTH) AS order_month OPTIONS (description = "Month of the order."),
      MEASURE(SUM(amount)) AS total_amount OPTIONS (description = "注文金額の合計", synonyms = ["売上", "売上高"], extensions = [("unit", "JPY")]),
      MEASURE(COUNT(DISTINCT order_id)) AS order_count,
      MEASURE(SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))) AS avg_order_value
    ),
  `p`.`d`.`dim_customers` AS Customers KEY (customer_id)
    DEFAULT LABEL OPTIONS (description = "A customer.")
    PROPERTIES ALL COLUMNS EXCEPT (email)
    LABEL Party
    PROPERTIES ALL COLUMNS EXCEPT (email),
  `p`.`d`.`dim_stores` AS Stores KEY (store_id)
    PROPERTIES ALL COLUMNS,
  `p`.`d`.`order_lines` AS Lines KEY (order_id, line_no)
    LABEL Item
    PROPERTIES (
      order_id,
      line_no
    )
)
EDGE TABLES (
  `p`.`d`.`fct_orders` AS OrdersCustomers KEY (order_id)
    SOURCE KEY (order_id) REFERENCES Orders (order_id)
    DESTINATION KEY (customer_id) REFERENCES Customers (customer_id)
    DEFAULT LABEL OPTIONS (description = "The customer who placed the order.")
    NO PROPERTIES,
  `p`.`d`.`referrals` AS Referred KEY (referrer_id, referred_id)
    SOURCE KEY (referrer_id) REFERENCES Customers (customer_id)
    DESTINATION KEY (referred_id) REFERENCES Customers (customer_id)
    PROPERTIES (
      referred_on
    ),
  `p`.`d`.`visits` AS Visited KEY (visit_id)
    SOURCE KEY (customer_id) REFERENCES Customers (customer_id)
    DESTINATION KEY (store_id) REFERENCES Stores (store_id)
    PROPERTIES ALL COLUMNS
)
{%- endset -%}

{%- set checked = dbt_bigquery_semantic_graph.check_property_graph(fromyaml(definition)) -%}
{%- set rendered = dbt_bigquery_semantic_graph.render_property_graph('`p`.`d`.`g`', checked['graph']) -%}
{%- set same = checked['errors'] | length == 0 and rendered.split() == reference.split() %}

{% if same -%}
select cast(null as string) as rendered, cast(null as string) as errors
limit 0
{%- else -%}
select
  {{ dbt_bigquery_semantic_graph._string_literal(rendered) }} as rendered,
  {{ dbt_bigquery_semantic_graph._string_literal(checked['errors'] | join(' | ')) }} as errors
{%- endif %}
