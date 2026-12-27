{# GRAPH_EXPAND takes the graph name as a string, so `ref` cannot be passed to it directly. #}
{% macro graph_expand(graph, start_node=none, flatten_results=none) %}
  {%- set arguments = ['"' ~ graph.database ~ '.' ~ graph.schema ~ '.' ~ graph.identifier ~ '"'] -%}
  {%- if start_node is not none -%}
    {%- do arguments.append('start_node => ' ~ dbt_bigquery_semantic_graph._string_literal(start_node)) -%}
  {%- endif -%}
  {%- if flatten_results is not none -%}
    {%- do arguments.append('flatten_results => ' ~ ('TRUE' if flatten_results else 'FALSE')) -%}
  {%- endif -%}
  GRAPH_EXPAND({{ arguments | join(', ') }})
{%- endmacro %}
