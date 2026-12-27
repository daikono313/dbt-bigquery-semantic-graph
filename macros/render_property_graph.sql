{#
  Renders a parsed graph definition into a CREATE OR REPLACE PROPERTY GRAPH statement.

  definition:
    nodes:
      - table: "{{ ref('fct_orders') }}"
        alias: Orders
        key: [order_id]
        properties: [order_id, amount]
        measures:
          - name: total_amount
            expr: SUM(amount)
    edges:
      - name: OrdersCustomers
        from: Orders
        to: Customers
        on: { customer_id: customer_id }
#}
{% macro render_property_graph(relation, definition) -%}
  {%- set nodes = definition.get('nodes', []) -%}
  {%- set edges = definition.get('edges', []) -%}
  {%- set by_alias = {} -%}
  {%- for node in nodes -%}
    {%- do by_alias.update({node['alias']: node}) -%}
  {%- endfor -%}

CREATE OR REPLACE PROPERTY GRAPH {{ relation }}
NODE TABLES (
  {%- for node in nodes %}
  {{ node['table'] }} AS {{ node['alias'] }} KEY ({{ node['key'] | join(', ') }})
    PROPERTIES (
      {{ node.get('properties', []) | join(', ') }}
      {%- for measure in node.get('measures', []) -%}
      ,
      MEASURE({{ measure['expr'] }}) AS {{ measure['name'] }}
      {%- endfor %}
    ){{ "," if not loop.last }}
  {%- endfor %}
)
{%- if edges %}
EDGE TABLES (
  {%- for edge in edges %}
  {%- set source = by_alias[edge['from']] %}
  {{ source['table'] }} AS {{ edge['name'] }} KEY ({{ source['key'] | join(', ') }})
    SOURCE KEY ({{ source['key'] | join(', ') }}) REFERENCES {{ edge['from'] }} ({{ source['key'] | join(', ') }})
    DESTINATION KEY ({{ edge['on'].keys() | join(', ') }}) REFERENCES {{ edge['to'] }} ({{ edge['on'].values() | join(', ') }})
    NO PROPERTIES{{ "," if not loop.last }}
  {%- endfor %}
)
{%- endif %}
{%- endmacro %}
