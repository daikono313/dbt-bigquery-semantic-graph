{# Logs the columns that GRAPH_EXPAND returns for a graph model, and which of them are measures. #}
{% macro show_graph_expand_schema(graph, start_node=none) %}
  {%- set relation = ref(graph) -%}
  {%- set name = relation.database ~ '.' ~ relation.schema ~ '.' ~ relation.identifier -%}
  {%- set query -%}
    DECLARE result_schema STRING DEFAULT '';
    CALL BQ.SHOW_GRAPH_EXPAND_SCHEMA(
      {{ dbt_bigquery_semantic_graph._string_literal(name) }},
      {%- if start_node is not none %}
      {{ dbt_bigquery_semantic_graph._string_literal(start_node) }},
      {%- endif %}
      result_schema
    );
    SELECT
      JSON_VALUE(field, '$.name') AS column_name,
      JSON_VALUE(field, '$.type') AS data_type,
      IFNULL(JSON_VALUE(field, '$.is_measure'), 'false') AS is_measure
    FROM UNNEST(JSON_QUERY_ARRAY(result_schema, '$.fields')) AS field
  {%- endset -%}
  {%- if execute -%}
    {%- set result = run_query(query) -%}
    {%- do log('GRAPH_EXPAND columns of ' ~ name ~ ':', info=true) -%}
    {%- for row in result.rows -%}
      {%- do log('  ' ~ row[0] ~ '  ' ~ row[1] ~ ('  (measure)' if row[2] == 'true' else ''), info=true) -%}
    {%- endfor -%}
  {%- endif -%}
{% endmacro %}
