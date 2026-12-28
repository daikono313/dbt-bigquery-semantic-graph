-- Fails when the stored graphs lack something the definitions declare, or expose something they exclude.
-- depends_on: {{ ref('g_orders') }}
-- depends_on: {{ ref('g_referrals') }}
with stored as (
  select property_graph_name as graph_name, concat(ddl, to_json_string(property_graph_metadata_json)) as content
  from `{{ target.database }}`.`{{ target.schema }}`.INFORMATION_SCHEMA.PROPERTY_GRAPHS
),

expected as (
  select 'g_orders' as graph_name, fragment, true as present
  from unnest([
    'One row per order.',
    'purchases',
    'DATE_TRUNC(order_date, MONTH) AS order_month',
    '注文金額の合計',
    '売上高',
    'JPY',
    'SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))',
    'tier'
  ]) as fragment
  union all
  select 'g_referrals', fragment, true
  from unnest(['A customer.', '"label":"Party"', '"name":"customer_name"', '"name":"referred_on"']) as fragment
  union all
  select 'g_referrals', '"name":"segment"', false
)

select expected.graph_name, expected.fragment, expected.present as should_be_present
from expected
left join stored using (graph_name)
where stored.content is null
  or (strpos(stored.content, expected.fragment) > 0) != expected.present
