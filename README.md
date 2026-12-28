# dbt-bigquery-semantic-graph

A dbt package that lets you declare [BigQuery Graph](https://docs.cloud.google.com/bigquery/docs/graph-overview) property graphs and
[measures](https://docs.cloud.google.com/bigquery/docs/graph-measures) in YAML and build them with the rest of your dbt project.

- A graph is a dbt model with `materialized='property_graph'`. It is built after the tables it references.
- Nodes, edges, measures, derived measures, labels, descriptions, synonyms and extensions are declared in YAML.
- Definitions that BigQuery would reject, or that `GRAPH_EXPAND` cannot read, are reported by dbt before any statement is sent.

## Requirements

| | Version |
| --- | --- |
| dbt | 2.0.20 (the only version this package is tested with) |
| Warehouse | BigQuery |

dbt v1 (dbt Core 1.x) is not supported.

`require-dbt-version` is set to `=2.0.20`, but dbt 2.0.20 does not enforce that setting, so a different dbt v2 version is not rejected. The integration test script checks the version itself.

## Installation

There is no tagged release yet. Add this to `packages.yml` and run `dbt deps`:

```yaml
packages:
  - git: "https://github.com/daikono313/dbt-bigquery-semantic-graph.git"
    revision: main
```

## Quick start

Put graph models in one folder and configure the folder in `dbt_project.yml`:

```yaml
models:
  my_project:
    graphs:
      +materialized: property_graph
      +static_analysis: "off"
```

`models/graphs/g_orders.sql`:

```yaml
nodes:
  - table: "{{ ref('fct_orders') }}"
    alias: Orders
    key: order_id
    properties: [order_id, order_date, customer_id, amount]
    measures:
      - name: total_amount
        expr: SUM(amount)
        description: Total order amount.
        synonyms: [sales, revenue]
      - name: order_count
        expr: COUNT(DISTINCT order_id)
      - name: avg_order_value
        expr: SAFE_DIVIDE(AGG(total_amount), NULLIF(AGG(order_count), 0))

  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: customer_id
    properties: [customer_id, customer_name, segment]

edges:
  - from: Orders
    to: Customers
    on: { customer_id: customer_id }
```

The file has a `.sql` extension because dbt requires it for models. Its content is YAML.

Read the measures in any other model:

```sql
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from {{ dbt_bigquery_semantic_graph.graph_expand(ref('g_orders')) }}
group by segment
```

See [docs/usage.md](docs/usage.md) for every YAML key, the checks, and what was observed about `GRAPH_EXPAND` on BigQuery.

## Tests

`integration_tests/` is a dbt project that doubles as a working example. It builds two graphs over seed tables and checks that:

- totals read through `GRAPH_EXPAND` equal a direct aggregation,
- descriptions, synonyms and extensions are stored in BigQuery,
- a GQL query over a graph returns the same pairs as a join,
- each check reports the expected message for a wrong definition,
- the generated statement equals a reference statement.

```bash
GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> \
  bash integration_tests/scripts/run_integration_tests.sh
```

It uses your application default credentials and writes three tables, one view and two graphs to the dataset. Set `DBT` to the dbt v2 executable if it is not called `dbt` on your machine.

## License

Apache-2.0. See [LICENSE](LICENSE).
