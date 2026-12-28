{% macro validated() %}
  {%- set body = caller() -%}
  {%- if execute -%}
    {%- set checked = dbt_bigquery_semantic_graph.check_property_graph(fromyaml(body)) -%}
    {%- if flags.WHICH not in ['run', 'build'] -%}
      {%- for note in checked['notes'] -%}
        {%- do log("property_graph " ~ this.identifier ~ ": " ~ note, info=true) -%}
      {%- endfor -%}
      {%- for warning in checked['warnings'] -%}
        {%- do exceptions.warn("property_graph " ~ this.identifier ~ ": " ~ warning) -%}
      {%- endfor -%}
    {%- endif -%}
    {%- if checked['errors'] | length > 0 -%}
      {{ exceptions.raise_compiler_error(
        "property_graph " ~ this.identifier ~ ": " ~ checked['errors'] | length ~ " problem(s) in the graph definition\n  - "
        ~ checked['errors'] | join("\n  - ")
      ) }}
    {%- endif -%}
  {%- endif -%}
  {{- body -}}
{% endmacro %}
