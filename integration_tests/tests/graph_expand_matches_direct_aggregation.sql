-- Fails when a total read through GRAPH_EXPAND differs from a direct aggregation.
-- depends_on: {{ ref('g_orders') }}
with via_graph as (
  select
    Customers_segment as segment,
    AGG(Orders_total_amount) as total_amount
  from GRAPH_EXPAND("{{ target.schema }}.g_orders")
  group by segment
),

direct as (
  select
    c.segment,
    sum(o.amount) as total_amount
  from {{ ref('fct_orders') }} as o
  left join {{ ref('dim_customers') }} as c using (customer_id)
  group by 1
)

select
  coalesce(g.segment, d.segment) as segment,
  g.total_amount as graph_total,
  d.total_amount as direct_total
from via_graph as g
full join direct as d
  on coalesce(g.segment, '<null>') = coalesce(d.segment, '<null>')
where g.total_amount is distinct from d.total_amount
