# Usage

## Graph models

A model with `materialized='property_graph'` becomes one graph, named like the model. Its body is YAML.

```yaml
models:
  my_project:
    graphs:
      +materialized: property_graph
      +static_analysis: "off"
```

- `static_analysis: "off"` stops dbt from reading the YAML as SQL. Without it dbt warns `SyntaxInvalid (dbt0101): mismatched input 'nodes'`. Models that read the graph do not need it.
- `target/compiled` holds the YAML. The executed statement is written to `target/run` when the model is built.
- dbt does not drop a graph when its model is deleted or renamed. The old graph stays in BigQuery, and anything that reads it keeps the old definition. Drop it yourself:

  ```bash
  dbt run-operation dbt_bigquery_semantic_graph.drop_property_graph --args '{name: old_graph}'
  ```

  `schema` and `database` default to the target.
- Each run executes `CREATE OR REPLACE PROPERTY GRAPH`. `IF NOT EXISTS` is not offered, because it would keep an old graph after the definition changes.

## YAML reference

### Graph

| Key | Required | Meaning |
| --- | --- | --- |
| `nodes` | yes | List of nodes. |
| `edges` | no | List of edges. |
| `graph_expand_checks` | no | Apply the checks that only matter for `GRAPH_EXPAND`. Default: `true` if the graph has a measure. |

### Node

