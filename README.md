# dbt-bigquery-semantic-graph

Declare [BigQuery Graph](https://docs.cloud.google.com/bigquery/docs/graph-overview) property graphs and
[measures](https://docs.cloud.google.com/bigquery/docs/graph-measures) in a dbt project, and build them together with the rest of the project.

**Status: early.** Nodes, edges and simple measures work. Descriptions, synonyms, derived measures and compile-time validation are not implemented yet. The YAML format may change.

## Requirements

| | Version |
| --- | --- |
| dbt | 2.0.20 (the only version this package is tested with) |
| Warehouse | BigQuery |

dbt v1 (dbt Core 1.x) is not supported.

`require-dbt-version` is set to `=2.0.20`, but dbt 2.0.20 does not enforce that setting, so a different dbt v2 version is not rejected. The integration test script checks the version itself.

## Installation

There is no tagged release yet. To try the current state, add this to `packages.yml`:

```yaml
packages:
  - git: "https://github.com/daikono313/dbt-bigquery-semantic-graph.git"
    revision: main
```

## Usage

A graph is a model with `materialized='property_graph'`. The file has a `.sql` extension because dbt requires it, but the body is YAML, not SQL.

```yaml
{{ config(materialized='property_graph', static_analysis='off') }}

nodes:
  - table: "{{ ref('fct_orders') }}"
    alias: Orders
    key: [order_id]
    properties: [order_id, order_date, customer_id, amount]
    measures:
      - name: total_amount
        expr: SUM(amount)
  - table: "{{ ref('dim_customers') }}"
    alias: Customers
    key: [customer_id]
    properties: [customer_id, customer_name, segment]

edges:
  - name: OrdersCustomers
    from: Orders
    to: Customers
    on: { customer_id: customer_id }
```

- Reference tables with `ref` so that dbt builds them before the graph. Keep the quotes around `{{ ref(...) }}`.
- `static_analysis='off'` stops dbt from reading the YAML body as SQL.
- An edge is defined on the table of its `from` node. `on` maps a column of that table to the key column of the `to` node.

The model above runs this statement:

```sql
CREATE OR REPLACE PROPERTY GRAPH `<project>`.`<dataset>`.`g_orders`
NODE TABLES (
  `<project>`.`<dataset>`.`fct_orders` AS Orders KEY (order_id)
    PROPERTIES (
      order_id, order_date, customer_id, amount,
      MEASURE(SUM(amount)) AS total_amount
    ),
  `<project>`.`<dataset>`.`dim_customers` AS Customers KEY (customer_id)
    PROPERTIES (
      customer_id, customer_name, segment
    )
)
EDGE TABLES (
  `<project>`.`<dataset>`.`fct_orders` AS OrdersCustomers KEY (order_id)
    SOURCE KEY (order_id) REFERENCES Orders (order_id)
    DESTINATION KEY (customer_id) REFERENCES Customers (customer_id)
    NO PROPERTIES
)
```

Read measures with `GRAPH_EXPAND` and `AGG`:

```sql
-- depends_on: {{ ref('g_orders') }}
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from GRAPH_EXPAND("{{ target.schema }}.g_orders")
group by segment
```

## Tests

`integration_tests/` is a dbt project that builds a graph over two seed tables and checks that totals read through `GRAPH_EXPAND` equal a direct aggregation.

```bash
GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> \
  bash integration_tests/scripts/run_integration_tests.sh
```

It uses your application default credentials and writes two tables, one view and one graph to the dataset.

`integration_tests/expected/g_orders.sql` is a hand-written statement with descriptions, synonyms and a derived measure. It is the output the package should be able to generate. `integration_tests/scripts/verify_handwritten_ddl.sh` runs it with the `bq` command.

## License

Apache-2.0. See [LICENSE](LICENSE).
