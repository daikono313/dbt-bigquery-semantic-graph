# Usage

## Graph models

A graph is a model with `materialized='property_graph'`. The body of the file is a YAML document. dbt requires the `.sql` extension.

Set the materialization for a folder in `dbt_project.yml`, so that the model files contain only YAML:

```yaml
models:
  my_project:
    graphs:
      +materialized: property_graph
      +static_analysis: "off"
```

`static_analysis: "off"` stops dbt from reading the YAML body as SQL. Without it, dbt reports a syntax warning for each graph model. The setting did not change the `static_analysis` value of downstream models in our tests.

You can also set both in the model file:

```yaml
{{ config(materialized='property_graph', static_analysis='off') }}

nodes:
  ...
```

Each model becomes one graph, named like the model. A project can have any number of graphs.

Running the model executes one `CREATE OR REPLACE PROPERTY GRAPH` statement. No data is copied.

The graph is replaced on every run. `CREATE PROPERTY GRAPH IF NOT EXISTS` is deliberately not offered: it would leave an existing graph untouched after you add a node or change a measure.

## YAML reference

### Graph

| Key | Required | Meaning |
| --- | --- | --- |
| `nodes` | yes | List of nodes. At least one. |
| `edges` | no | List of edges. |
| `graph_expand_checks` | no | `true` or `false`. Whether to apply the checks that only matter for `GRAPH_EXPAND`. Defaults to `true` when the graph has a measure, otherwise `false`. |

### Node

