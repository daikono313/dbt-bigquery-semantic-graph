-- Fails when a GQL query over the graph and a join over the tables return different rows.
with via_graph as (
  select referrer, referred, referred_on
  from GRAPH_TABLE(
    {{ ref('g_referrals') }}
    MATCH (a:Party)-[e:Referred]->(b:Customer)
    COLUMNS (a.customer_name as referrer, b.customer_name as referred, e.referred_on as referred_on)
  )
),

direct as (
  select a.customer_name as referrer, b.customer_name as referred, r.referred_on
  from {{ ref('referrals') }} as r
  join {{ ref('dim_customers') }} as a on a.customer_id = r.referrer_id
  join {{ ref('dim_customers') }} as b on b.customer_id = r.referred_id
)

(select 'only in graph' as side, * from via_graph except distinct select 'only in graph', * from direct)
union all
(select 'only in tables' as side, * from direct except distinct select 'only in tables', * from via_graph)
