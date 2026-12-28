{% call dbt_bigquery_semantic_graph.validated() %}
nodes:
  - table: "{{ ref('fct_orders') }}"
    alias: Order
    key: order_id
    labels: [Order, Select]
    properties:
      - order_id
      - customer_id
      - name: group
        expr: amount -- a comment after a property expression
    measures:
      - name: desc
        expr: SUM(`group`) -- a comment after a measure expression

  - table: "{{ ref('dim_customers') }}"
    alias: From
    key: customer_id
    properties:
      - customer_id
      - name: order
        expr: segment

edges:
  - name: Join
    from: Order
    to: From
    on: { customer_id: customer_id }
{% endcall %}