| Key | Required | Meaning |
| --- | --- | --- |
| `table` | yes | `"{{ ref('model') }}"` or `"{{ source('src', 'table') }}"`, with the quotes. |
| `alias` | yes | Name of the node. `GRAPH_EXPAND` prefixes its columns with it. Names are quoted in the statement, so reserved words such as `Order` work. |
| `key` | yes | Column or list of columns that identifies a row. |
| `properties` | no | List of properties. Default: all columns. Required with measures. |
| `properties_except` | no | Columns to leave out. Not with `properties` or `measures`. |
| `measures` | no | List of measures. |
| `labels` | no | See [Labels](#labels). |
| `description`, `synonyms`, `extensions` | no | See [Metadata](#metadata). |

### Property

A column name, or:

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Name of the property. |
| `expr` | no | SQL expression. Default: the column called `name`. |
| `description`, `synonyms`, `extensions` | no | See [Metadata](#metadata). |

```yaml
properties:
  - order_id
  - name: order_month
    expr: DATE_TRUNC(order_date, MONTH)
```

### Measure

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Unique in the graph, and different from every property name. |
| `expr` | yes | Aggregate expression. |
| `description`, `synonyms`, `extensions` | no | See [Metadata](#metadata). |

BigQuery's rules for `expr`:

- Aggregate with `SUM`, `AVG`, `COUNT`, `MIN` or `MAX`. Write `SUM(IF(cond, 1, 0))` instead of `COUNTIF(cond)`.
- No `COUNT(*)` or `COUNT(1)`. `COUNT(DISTINCT col)` is fine.
- Only properties of the same node can be used, by property name.
- No window functions, subqueries, `WHERE` or `GROUP BY`.
- Reference other measures of the same node with `AGG(name)`.

```yaml
measures:
  - name: total_amount
    expr: SUM(amount)
  - name: order_count
    expr: COUNT(DISTINCT order_id)
  - name: avg_order_value
    expr: SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))
```

### Edge along a foreign key

For star and snowflake schemas. The edge lives on the table of the `from` node.

| Key | Required | Meaning |
| --- | --- | --- |
| `from` | yes | Node whose table holds the foreign key. |
| `to` | yes | Referenced node. |
| `on` | yes | `{ foreign_key_column: key_column_of_to }`. Several entries for a composite key. |
| `name` | no | Default: `<from>_<to>`. |
| `labels`, `description`, `synonyms`, `extensions` | no | |

```yaml
edges:
  - from: Sales
    to: Dates
    on: { sales_date: date_key }
  - from: Sales
    to: Products
    on: { product_id: product_id }
  - from: Products
    to: Brands
    on: { brand_id: brand_id }
```

For a many-to-many relationship that `GRAPH_EXPAND` should follow, make the bridge table a node with two such edges.

### Edge on its own table

For relationships read with GQL. `GRAPH_EXPAND` ignores these edges.

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Name of the edge. |
| `table` | yes | Table of the edge. |
| `key` | yes | Column or list of columns that identifies a row. |
| `source`, `destination` | yes | `{ node: <alias>, on: { edge_column: node_column } }` |
| `properties` | no | List of properties, or `all`. Default: none. |
| `properties_except` | no | Columns to leave out. |
| `labels`, `description`, `synonyms`, `extensions` | no | |

```yaml
edges:
  - name: Referred
    table: "{{ ref('referrals') }}"
    key: [referrer_id, referred_id]
    source: { node: Customer, on: { referrer_id: customer_id } }
    destination: { node: Customer, on: { referred_id: customer_id } }
    properties: all
```

### Labels

By default a node or edge has one label, named like itself. `labels` replaces it with the listed labels.

```yaml
nodes:
  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: customer_id
    labels: [Customers, Party]
```

- List the element's own name to keep the default label. Metadata of the element needs it.
- Elements that share a label must expose the same property names.
- `GRAPH_EXPAND` column names use the alias, not the labels.

### Metadata

| Key | Value |
| --- | --- |
| `description` | Text. |
| `synonyms` | List of text. |
| `extensions` | Mapping, for example `{ unit: JPY }`. |

Allowed on nodes, edges, properties and measures, in any language. Natural-language agents read them from the graph.

## Checks

Run when the model is built, before the statement is sent. All problems are reported together.

To also run them at `dbt compile`, without a connection, wrap the body. Warnings and notes are shown there too.

```yaml
{% call dbt_bigquery_semantic_graph.validated() %}
nodes:
  ...
{% endcall %}
```

**Errors that BigQuery would raise when creating the graph**

- Unknown or missing keys, invalid YAML (for example `ref` without quotes).
- A node or edge name used twice.
- A measure named like another measure or any property.
- A node with measures and no `properties`.
- A measure that breaks the rules listed under [Measure](#measure), references an unknown measure, or is part of a cycle.
- An edge to an unknown node.
- A label shared by elements with different properties.

**Errors that BigQuery only raises when the graph is queried** (with `graph_expand_checks`)

- Edges that form a cycle, including a node pointing to itself.
- `on` that does not map to the key of the `to` node. `GRAPH_EXPAND` silently drops such an edge.
- A property named like a key column with a different expression.

**Warnings** (the model is still built)

- A measure that uses a name that is not a property of its node. BigQuery rejects it.
- A synonym used by more than one item.
- A name with characters other than ASCII letters, digits and underscores.
- An edge on its own table in a graph with `graph_expand_checks`.

**Note in the log**

- More than one root node: `GRAPH_EXPAND` needs `start_node`.

**Not checked**

- Whether columns exist and whether keys are unique.

## Reading a graph

### Measures

```sql
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from {{ dbt_bigquery_semantic_graph.graph_expand(ref('g_orders'), start_node='Orders') }}
group by segment
```

`graph_expand(graph, start_node=none, flatten_results=none)` builds the `GRAPH_EXPAND` call, which needs the graph name as a string. Measures must be wrapped in `AGG()`, so `select *` fails.

### GQL

```sql
select referrer, referred
from GRAPH_TABLE(
  {{ ref('g_referrals') }}
  MATCH (a:Customer)-[:Referred]->(b:Customer)
  COLUMNS (a.customer_name as referrer, b.customer_name as referred)
)
```

GQL cannot read measures.

### List the columns of `GRAPH_EXPAND`

```bash
dbt run-operation dbt_bigquery_semantic_graph.show_graph_expand_schema --args '{graph: g_orders}'
```

Pass `start_node` too if the graph has several roots. The underlying procedure omits the edge prefix described below.

### Draw the graph

Return paths as JSON and open the Graph tab of the result in BigQuery Studio ([docs](https://docs.cloud.google.com/bigquery/docs/graph-visualization)).

```sql
GRAPH my_dataset.g_referrals
MATCH p = (a:Customer)-[:Referred]->(b:Customer)
RETURN TO_JSON(p) AS path
```

## Testing a graph

`measures_match` compares measures read through `GRAPH_EXPAND` with expressions aggregated over another table or model. It returns the rows that differ.

```yaml
models:
  - name: g_orders
    data_tests:
      - dbt_bigquery_semantic_graph.measures_match:
          name: g_orders_by_segment_match
          arguments:
            compare_to: ref('orders_with_customers')
            dimensions:
              Customers_segment: segment
            measures:
              Orders_total_amount: sum(amount)
              Orders_order_count: count(distinct order_id)
```

| Argument | Required | Meaning |
| --- | --- | --- |
| `compare_to` | yes | Table or model that holds the expected values. |
| `measures` | yes | `{ graph_measure_column: expression over compare_to }` |
| `dimensions` | no | `{ graph_column: expression over compare_to }`. Without it, totals are compared. |
| `start_node` | no | Passed to `GRAPH_EXPAND`. |
| `tolerance` | no | Allowed absolute difference. Default `0`. Set it for ratios and other floats. |

## `GRAPH_EXPAND` behavior

Observed in `asia-northeast1` with on-demand pricing on 2026-12-28.

- Columns are named `<alias>_<property>`.
- The result starts at the root node and left-joins along the edges. Rows of other nodes that no root row reaches are absent. Root rows with a null foreign key are kept.
- If two edges lead into one node, its columns appear once per edge as `<edge>_<alias>_<property>`.
- Views, composite keys, non-ASCII names and single-node graphs work.
- Per the BigQuery docs, replacing a graph does not invalidate cached results.

## Performance

Declare a primary key on the table of every node that an edge points to, for example with a post-hook:

```sql
ALTER TABLE {{ this }} ADD PRIMARY KEY (customer_id) NOT ENFORCED
```

`GRAPH_EXPAND` then skips the join to a node whose columns the query does not use. Without the key, every node table is read on every query. See [graph schema best practices](https://docs.cloud.google.com/bigquery/docs/graph-schema-best-practices) and [primary and foreign keys](https://docs.cloud.google.com/bigquery/docs/primary-foreign-keys).

BigQuery does not check the key, and a key that is not unique can give wrong results. Test it with `unique` and `not_null`.

### Filter periods on the partition column

A filter on the property of a partition column prunes partitions through `GRAPH_EXPAND`. A filter on a derived property, such as a year-month string, reads every partition.

Agents choose columns by their descriptions, so say which one to filter on:

```yaml
properties:
  - name: order_date
    description: Date of the order. Filter periods on this column.
  - name: order_month
    expr: FORMAT_DATE('%Y-%m', order_date)
    description: For grouping and display. Do not filter periods on it.
```

## Not supported

- Different properties per label of one element.
- The `grants` config. It is ignored for graphs.
- dbt v1.
