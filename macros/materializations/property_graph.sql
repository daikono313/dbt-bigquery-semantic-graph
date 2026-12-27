{% materialization property_graph, adapter='bigquery' %}
  {%- set target_relation = this -%}
  {%- set checked = dbt_bigquery_semantic_graph.check_property_graph(fromyaml(sql)) -%}

  {%- for note in checked['notes'] -%}
    {%- do log("property_graph " ~ target_relation.identifier ~ ": " ~ note, info=true) -%}
  {%- endfor -%}
  {%- for warning in checked['warnings'] -%}
    {%- do exceptions.warn("property_graph " ~ target_relation.identifier ~ ": " ~ warning) -%}
  {%- endfor -%}
  {%- if checked['errors'] | length > 0 -%}
    {{ exceptions.raise_compiler_error(
      "property_graph " ~ target_relation.identifier ~ ": " ~ checked['errors'] | length ~ " problem(s) in the graph definition\n  - "
      ~ checked['errors'] | join("\n  - ")
    ) }}
  {%- endif -%}

  {{ run_hooks(pre_hooks) }}

  {% call statement('main') -%}
    {{ dbt_bigquery_semantic_graph.render_property_graph(target_relation, checked['graph']) }}
  {%- endcall %}

  {{ run_hooks(post_hooks) }}

  {# A property graph is not a table or a view, so nothing is added to the relation cache. #}
  {{ return({'relations': []}) }}
{% endmaterialization %}
