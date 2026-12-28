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


{# Always quoted, so that reserved words such as Order or group can be used as names. #}
{% macro _quote_identifier(name) %}
  {{ return('`' ~ name ~ '`') }}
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


{# String literals collapse into __STR__ and comments are dropped, so keywords inside them are not mistaken for SQL. #}
{% macro _expression_tokens(expression) %}
  {%- set text = expression | string -%}
  {%- set length = text | length -%}
  {%- set ns = namespace(out='', quote=none, escaped=false, comment=none, skip=false) -%}
  {%- for i in range(length) -%}
    {%- set c = text[i] -%}
    {%- set following = text[i + 1] if i + 1 < length else '' -%}
    {%- if ns.skip -%}
      {%- set ns.skip = false -%}
    {%- elif ns.comment == 'line' -%}
      {%- if c == '\n' -%}
        {%- set ns.comment = none -%}
        {%- set ns.out = ns.out ~ ' ' -%}
      {%- endif -%}
    {%- elif ns.comment == 'block' -%}
      {%- if c == '*' and following == '/' -%}
        {%- set ns.comment = none -%}
        {%- set ns.skip = true -%}
        {%- set ns.out = ns.out ~ ' ' -%}
      {%- endif -%}
    {%- elif ns.quote is none and ((c == '-' and following == '-') or c == '#') -%}
      {%- set ns.comment = 'line' -%}
    {%- elif ns.quote is none and c == '/' and following == '*' -%}
      {%- set ns.comment = 'block' -%}
      {%- set ns.skip = true -%}
    {%- elif ns.quote is not none -%}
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
    {%- elif c in '(),*+-/=<>!|%[];:&^~' -%}
      {%- set ns.out = ns.out ~ ' ' ~ c ~ ' ' -%}
    {%- else -%}
      {%- set ns.out = ns.out ~ c -%}
    {%- endif -%}
  {%- endfor -%}
  {{ return((ns.out | upper).split()) }}
{% endmacro %}


{# With --empty, ref() renders a zero-row subquery. A graph needs the table itself. #}
{% macro _table_name(value) %}
  {%- set text = value | string | trim -%}
  {%- set prefix = '(select * from ' -%}
  {%- set suffix = ' where false limit 0)' -%}
  {%- if text.startswith(prefix) and text.endswith(suffix) -%}
    {{ return(text[prefix | length:(text | length) - (suffix | length)]) }}
  {%- endif -%}
  {{ return(value) }}
{% endmacro %}
