select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount,
  AGG(Orders_order_count) as order_count,
  AGG(Orders_avg_order_value) as avg_order_value
from {{ dbt_bigquery_semantic_graph.graph_expand(ref('g_orders'), start_node='Orders') }}
group by segment
