{# dbt does not drop a graph when its model is deleted or renamed. #}
{% macro drop_property_graph(name, schema=none, database=none) %}
  {%- for part in [name, schema or target.schema, database or target.database] -%}
    {%- if '`' in part | string -%}
      {{ exceptions.raise_compiler_error("drop_property_graph: a name cannot contain a backtick.") }}
    {%- endif -%}
  {%- endfor -%}
  {%- set target_name = '`' ~ (database or target.database) ~ '`.`' ~ (schema or target.schema) ~ '`.`' ~ name ~ '`' -%}
  {%- if execute -%}
    {%- do run_query('DROP PROPERTY GRAPH IF EXISTS ' ~ target_name) -%}
    {%- do log('Dropped property graph ' ~ target_name ~ ' if it existed.', info=true) -%}
  {%- endif -%}
{% endmacro %}
