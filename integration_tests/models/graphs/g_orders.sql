{% call dbt_bigquery_semantic_graph.validated() %}
nodes:
  - table: "{{ ref('fct_orders') }}"
    alias: Orders
    key: order_id
    description: One row per order.
    synonyms: [purchases]
    properties:
      - order_id
      - order_date
      - customer_id
      - amount
      - name: order_month
        expr: DATE_TRUNC(order_date, MONTH)
        description: First day of the month of the order.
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
        description: Average amount per order.

  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: customer_id
    properties:
      - customer_id
      - customer_name
      - name: segment
        synonyms: [tier]

edges:
  - name: OrdersCustomers
    from: Orders
    to: Customers
    on: { customer_id: customer_id }
{% endcall %}
