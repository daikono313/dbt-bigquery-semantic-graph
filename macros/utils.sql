{% macro _as_list(value) %}
  {%- if value is none -%}
    {{ return([]) }}
  {%- elif value is string or value is number -%}
    {{ return([value | string]) }}
  {%- elif value is mapping -%}
    {{ return([value]) }}
  {%- else -%}
    {{ return(value) }}
  {%- endif -%}
{% endmacro %}


{% macro _is_simple_identifier(name) %}
  {%- set letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_' -%}
  {%- set digits = '0123456789' -%}
  {%- set ns = namespace(ok=(name is string and name | length > 0)) -%}
  {%- if ns.ok -%}
    {%- for c in name -%}
      {%- if loop.first and c not in letters -%}
        {%- set ns.ok = false -%}
      {%- elif c not in letters and c not in digits -%}
        {%- set ns.ok = false -%}
      {%- endif -%}
    {%- endfor -%}
  {%- endif -%}
  {{ return(ns.ok) }}
{% endmacro %}


{% macro _quote_identifier(name) %}
  {%- if dbt_bigquery_semantic_graph._is_simple_identifier(name) -%}
    {{ return(name) }}
  {%- else -%}
    {{ return('`' ~ name ~ '`') }}
  {%- endif -%}
{% endmacro %}


{% macro _quote_identifiers(names) %}
  {%- set quoted = [] -%}
  {%- for name in names -%}
    {%- do quoted.append(dbt_bigquery_semantic_graph._quote_identifier(name)) -%}
  {%- endfor -%}
  {{ return(quoted | join(', ')) }}
{% endmacro %}


{% macro _string_literal(value) %}
  {%- set text = (value | string) | replace('\\', '\\\\') | replace('"', '\\"') | replace('\n', '\\n') | replace('\r', '\\r') -%}
  {{ return('"' ~ text ~ '"') }}
{% endmacro %}


{% macro _upper_list(values) %}
  {%- set result = [] -%}
  {%- for value in values -%}
    {%- do result.append(value | string | upper) -%}
  {%- endfor -%}
  {{ return(result) }}
{% endmacro %}


{# Names that sit on a cycle of the directed pairs [from, to]. Empty when there is no cycle. #}
{% macro _cycle_members(names, pairs) %}
  {%- set ns = namespace(remaining=names, changed=true) -%}
  {%- for _ in range(names | length) -%}
    {%- if ns.changed -%}
      {%- set keep = [] -%}
      {%- for name in ns.remaining -%}
        {%- set flags = namespace(incoming=false, outgoing=false) -%}
        {%- for pair in pairs -%}
          {%- if pair[0] in ns.remaining and pair[1] in ns.remaining -%}
            {%- if pair[1] == name -%}{%- set flags.incoming = true -%}{%- endif -%}
            {%- if pair[0] == name -%}{%- set flags.outgoing = true -%}{%- endif -%}
          {%- endif -%}
        {%- endfor -%}
        {%- if flags.incoming and flags.outgoing -%}
          {%- do keep.append(name) -%}
        {%- endif -%}
      {%- endfor -%}
      {%- set ns.changed = (keep | length) != (ns.remaining | length) -%}
      {%- set ns.remaining = keep -%}
    {%- endif -%}
  {%- endfor -%}
  {{ return(ns.remaining) }}
{% endmacro %}


{# Upper-cased tokens of a SQL expression. String literals collapse into __STR__. #}
{% macro _expression_tokens(expression) %}
  {%- set ns = namespace(out='', quote=none, escaped=false) -%}
  {%- for c in (expression | string) -%}
    {%- if ns.quote is not none -%}
      {%- if ns.escaped -%}
        {%- set ns.escaped = false -%}
      {%- elif c == '\\' -%}
        {%- set ns.escaped = true -%}
      {%- elif c == ns.quote -%}
        {%- set ns.quote = none -%}
      {%- endif -%}
    {%- elif c == "'" or c == '"' -%}
      {%- set ns.quote = c -%}
      {%- set ns.out = ns.out ~ ' __STR__ ' -%}
    {%- elif c in '(),*+-/=<>' -%}
      {%- set ns.out = ns.out ~ ' ' ~ c ~ ' ' -%}
    {%- else -%}
      {%- set ns.out = ns.out ~ c -%}
    {%- endif -%}
  {%- endfor -%}
  {{ return((ns.out | upper).split()) }}
{% endmacro %}
