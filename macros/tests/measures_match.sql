{% test measures_match(model, compare_to, measures, dimensions=none, start_node=none, tolerance=0) %}
  {%- set dimensions = dimensions if dimensions is not none else {} -%}
  {%- set dimension_count = dimensions | length -%}
  {%- if measures is not mapping or measures | length == 0 -%}
    {{ exceptions.raise_compiler_error("measures_match: `measures` must map a GRAPH_EXPAND column to an expression over `compare_to`, for example `{ Orders_total_amount: sum(amount) }`.") }}
  {%- endif -%}

with via_graph as (
  select
    {%- for graph_column in dimensions.keys() %}
    {{ graph_column }} as dimension_{{ loop.index }},
    {%- endfor %}
    {%- for graph_column in measures.keys() %}
    AGG({{ graph_column }}) as measure_{{ loop.index }}{{ "," if not loop.last }}
    {%- endfor %}
  from {{ dbt_bigquery_semantic_graph.graph_expand(model, start_node=start_node) }}
  {%- if dimension_count > 0 %}
  group by {{ range(1, dimension_count + 1) | join(', ') }}
  {%- endif %}
),

expected as (
  select
    {%- for expression in dimensions.values() %}
    {{ expression }} as dimension_{{ loop.index }},
    {%- endfor %}
    {%- for expression in measures.values() %}
    {{ expression }} as measure_{{ loop.index }}{{ "," if not loop.last }}
    {%- endfor %}
  from {{ compare_to }}
  {%- if dimension_count > 0 %}
  group by {{ range(1, dimension_count + 1) | join(', ') }}
  {%- endif %}
)

select
  {%- for graph_column in dimensions.keys() %}
  coalesce(g.dimension_{{ loop.index }}, e.dimension_{{ loop.index }}) as {{ graph_column }},
  {%- endfor %}
  {%- for graph_column in measures.keys() %}
  g.measure_{{ loop.index }} as {{ graph_column }}__graph,
  e.measure_{{ loop.index }} as {{ graph_column }}__expected{{ "," if not loop.last }}
  {%- endfor %}
from via_graph as g
{%- if dimension_count > 0 %}
full join expected as e
  on {% for _ in dimensions.keys() -%}
  to_json_string(g.dimension_{{ loop.index }}) = to_json_string(e.dimension_{{ loop.index }}){{ " and " if not loop.last }}
  {%- endfor %}
{%- else %}
cross join expected as e
{%- endif %}
where
  {%- for _ in measures.keys() %}
  {%- if tolerance == 0 %}
  g.measure_{{ loop.index }} is distinct from e.measure_{{ loop.index }}
  {%- else %}
  (g.measure_{{ loop.index }} is null) != (e.measure_{{ loop.index }} is null)
  or abs(g.measure_{{ loop.index }} - e.measure_{{ loop.index }}) > {{ tolerance }}
  {%- endif %}
  {{- " or" if not loop.last }}
  {%- endfor %}
{% endtest %}
