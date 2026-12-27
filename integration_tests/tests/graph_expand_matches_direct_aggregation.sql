-- Fails when a value read through GRAPH_EXPAND differs from a direct aggregation.
with via_graph as (
  select * from {{ ref('orders_by_segment') }}
),

direct as (
  select
    c.segment,
    sum(o.amount) as total_amount,
    count(distinct o.order_id) as order_count,
    safe_divide(sum(o.amount), count(distinct o.order_id)) as avg_order_value
  from {{ ref('fct_orders') }} as o
  left join {{ ref('dim_customers') }} as c using (customer_id)
  group by 1
)

select
  coalesce(g.segment, d.segment) as segment,
  g.total_amount as graph_total_amount,
  d.total_amount as direct_total_amount,
  g.order_count as graph_order_count,
  d.order_count as direct_order_count,
  g.avg_order_value as graph_avg_order_value,
  d.avg_order_value as direct_avg_order_value
from via_graph as g
full join direct as d
  on coalesce(g.segment, '<null>') = coalesce(d.segment, '<null>')
where g.total_amount is distinct from d.total_amount
  or g.order_count is distinct from d.order_count
  or g.avg_order_value is distinct from d.avg_order_value
