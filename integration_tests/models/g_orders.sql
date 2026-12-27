{{ config(materialized='property_graph', static_analysis='off') }}

nodes:
  - table: "{{ ref('fct_orders') }}"
    alias: Orders
    key: [order_id]
    properties: [order_id, order_date, customer_id, amount]
    measures:
      - name: total_amount
        expr: SUM(amount)
  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: [customer_id]
    properties: [customer_id, customer_name, segment]

edges:
  - name: OrdersCustomers
    from: Orders
    to: Customers
    on: { customer_id: customer_id }
