-- Fails with one row per graph definition whose check result is not the expected one.
{%- set failures = validation_failures() %}

{% if failures | length == 0 -%}
select cast(null as string) as failed_case, cast(null as string) as detail
limit 0
{%- else -%}
{%- for failure in failures %}
select {{ dbt_bigquery_semantic_graph._string_literal(failure[0]) }} as failed_case, {{ dbt_bigquery_semantic_graph._string_literal(failure[1]) }} as detail
{{ 'union all' if not loop.last }}
{%- endfor -%}
{%- endif %}
