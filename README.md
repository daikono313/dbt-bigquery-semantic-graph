# dbt-bigquery-semantic-graph

Declare [BigQuery Graph](https://docs.cloud.google.com/bigquery/docs/graph-overview) property graphs and [measures](https://docs.cloud.google.com/bigquery/docs/graph-measures) in YAML, and build them with dbt.

- A graph is a dbt model. It is built after the tables it references.
- Wrong definitions are reported by dbt before anything is sent to BigQuery.

Requires dbt v2 (`>=2.0.20, <3.0.0`, tested with 2.0.21) and BigQuery. dbt v1 is not supported.

## Install

`packages.yml`:

```yaml
packages:
  - git: "https://github.com/daikono313/dbt-bigquery-semantic-graph.git"
    revision: v0.1.1
```

## Use

`dbt_project.yml`:

```yaml
models:
  my_project:
    graphs:
      +materialized: property_graph
      +static_analysis: "off"
```

`models/graphs/g_orders.sql` (the content is YAML; dbt requires the `.sql` extension):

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

Read the measures from another model:

```sql
select
  Customers_segment as segment,
  AGG(Orders_total_amount) as total_amount
from {{ dbt_bigquery_semantic_graph.graph_expand(ref('g_orders')) }}
group by segment
```

Full reference: [docs/usage.md](docs/usage.md).

## Test

`integration_tests/` is a working example and the test suite. It needs application default credentials and writes three tables, one view and two graphs to the dataset.

```bash
GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> \
  bash integration_tests/scripts/run_integration_tests.sh
```

## License

Apache-2.0
