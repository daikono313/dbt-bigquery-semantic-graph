# dbt-bigquery-semantic-graph

Declare [BigQuery Graph](https://docs.cloud.google.com/bigquery/docs/graph-overview) property graphs and
[measures](https://docs.cloud.google.com/bigquery/docs/graph-measures) in a dbt project, and build them together with the rest of the project.

**Status: work in progress.** There is no installable package yet. The name and scope may change.

## What is here now

| Path | Content |
| --- | --- |
| `integration_tests/seeds/` | A small star schema (orders and customers) used as test data. |
| `integration_tests/expected/g_orders.sql` | Hand-written `CREATE PROPERTY GRAPH` statement. It is the reference output the package should generate. |
| `integration_tests/scripts/verify_handwritten_ddl.sh` | Creates the graph from the reference statement and compares `GRAPH_EXPAND` results with a direct aggregation. |

| `macros/` | A first `property_graph` materialization for dbt v2. It covers nodes, edges and simple measures only. |
| `integration_tests/models/`, `integration_tests/tests/` | A graph model, a view that reads it, and a test that compares `GRAPH_EXPAND` totals with a direct aggregation. |

## Goals

- Declare nodes, edges, measures, descriptions and synonyms in YAML.
- Build the graph after the tables it depends on, using `ref`.
- Report violations of BigQuery Graph and `GRAPH_EXPAND` constraints at compile time.
