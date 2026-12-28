#!/bin/bash
# Usage:
#   GCP_PROJECT=<project> BQ_DATASET=<dataset> BQ_LOCATION=<location> [DBT=<dbt v2 executable>] \
#     bash integration_tests/scripts/run_integration_tests.sh
#
# dbt v2 does not enforce require-dbt-version, so the version is checked here.
set -eu

DBT="${DBT:-dbt}"

: "${GCP_PROJECT:?set GCP_PROJECT}"
: "${BQ_DATASET:?set BQ_DATASET}"
: "${BQ_LOCATION:?set BQ_LOCATION}"

actual="$("$DBT" --version 2>&1 | head -1)"
if ! [[ "$actual" =~ ^dbt\ 2\.([0-9]+)\.([0-9]+)$ ]] ||
  { [ "${BASH_REMATCH[1]}" -eq 0 ] && [ "${BASH_REMATCH[2]}" -lt 20 ]; }; then
  echo "error: need dbt >=2.0.20,<3.0.0 but '$DBT --version' reports '$actual'" >&2
  exit 1
fi
echo "$actual"

cd "$(dirname "$0")/.."
"$DBT" deps --profiles-dir .
"$DBT" build --profiles-dir .
