-- Fails when a description, synonym, extension or derived expression is missing from the stored graph.
-- depends_on: {{ ref('g_orders') }}
with stored as (
  select ddl
  from `{{ target.database }}`.`{{ target.schema }}`.INFORMATION_SCHEMA.PROPERTY_GRAPHS
  where property_graph_name = 'g_orders'
),

expected as (
  select fragment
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
)

select expected.fragment as missing_fragment
from expected
left join stored on true
where stored.ddl is null or strpos(stored.ddl, expected.fragment) = 0
