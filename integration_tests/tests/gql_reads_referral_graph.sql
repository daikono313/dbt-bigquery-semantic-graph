-- Fails when a GQL query over the graph and a join over the tables return different pairs.
with via_graph as (
  select referrer, referred
  from GRAPH_TABLE(
    {{ ref('g_referrals') }}
    MATCH (a:Customer)-[:Referred]->(b:Customer)
    COLUMNS (a.customer_name as referrer, b.customer_name as referred)
  )
),

direct as (
  select a.customer_name as referrer, b.customer_name as referred
  from {{ ref('referrals') }} as r
  join {{ ref('dim_customers') }} as a on a.customer_id = r.referrer_id
  join {{ ref('dim_customers') }} as b on b.customer_id = r.referred_id
)

(select 'only in graph' as side, * from via_graph except distinct select 'only in graph', * from direct)
union all
(select 'only in tables' as side, * from direct except distinct select 'only in tables', * from via_graph)
