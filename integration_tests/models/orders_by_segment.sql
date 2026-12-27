-- depends_on: {{ ref('g_orders') }}
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from GRAPH_EXPAND("{{ target.schema }}.g_orders")
group by segment
