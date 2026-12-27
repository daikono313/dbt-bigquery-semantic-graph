#!/bin/bash
# Builds the integration project against BigQuery with the pinned dbt version.
#
# Usage:
#   GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> \
#     bash integration_tests/scripts/run_integration_tests.sh
#
# Set DBT to the dbt v2 executable when it is not called `dbt` on your machine.
#
# dbt v2 does not enforce require-dbt-version, so the version is checked here.
set -eu

PINNED_DBT_VERSION="2.0.20"
DBT="${DBT:-dbt}"

: "${GCP_PROJECT:?set GCP_PROJECT}"
: "${BQ_DATASET:?set BQ_DATASET}"
: "${BQ_LOCATION:?set BQ_LOCATION}"

actual="$("$DBT" --version 2>&1 | head -1)"
if [ "$actual" != "dbt $PINNED_DBT_VERSION" ]; then
  echo "error: expected 'dbt $PINNED_DBT_VERSION' but '$DBT --version' reports '$actual'" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
"$DBT" deps --profiles-dir .
"$DBT" build --profiles-dir .
