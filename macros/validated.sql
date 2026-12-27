{% macro validated() %}
  {%- set body = caller() -%}
  {%- if execute -%}
    {%- set checked = dbt_bigquery_semantic_graph.check_property_graph(fromyaml(body)) -%}
    {%- if checked['errors'] | length > 0 -%}
      {{ exceptions.raise_compiler_error(
        "property_graph " ~ this.identifier ~ ": " ~ checked['errors'] | length ~ " problem(s) in the graph definition\n  - "
        ~ checked['errors'] | join("\n  - ")
      ) }}
    {%- endif -%}
  {%- endif -%}
  {{- body -}}
{% endmacro %}
