{% macro _options_clause(item) %}
  {%- set parts = [] -%}
  {%- if item['description'] -%}
    {%- do parts.append('description = ' ~ dbt_bigquery_semantic_graph._string_literal(item['description'])) -%}
  {%- endif -%}
  {%- if item['synonyms'] | length > 0 -%}
    {%- set synonyms = [] -%}
    {%- for synonym in item['synonyms'] -%}
      {%- do synonyms.append(dbt_bigquery_semantic_graph._string_literal(synonym)) -%}
    {%- endfor -%}
    {%- do parts.append('synonyms = [' ~ synonyms | join(', ') ~ ']') -%}
  {%- endif -%}
  {%- if item['extensions'] | length > 0 -%}
    {%- set extensions = [] -%}
    {%- for name, value in item['extensions'].items() -%}
      {%- do extensions.append('(' ~ dbt_bigquery_semantic_graph._string_literal(name) ~ ', ' ~ dbt_bigquery_semantic_graph._string_literal(value) ~ ')') -%}
    {%- endfor -%}
    {%- do parts.append('extensions = [' ~ extensions | join(', ') ~ ']') -%}
  {%- endif -%}
  {{ return('OPTIONS (' ~ parts | join(', ') ~ ')' if parts | length > 0 else '') }}
{% endmacro %}


{% macro _property_items(properties, measures) %}
  {%- set items = [] -%}
  {%- for property in properties -%}
    {%- set name = dbt_bigquery_semantic_graph._quote_identifier(property['name']) -%}
    {%- set options = dbt_bigquery_semantic_graph._options_clause(property) -%}
    {%- set expression = property['expr'] | string | trim -%}
    {%- set break = '\n      ' if '--' in expression or '#' in expression else ' ' -%}
    {%- set item = name if property['expr'] is none else expression ~ break ~ 'AS ' ~ name -%}
    {%- do items.append(item ~ (' ' ~ options if options else '')) -%}
  {%- endfor -%}
  {%- for measure in measures -%}
    {%- set options = dbt_bigquery_semantic_graph._options_clause(measure) -%}
    {%- set expression = measure['expr'] | trim -%}
    {%- set break = '\n      ' if '--' in expression or '#' in expression else '' -%}
    {%- set item = 'MEASURE(' ~ expression ~ break ~ ') AS ' ~ dbt_bigquery_semantic_graph._quote_identifier(measure['name']) -%}
    {%- do items.append(item ~ (' ' ~ options if options else '')) -%}
  {%- endfor -%}
  {{ return(items) }}
{% endmacro %}


{% macro _properties_lines(element, measures) %}
  {%- set lines = [] -%}
  {%- if element['all_columns'] -%}
    {%- set except = ' EXCEPT (' ~ dbt_bigquery_semantic_graph._quote_identifiers(element['except']) ~ ')' if element['except'] | length > 0 else '' -%}
    {%- do lines.append('    PROPERTIES ALL COLUMNS' ~ except) -%}
  {%- else -%}
    {%- set items = dbt_bigquery_semantic_graph._property_items(element['properties'], measures) -%}
    {%- if items | length == 0 -%}
      {%- do lines.append('    NO PROPERTIES') -%}
    {%- else -%}
      {%- do lines.append('    PROPERTIES (') -%}
      {%- do lines.append('      ' ~ items | join(',\n      ')) -%}
      {%- do lines.append('    )') -%}
    {%- endif -%}
  {%- endif -%}
  {{ return(lines) }}
{% endmacro %}


{% macro _element_lines(element, name, key_lines, measures) %}
  {%- set lines = [] -%}
  {%- do lines.append('  ' ~ element['table'] ~ ' AS ' ~ dbt_bigquery_semantic_graph._quote_identifier(name)
      ~ ' KEY (' ~ dbt_bigquery_semantic_graph._quote_identifiers(element['key']) ~ ')') -%}
  {%- for line in key_lines -%}
    {%- do lines.append('    ' ~ line) -%}
  {%- endfor -%}
  {%- set options = dbt_bigquery_semantic_graph._options_clause(element) -%}
  {%- if element['labels'] | length == 0 -%}
    {%- if options -%}
      {%- do lines.append('    DEFAULT LABEL ' ~ options) -%}
    {%- endif -%}
    {%- do lines.extend(dbt_bigquery_semantic_graph._properties_lines(element, measures)) -%}
  {%- else -%}
    {#- Measures are declared once, on the first label. -#}
    {%- for label in element['labels'] -%}
      {%- if label | upper == name | upper -%}
        {%- do lines.append('    DEFAULT LABEL' ~ (' ' ~ options if options else '')) -%}
      {%- else -%}
        {%- do lines.append('    LABEL ' ~ dbt_bigquery_semantic_graph._quote_identifier(label)) -%}
      {%- endif -%}
      {%- do lines.extend(dbt_bigquery_semantic_graph._properties_lines(element, measures if loop.first else [])) -%}
    {%- endfor -%}
  {%- endif -%}
  {{ return(lines | join('\n')) }}
{% endmacro %}


{% macro render_property_graph(relation, graph) %}
  {%- set nodes = [] -%}
  {%- for node in graph['nodes'] -%}
    {%- do nodes.append(dbt_bigquery_semantic_graph._element_lines(node, node['alias'], [], node['measures'])) -%}
  {%- endfor -%}

  {%- set edges = [] -%}
  {%- for edge in graph['edges'] -%}
    {%- set key_lines = [
      'SOURCE KEY (' ~ dbt_bigquery_semantic_graph._quote_identifiers(edge['source_columns']) ~ ') REFERENCES '
        ~ dbt_bigquery_semantic_graph._quote_identifier(edge['source_node'])
        ~ ' (' ~ dbt_bigquery_semantic_graph._quote_identifiers(edge['source_references']) ~ ')',
      'DESTINATION KEY (' ~ dbt_bigquery_semantic_graph._quote_identifiers(edge['destination_columns']) ~ ') REFERENCES '
        ~ dbt_bigquery_semantic_graph._quote_identifier(edge['destination_node'])
        ~ ' (' ~ dbt_bigquery_semantic_graph._quote_identifiers(edge['destination_references']) ~ ')',
    ] -%}
    {%- do edges.append(dbt_bigquery_semantic_graph._element_lines(edge, edge['name'], key_lines, [])) -%}
  {%- endfor -%}

  {%- set statement = 'CREATE OR REPLACE PROPERTY GRAPH ' ~ relation ~ '\nNODE TABLES (\n' ~ nodes | join(',\n') ~ '\n)' -%}
  {%- if edges | length > 0 -%}
    {%- set statement = statement ~ '\nEDGE TABLES (\n' ~ edges | join(',\n') ~ '\n)' -%}
  {%- endif -%}
  {{ return(statement) }}
{% endmacro %}
