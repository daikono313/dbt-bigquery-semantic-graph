{#
  property_graph materialization (BigQuery).

  The model body is a YAML document, not SQL. It is parsed here and rendered
  into a single CREATE OR REPLACE PROPERTY GRAPH statement.

  First version: nodes, edges and simple measures. Descriptions, synonyms,
  derived measures and compile-time validation are not implemented yet.
#}
{% materialization property_graph, adapter='bigquery' %}
  {%- set target_relation = this -%}
  {%- set definition = fromyaml(sql) -%}
  {%- if definition is not mapping -%}
    {{ exceptions.raise_compiler_error("property_graph: the model body must be a YAML mapping with a `nodes` key.") }}
  {%- endif -%}

  {{ run_hooks(pre_hooks) }}

  {% call statement('main') -%}
    {{ dbt_bigquery_semantic_graph.render_property_graph(target_relation, definition) }}
  {%- endcall %}

  {{ run_hooks(post_hooks) }}

  {# A property graph is not a table or a view, so nothing is added to the relation cache. #}
  {{ return({'relations': []}) }}
{% endmaterialization %}
