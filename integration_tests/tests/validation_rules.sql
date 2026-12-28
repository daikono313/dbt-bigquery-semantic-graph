-- Fails with one row per graph definition whose check result is not the expected one.
{%- set failures = [] -%}
{%- for case in validation_cases() -%}
  {%- set checked = dbt_bigquery_semantic_graph.check_property_graph(fromyaml(case['yaml'])) -%}
  {%- if case['expect'] in ['ok', 'clean'] -%}
    {%- set unexpected = checked['errors'] + (checked['warnings'] if case['expect'] == 'clean' else []) -%}
    {%- if unexpected | length > 0 -%}
      {%- do failures.append([case['name'], 'expected nothing, got: ' ~ unexpected | join(' | ')]) -%}
    {%- endif -%}
  {%- else -%}
    {%- set messages = checked[case['expect'] ~ 's'] -%}
    {%- set ns = namespace(found=false) -%}
    {%- for message in messages -%}
      {%- if case['contains'] in message -%}
        {%- set ns.found = true -%}
      {%- endif -%}
    {%- endfor -%}
    {%- if not ns.found -%}
      {%- do failures.append([case['name'], 'expected ' ~ case['expect'] ~ ' containing "' ~ case['contains'] ~ '", got: ' ~ messages | join(' | ')]) -%}
    {%- endif -%}
  {%- endif -%}
{%- endfor %}

{% if failures | length == 0 -%}
select cast(null as string) as failed_case, cast(null as string) as detail
limit 0
{%- else -%}
{%- for failure in failures %}
select {{ dbt_bigquery_semantic_graph._string_literal(failure[0]) }} as failed_case, {{ dbt_bigquery_semantic_graph._string_literal(failure[1]) }} as detail
{{ 'union all' if not loop.last }}
{%- endfor -%}
{%- endif %}
