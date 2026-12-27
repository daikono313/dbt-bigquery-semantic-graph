#!/bin/bash
# Runs the hand-written reference DDL against BigQuery and compares
# GRAPH_EXPAND output with a direct aggregation over the seed tables.
#
# Usage:
#   GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> \
#     bash integration_tests/scripts/verify_handwritten_ddl.sh
#
# The dataset is created if it does not exist. Only the two seed tables and
# the graph g_orders are written.
set -u
: "${GCP_PROJECT:?set GCP_PROJECT}"
: "${BQ_DATASET:?set BQ_DATASET}"
: "${BQ_LOCATION:?set BQ_LOCATION}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
bqc() { bq --project_id="$GCP_PROJECT" --location="$BQ_LOCATION" "$@"; }
# Cached results are not invalidated when a graph is replaced, so always disable the cache.
q() { sed "s/__DATASET__/$BQ_DATASET/g" | bqc query --nouse_legacy_sql --nouse_cache --format=prettyjson; }

echo "### 1. dataset"
bqc mk -f --dataset "$GCP_PROJECT:$BQ_DATASET"

echo "### 2. load seeds"
bqc load --replace --skip_leading_rows=1 --source_format=CSV "$BQ_DATASET.dim_customers" \
  "$ROOT/seeds/dim_customers.csv" customer_id:INT64,customer_name:STRING,segment:STRING
bqc load --replace --skip_leading_rows=1 --source_format=CSV "$BQ_DATASET.fct_orders" \
  "$ROOT/seeds/fct_orders.csv" order_id:INT64,order_date:DATE,customer_id:INT64,amount:INT64

echo "### 3. create graph"
q < "$ROOT/expected/g_orders.sql"

echo "### 4. GRAPH_EXPAND by segment"
q <<'SQL'
SELECT
  Customers_segment,
  AGG(Orders_total_amount) AS total_amount,
  AGG(Orders_order_count) AS order_count,
  AGG(Orders_avg_order_value) AS avg_order_value
FROM GRAPH_EXPAND("__DATASET__.g_orders")
GROUP BY Customers_segment
ORDER BY 1
SQL

echo "### 5. direct aggregation (expected values)"
q <<'SQL'
SELECT
  c.segment,
  SUM(o.amount) AS total_amount,
  COUNT(DISTINCT o.order_id) AS order_count,
  SAFE_DIVIDE(SUM(o.amount), COUNT(DISTINCT o.order_id)) AS avg_order_value
FROM __DATASET__.fct_orders AS o
LEFT JOIN __DATASET__.dim_customers AS c USING (customer_id)
GROUP BY 1
ORDER BY 1
SQL

echo "### 6. stored definition"
q <<'SQL'
SELECT * FROM __DATASET__.INFORMATION_SCHEMA.PROPERTY_GRAPHS
SQL

echo "### 7. expanded schema"
q <<'SQL'
DECLARE result_schema STRING DEFAULT "";
CALL BQ.SHOW_GRAPH_EXPAND_SCHEMA("__DATASET__.g_orders", result_schema);
SELECT result_schema;
SQL
