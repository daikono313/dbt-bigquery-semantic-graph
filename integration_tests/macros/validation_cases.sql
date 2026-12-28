{# expect: ok (no error), clean (no error, no warning), error, single_error (exactly one), warning or note. contains: text the message must include. #}
{% macro validation_cases() %}
  {%- set cases = [] -%}

  {%- set star -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, customer_id, amount], measures: [__MEASURES__]}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, segment]}
edges:
  - {from: Orders, to: Customers, on: {customer_id: customer_id}}
  {%- endset -%}

  {%- set measure_cases = [
    ['valid_sum', '{name: total, expr: "SUM(amount)"}', 'clean', ''],
    ['valid_keyword_inside_string', '{name: total, expr: "SUM(IF(CAST(customer_id AS STRING) = \'over where select\', amount, 0))"}', 'clean', ''],
    ['valid_expression_with_keywords', '{name: total, expr: "SUM(CASE WHEN amount IS NOT NULL AND customer_id IN (1, 2) THEN SAFE_CAST(amount AS FLOAT64) * 1.5 ELSE 0 END)"}', 'clean', ''],
    ['valid_comments_in_expression', '{name: total, expr: "SUM(amount) /* over where */ -- select quantity"}', 'clean', ''],
    ['column_not_in_properties', '{name: total, expr: "SUM(quantity * amount)"}', 'warning', '`quantity` is not a property of node `Orders`'],
    ['valid_derived', '{name: total, expr: "SUM(amount)"}, {name: n, expr: "COUNT(DISTINCT order_id)"}, {name: avg_amount, expr: "SAFE_DIVIDE(AGG(total), NULLIF(AGG(n), 0))"}', 'clean', ''],
    ['count_star', '{name: n, expr: "COUNT(*)"}', 'error', 'COUNT(*)'],
    ['count_literal', '{name: n, expr: "COUNT(1)"}', 'error', 'COUNT(<literal>)'],
    ['unsupported_aggregate', '{name: n, expr: "COUNTIF(amount > 0)"}', 'error', 'COUNTIF'],
    ['no_aggregate', '{name: n, expr: "amount * 2"}', 'error', 'must aggregate'],
    ['window_function', '{name: n, expr: "SUM(amount) OVER ()"}', 'error', 'window functions'],
    ['subquery', '{name: n, expr: "SUM(amount) / (SELECT MAX(amount) FROM t_orders)"}', 'error', 'subqueries'],
    ['where_clause', '{name: n, expr: "SUM(amount WHERE amount > 0)"}', 'error', '`WHERE`'],
    ['group_by', '{name: n, expr: "SUM(amount GROUP BY customer_id)"}', 'error', '`GROUP BY`'],
    ['agg_unknown_measure', '{name: n, expr: "AGG(nope) * 2"}', 'error', 'does not exist'],
    ['agg_distinct', '{name: total, expr: "SUM(amount)"}, {name: n, expr: "AGG(DISTINCT total)"}', 'error', '`DISTINCT`'],
    ['agg_cycle', '{name: a, expr: "AGG(b) + 1"}, {name: b, expr: "AGG(a) + 1"}', 'error', 'in a cycle'],
    ['measure_named_like_property', '{name: segment, expr: "SUM(amount)"}', 'error', 'already used by a property'],
    ['measure_named_twice', '{name: total, expr: "SUM(amount)"}, {name: TOTAL, expr: "MAX(amount)"}', 'error', 'already used by a measure'],
    ['duplicate_synonym', '{name: total, expr: "SUM(amount)", synonyms: [sales]}, {name: top, expr: "MAX(amount)", synonyms: [Sales]}', 'warning', 'is also used by'],
    ['non_ascii_name', '{name: 売上, expr: "SUM(amount)"}', 'warning', 'ASCII'],
    ['unknown_measure_key', '{name: total, expr: "SUM(amount)", desciption: typo}', 'error', 'unknown key `desciption`'],
  ] -%}
  {%- for case in measure_cases -%}
    {%- do cases.append({'name': case[0], 'yaml': star | replace('__MEASURES__', case[1]), 'expect': case[2], 'contains': case[3]}) -%}
  {%- endfor -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, customer_id, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, segment], measures: [{name: doubled, expr: "AGG(total) * 2"}]}
