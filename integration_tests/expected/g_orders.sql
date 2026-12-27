CREATE OR REPLACE PROPERTY GRAPH __DATASET__.g_orders
NODE TABLES (
  __DATASET__.fct_orders AS Orders KEY (order_id)
    PROPERTIES (
      order_id, order_date, customer_id, amount,
      MEASURE(SUM(amount)) AS total_amount
        OPTIONS (description = '注文金額の合計', synonyms = ['売上', '売上高']),
      MEASURE(COUNT(DISTINCT order_id)) AS order_count,
      MEASURE(SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0)))
        AS avg_order_value
    ),
  __DATASET__.dim_customers AS Customers KEY (customer_id)
    PROPERTIES (customer_id, customer_name, segment)
)
EDGE TABLES (
  __DATASET__.fct_orders AS OrdersCustomers KEY (order_id)
    SOURCE KEY (order_id) REFERENCES Orders (order_id)
    DESTINATION KEY (customer_id) REFERENCES Customers (customer_id)
    NO PROPERTIES
);
