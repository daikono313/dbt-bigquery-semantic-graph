-- Fails when the rendered statement differs from the reference statement in macros/offline_checks.sql.
{%- set result = reference_statement_result() %}

{% if result['same'] -%}
select cast(null as string) as rendered, cast(null as string) as errors
limit 0
{%- else -%}
select
  {{ dbt_bigquery_semantic_graph._string_literal(result['rendered']) }} as rendered,
  {{ dbt_bigquery_semantic_graph._string_literal(result['errors'] | join(' | ')) }} as errors
{%- endif %}