edges:
  - {from: Orders, to: Customers, on: {customer_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'agg_measure_of_another_node', 'yaml': yaml, 'expect': 'error', 'contains': 'measures of its own node'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, measures: [{name: total, expr: "SUM(amount)"}]}
  {%- endset -%}
  {%- do cases.append({'name': 'measures_without_properties', 'yaml': yaml, 'expect': 'error', 'contains': 'must list its `properties`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [{name: order_id, expr: order_id + 1}, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  {%- endset -%}
  {%- do cases.append({'name': 'property_named_like_key', 'yaml': yaml, 'expect': 'error', 'contains': 'name of a key column'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id}
  - {table: t_customers, alias: orders, key: customer_id}
  {%- endset -%}
  {%- do cases.append({'name': 'duplicate_alias', 'yaml': yaml, 'expect': 'error', 'contains': 'used more than once'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id}
  - {table: t_customers, alias: Customers, key: customer_id}
edges:
  - {name: Customers, from: Orders, to: Customers, on: {customer_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'edge_named_like_node', 'yaml': yaml, 'expect': 'error', 'contains': 'already used by node `Customers`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id}
edges:
  - {from: Orders, to: Customer, on: {customer_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'edge_to_unknown_node', 'yaml': yaml, 'expect': 'error', 'contains': 'is not the alias of a node'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, store_id, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  - {table: t_stores, alias: Stores, key: store_id, properties: [store_id, region_id]}
edges:
  - {from: Orders, to: Stores, on: {store_id: region_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'edge_not_on_target_key', 'yaml': yaml, 'expect': 'error', 'contains': 'must map to the key of node `Stores`'}) -%}

  {%- set cycle -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, customer_id, amount]__MEASURES__}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, last_order_id]}
edges:
  - {name: OrdersCustomers, from: Orders, to: Customers, on: {customer_id: customer_id}}
  - {name: CustomersOrders, from: Customers, to: Orders, on: {last_order_id: order_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'cycle_with_measures', 'yaml': cycle | replace('__MEASURES__', ', measures: [{name: total, expr: "SUM(amount)"}]'), 'expect': 'error', 'contains': 'form a cycle through Orders, Customers'}) -%}
  {%- do cases.append({'name': 'cycle_without_measures_is_allowed', 'yaml': cycle | replace('__MEASURES__', ''), 'expect': 'ok', 'contains': ''}) -%}
  {%- do cases.append({'name': 'cycle_with_checks_disabled_is_allowed', 'yaml': 'graph_expand_checks: false\n' ~ cycle | replace('__MEASURES__', ', measures: [{name: total, expr: "SUM(amount)"}]'), 'expect': 'ok', 'contains': ''}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_employees, alias: Employees, key: employee_id, properties: [employee_id, manager_id, salary], measures: [{name: payroll, expr: "SUM(salary)"}]}
edges:
  - {name: ReportsTo, from: Employees, to: Employees, on: {manager_id: employee_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'self_loop', 'yaml': yaml, 'expect': 'error', 'contains': 'form a cycle through Employees'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, customer_id, ship_customer_id, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, segment]}
edges:
  - {name: Billed, from: Orders, to: Customers, on: {customer_id: customer_id}}
  - {name: Shipped, from: Orders, to: Customers, on: {ship_customer_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'two_edges_into_one_node_are_allowed', 'yaml': yaml, 'expect': 'ok', 'contains': ''}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, segment]}
  {%- endset -%}
  {%- do cases.append({'name': 'multiple_roots', 'yaml': yaml, 'expect': 'note', 'contains': 'more than one root node: Orders, Customers'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id], measures: [{name: n, expr: "COUNT(customer_id)"}]}
edges:
  - name: Referred
    table: t_referrals
    key: [referrer_id, referred_id]
    source: {node: Customers, on: {referrer_id: customer_id}}
    destination: {node: Customers, on: {referred_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'edge_on_its_own_table_is_ignored', 'yaml': yaml, 'expect': 'warning', 'contains': 'GRAPH_EXPAND ignores this edge'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, properties: [order_id]}
  {%- endset -%}
  {%- do cases.append({'name': 'missing_key', 'yaml': yaml, 'expect': 'error', 'contains': '`key` is required'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, mesures: []}
  {%- endset -%}
  {%- do cases.append({'name': 'unknown_node_key', 'yaml': yaml, 'expect': 'error', 'contains': 'unknown key `mesures`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, labels: [Customers, Party], properties: [customer_id], description: A customer.}
  - {table: t_suppliers, alias: Suppliers, key: supplier_id, labels: [Party], properties: [{name: customer_id, expr: supplier_id}]}
  {%- endset -%}
  {%- do cases.append({'name': 'shared_label_with_same_properties_is_allowed', 'yaml': yaml, 'expect': 'ok', 'contains': ''}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, labels: [Party], properties: [customer_id]}
  - {table: t_suppliers, alias: Suppliers, key: supplier_id, labels: [Party], properties: [supplier_id]}
  {%- endset -%}
  {%- do cases.append({'name': 'shared_label_with_different_properties', 'yaml': yaml, 'expect': 'error', 'contains': 'must list the same properties'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, labels: [Party], description: A customer.}
  {%- endset -%}
  {%- do cases.append({'name': 'metadata_without_default_label', 'yaml': yaml, 'expect': 'error', 'contains': 'belong to the default label'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, labels: [Party, party]}
  {%- endset -%}
  {%- do cases.append({'name': 'label_listed_twice', 'yaml': yaml, 'expect': 'error', 'contains': 'listed more than once'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id], properties_except: [segment]}
  {%- endset -%}
  {%- do cases.append({'name': 'properties_and_properties_except', 'yaml': yaml, 'expect': 'error', 'contains': 'either `properties` or `properties_except`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties_except: [note], measures: [{name: total, expr: "SUM(amount)"}]}
  {%- endset -%}
  {%- do cases.append({'name': 'measures_with_properties_except', 'yaml': yaml, 'expect': 'error', 'contains': 'must list its `properties`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, descripton: typo, properties: [order_id, amount], measures: [{name: n, expr: "COUNT(*)"}, {name: half, expr: "AGG(total_sales) / 2"}]}
edges:
  - {from: Orders, to: Shop, on: {shop_id: shop_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'all_problems_at_once_unknown_key', 'yaml': yaml, 'expect': 'error', 'contains': 'unknown key `descripton`'}) -%}
  {%- do cases.append({'name': 'all_problems_at_once_edge', 'yaml': yaml, 'expect': 'error', 'contains': '`to: Shop` is not the alias of a node'}) -%}
  {%- do cases.append({'name': 'all_problems_at_once_count_star', 'yaml': yaml, 'expect': 'error', 'contains': 'COUNT(*)'}) -%}
  {%- do cases.append({'name': 'all_problems_at_once_agg', 'yaml': yaml, 'expect': 'error', 'contains': '`AGG(total_sales)` refers to a measure that does not exist'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [order_id, amount], measures: [{name: total, expr: "SUM(amount)", synonyms: [sales]}]}
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id, {name: segment, synonyms: [sales]}]}
  {%- endset -%}
  {%- do cases.append({'name': 'duplicate_synonym_names_the_later_item', 'yaml': yaml, 'expect': 'warning', 'contains': 'node `Customers`, property `segment`: synonym `sales` is also used by node `Orders`, measure `total`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_customers, alias: Customers, key: customer_id, properties: [customer_id], measures: [{name: since, expr: "COUNT(customer_id)"}]}
edges:
  - {name: Referred, table: t_referrals, key: [a, b], source: {node: Customers, on: {a: customer_id}}, destination: {node: Customers, on: {b: customer_id}}, properties: [since, since]}
graph_expand_checks: false
  {%- endset -%}
  {%- do cases.append({'name': 'edge_property_listed_twice', 'yaml': yaml, 'expect': 'error', 'contains': 'edge `Referred`, property `since`: the name is used more than once in this edge'}) -%}
  {%- do cases.append({'name': 'measure_named_like_edge_property', 'yaml': yaml, 'expect': 'error', 'contains': 'measure `since`: the name is already used by a property of edge `Referred`'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties: [{name: order_id, expr: "`order_id`"}, amount], measures: [{name: total, expr: "SUM(amount)"}]}
  {%- endset -%}
  {%- do cases.append({'name': 'key_column_property_with_backticks_is_allowed', 'yaml': yaml, 'expect': 'clean', 'contains': ''}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_years, alias: 2024, key: id}
  - {table: t_b, alias: B, key: id}
edges:
  - {from: 2024, to: B, on: {b_id: id}}
  {%- endset -%}
  {%- do cases.append({'name': 'numeric_alias_can_be_referenced', 'yaml': yaml, 'expect': 'ok', 'contains': ''}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: "order`id"}
  {%- endset -%}
  {%- do cases.append({'name': 'backtick_in_key_column', 'yaml': yaml, 'expect': 'error', 'contains': 'cannot contain a backtick'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: "order`id", properties: [customer_id]}
  - {table: t_customers, alias: Customers, key: customer_id}
edges:
  - {from: Orders, to: Customers, on: {customer_id: customer_id}}
  {%- endset -%}
  {%- do cases.append({'name': 'backtick_in_node_key_is_reported_once', 'yaml': yaml, 'expect': 'single_error', 'contains': 'node `Orders`: `key` column'}) -%}

  {%- set yaml -%}
nodes:
  - {table: t_orders, alias: Orders, key: order_id, properties_except: {a: b}}
  {%- endset -%}
  {%- do cases.append({'name': 'properties_except_is_a_mapping', 'yaml': yaml, 'expect': 'error', 'contains': '`properties_except` must be a list'}) -%}

  {%- do cases.append({'name': 'body_is_not_a_mapping', 'yaml': '- just\n- a list', 'expect': 'error', 'contains': 'must be a YAML mapping'}) -%}
  {%- do cases.append({'name': 'no_nodes', 'yaml': 'nodes: []', 'expect': 'error', 'contains': 'at least one node'}) -%}

  {{ return(cases) }}
{% endmacro %}