| Key | Required | Meaning |
| --- | --- | --- |
| `table` | yes | The table or view. Use `"{{ ref('model') }}"`, with the quotes. |
| `alias` | yes | Name of the node in the graph. It is also the label, and the prefix of the columns that `GRAPH_EXPAND` returns. |
| `key` | yes | Column, or list of columns, that identifies a row. BigQuery does not check that the key is unique. |
| `properties` | no | List of properties. Omit it, or write `all`, to expose all columns. A node with measures must list its properties. |
| `properties_except` | no | List of columns to leave out. All other columns are exposed. Cannot be combined with `properties` or `measures`. |
| `measures` | no | List of measures. |
| `labels` | no | List of label names. See [Labels](#labels). |
| `description`, `synonyms`, `extensions` | no | Metadata of the node. |

### Property

A property is a column name, or a mapping:

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Name of the property. |
| `expr` | no | SQL expression over the columns of the table. Defaults to the column called `name`. |
| `description`, `synonyms`, `extensions` | no | Metadata of the property. |

```yaml
properties:
  - order_id
  - name: order_month
    expr: DATE_TRUNC(order_date, MONTH)
    description: First day of the month of the order.
```

### Measure

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Name of the measure. Unique in the graph, and different from every property name in the graph. |
| `expr` | yes | Aggregate expression. See the rules below. |
| `description`, `synonyms`, `extensions` | no | Metadata of the measure. |

Rules for `expr`, all enforced by BigQuery:

- It aggregates with `SUM`, `AVG`, `COUNT`, `MIN` or `MAX`. Other aggregate functions, such as `COUNTIF` or `ANY_VALUE`, are rejected. Write `SUM(IF(condition, 1, 0))` instead of `COUNTIF(condition)`.
- `COUNT(*)` and `COUNT(1)` are rejected. Count a property: `COUNT(order_id)`. `COUNT(DISTINCT ...)` is accepted.
- It can only use properties of its node, by property name. A column that is not listed in `properties` cannot be used.
- No window functions, subqueries, `WHERE` or `GROUP BY`.
- A derived measure references other measures of the same node with `AGG(measure_name)`.

```yaml
measures:
  - name: total_amount
    expr: SUM(amount)
  - name: order_count
    expr: COUNT(DISTINCT order_id)
  - name: avg_order_value
    expr: SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))
```

### Edge on the table of a node

This is the form to use for star and snowflake schemas. The edge is defined on the table of the `from` node and points to the node that a foreign key references.

| Key | Required | Meaning |
| --- | --- | --- |
| `from` | yes | Alias of the node whose table holds the foreign key. |
| `to` | yes | Alias of the referenced node. |
| `on` | yes | Mapping of a column of the `from` table to a key column of the `to` node. Use several entries for a composite key. |
| `name` | no | Name of the edge. Defaults to `<from>_<to>`. Required when two edges connect the same pair of nodes. |
| `labels` | no | List of label names. See [Labels](#labels). |
| `description`, `synonyms`, `extensions` | no | Metadata of the edge. |

```yaml
edges:
  - from: Orders
    to: Customers
    on: { customer_id: customer_id }
```

The edge has no properties of its own. Model a many-to-many relationship that `GRAPH_EXPAND` should follow as a node on the bridge table with two edges of this form.

### Edge on its own table

Use this form for a relationship stored in its own table that you read with GQL. `GRAPH_EXPAND` ignores such an edge.

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | Name of the edge. |
| `table` | yes | The table of the edge. |
| `key` | yes | Column, or list of columns, that identifies a row of the edge table. |
| `source` | yes | `node`: alias of the source node. `on`: mapping of an edge table column to a column of that node. |
| `destination` | yes | Same shape as `source`, for the destination node. |
| `properties` | no | List of properties of the edge, or `all` for all columns. Defaults to none. |
| `properties_except` | no | List of columns to leave out. All other columns are exposed. |
| `labels` | no | List of label names. See [Labels](#labels). |
| `description`, `synonyms`, `extensions` | no | Metadata of the edge. |

```yaml
edges:
  - name: Referred
    table: "{{ ref('referrals') }}"
    key: [referrer_id, referred_id]
    source: { node: Customer, on: { referrer_id: customer_id } }
    destination: { node: Customer, on: { referred_id: customer_id } }
    properties: [referred_on]
```

### Labels

Without `labels`, a node or edge has one label, named like the node or edge. GQL matches on it: `MATCH (c:Customers)`.

`labels` replaces that with the labels you list. Use it to give several tables a common label, or one table several labels.

```yaml
nodes:
  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: customer_id
    labels: [Party]
    properties:
      - name: id
        expr: customer_id
      - name

  - table: "{{ ref('dim_suppliers') }}"
    alias: Suppliers
    key: supplier_id
    labels: [Party]
    properties:
      - name: id
        expr: supplier_id
      - name
```

- Include the name of the node or edge in the list to keep its default label. `description`, `synonyms` and `extensions` are attached to that label, so they require it.
- Elements that share a label must expose the same property names.
- Measures are declared on the first label of the list.
- `GRAPH_EXPAND` names its columns after the alias of the node, whatever the labels are.

### Metadata

| Key | Value | Becomes |
| --- | --- | --- |
| `description` | text | `OPTIONS (description = "...")` |
| `synonyms` | list of text | `OPTIONS (synonyms = ["...", "..."])` |
| `extensions` | mapping of names to values | `OPTIONS (extensions = [("name", "value")])` |

On nodes and edges the options are attached to the default label. Descriptions and synonyms can be written in any language.

## Checks

The package checks the definition in dbt and reports every problem at once, with the node, edge, property or measure it belongs to.

### When the checks run

- Always when the model is built, before the statement is sent to BigQuery.
- Also at `dbt compile`, without a warehouse connection, when the body is wrapped like this:

```yaml
{% call dbt_bigquery_semantic_graph.validated() %}
nodes:
  ...
{% endcall %}
```

### Errors

| Problem | What BigQuery does without the check |
| --- | --- |
| Unknown key, missing required key, wrong shape | Not applicable |
| The body is not valid YAML, for example a `ref` without quotes | Not applicable |
| Node or edge name used twice (case-insensitive) | Rejects the statement |
| Measure with the name of another measure or of any property in the graph | Rejects the statement |
| Node with measures and no `properties` | Not expressible in the statement |
| `COUNT(*)` or `COUNT(<literal>)` in a measure | Rejects the statement |
| Aggregate function other than SUM, AVG, COUNT, MIN, MAX, AGG | Rejects the statement |
| Measure without an aggregate | Rejects the statement |
| Window function, subquery, `WHERE` or `GROUP BY` in a measure | Rejects the statement |
| `AGG()` of a measure that does not exist or belongs to another node | Rejects the statement with `Unrecognized name` |
| Measures that reference each other in a cycle | Rejects the statement |
| Edge that refers to an unknown node | Rejects the statement |
| Label shared by elements with different properties | Rejects the statement |
| Label shared by a node and an edge, or listed twice | Not verified |
| `description`, `synonyms` or `extensions` on an element whose `labels` leave out its own name | Not expressible in the statement |
| `properties` together with `properties_except` | Not applicable |

With `graph_expand_checks` on, these are errors too. BigQuery creates such a graph without complaint, and the problem only shows when the graph is queried:

| Problem | What `GRAPH_EXPAND` does without the check |
| --- | --- |
| Edges that form a cycle, including an edge from a node to itself | Fails with `Cycle detected in graph relationships` |
| `on` that maps to something other than the key of the `to` node | Ignores the edge, so the target becomes a separate root |
| Property with the name of a key column and a different expression | Fails with `has the same name as a key column but a different expression` |

### Warnings

The model is built and gets the `Warn` status.

- A synonym is used by more than one item of the graph.
- A name contains characters other than ASCII letters, digits and underscores. The name is quoted in the statement.
- With `graph_expand_checks` on: an edge on its own table, which `GRAPH_EXPAND` ignores.

### Notes

Logged without changing the status.

- The graph has more than one root node, so `GRAPH_EXPAND` needs `start_node`.

### Not checked

- Whether a measure only uses properties of its node. BigQuery rejects the statement with `Columns are not supported in graph measure property expressions`.
- Whether columns exist, and whether keys are unique.

## Reading a graph

### Measures with `GRAPH_EXPAND`

`GRAPH_EXPAND` takes the graph name as a string, so `ref` cannot be passed to it directly. Use the macro. It also makes the model depend on the graph.

```sql
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from {{ dbt_bigquery_semantic_graph.graph_expand(ref('g_orders')) }}
group by segment
```

| Argument | Meaning |
| --- | --- |
| `graph` | `ref` of the graph model. |
| `start_node` | Alias of the node to start from. Required when the graph has more than one root node. |
| `flatten_results` | `true` or `false`. Passed to `GRAPH_EXPAND` when given. |

A measure column must be wrapped in `AGG()`. `select *` fails on a graph with measures, because it returns the measure columns without `AGG()`.

### GQL

Pass `ref` to `GRAPH_TABLE`:

```sql
select referrer, referred
from GRAPH_TABLE(
  {{ ref('g_referrals') }}
  MATCH (a:Customer)-[:Referred]->(b:Customer)
  COLUMNS (a.customer_name as referrer, b.customer_name as referred)
)
```

Measures cannot be read with GQL.

## Other things you can do with a graph

### See which columns `GRAPH_EXPAND` returns

```bash
dbt run-operation dbt_bigquery_semantic_graph.show_graph_expand_schema --args '{graph: g_orders}'
```

It logs each column, its type, and whether it is a measure. Add `start_node: Orders` to the arguments for a graph with more than one root. It calls `BQ.SHOW_GRAPH_EXPAND_SCHEMA`. When two edges lead into the same node, that procedure listed the columns of the node without the edge prefix that `GRAPH_EXPAND` really returned, so check such graphs with a query.

### Draw the graph

BigQuery Studio shows a graph when a GQL query returns graph elements as JSON. Return paths, and open the Graph tab of the result. See [Visualize graphs](https://docs.cloud.google.com/bigquery/docs/graph-visualization).

```sql
GRAPH my_dataset.g_referrals
MATCH p = (a:Customer)-[:Referred]->(b:Customer)
RETURN TO_JSON(p) AS path
```

### Give context to natural-language interfaces

Descriptions, synonyms and measures are stored with the graph, where agents that query BigQuery in natural language can read them. See the [BigQuery Graph overview](https://docs.cloud.google.com/bigquery/docs/graph-overview). `extensions` carries any further key and value, for example a unit.

## Observed behavior of `GRAPH_EXPAND`

Observed on BigQuery in `asia-northeast1` with on-demand pricing on 2026-12-28. BigQuery may change this.

- Columns are named `<node alias>_<property>`, for example `Orders_total_amount`.
- The result starts from the root node and follows edges with left joins. Rows of other nodes that no root row reaches do not appear. A customer without orders is absent when `Orders` is the root.
- A root row whose foreign key is null stays in the result, with null in the columns of the missing node.
- When two edges lead into the same node, the columns of that node are returned once per edge and named `<edge name>_<node alias>_<property>`. This covers a node referenced twice by the same table, for example a billing and a shipping customer, and two paths that meet in one node.
- A graph with one node and no edges works.
- A view works as the table of a node.
- Names with non-ASCII characters work for nodes, properties and measures.

The BigQuery documentation also states that replacing a graph does not invalidate cached query results. Disable the cache when you compare results after a change.

## Not supported

- Different properties per label of the same node or edge. Every label of an element exposes the same properties.
- `CREATE PROPERTY GRAPH IF NOT EXISTS`. The graph is always replaced.
- dbt v1.
