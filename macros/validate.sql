{% macro _allowed_measure_aggregates() %}
  {{ return(['SUM', 'AVG', 'COUNT', 'MIN', 'MAX', 'AGG']) }}
{% endmacro %}


{% macro _unsupported_measure_aggregates() %}
  {{ return([
    'ANY_VALUE', 'APPROX_COUNT_DISTINCT', 'APPROX_QUANTILES', 'APPROX_TOP_COUNT', 'APPROX_TOP_SUM',
    'ARRAY_AGG', 'ARRAY_CONCAT_AGG', 'BIT_AND', 'BIT_OR', 'BIT_XOR', 'CORR', 'COUNTIF', 'COVAR_POP',
    'COVAR_SAMP', 'LOGICAL_AND', 'LOGICAL_OR', 'MAX_BY', 'MIN_BY', 'STDDEV', 'STDDEV_POP',
    'STDDEV_SAMP', 'STRING_AGG', 'VAR_POP', 'VAR_SAMP', 'VARIANCE',
  ]) }}
{% endmacro %}


{% macro _expression_keywords() %}
  {{ return([
    'ALL', 'AND', 'ANY', 'ARRAY', 'AS', 'ASC', 'AT', 'BETWEEN', 'BY', 'CASE', 'CAST', 'COLLATE', 'CURRENT',
    'DESC', 'DISTINCT', 'ELSE', 'END', 'ESCAPE', 'EXISTS', 'EXTRACT', 'FALSE', 'FROM', 'GROUP', 'IF', 'IGNORE',
    'IN', 'INTERVAL', 'IS', 'LIKE', 'NOT', 'NULL', 'NULLS', 'OR', 'ORDER', 'OVER', 'RESPECT', 'SELECT', 'SOME',
    'STRUCT', 'THEN', 'TO', 'TRUE', 'UNNEST', 'WHEN', 'WHERE', 'ZONE',
    'YEAR', 'ISOYEAR', 'QUARTER', 'MONTH', 'WEEK', 'ISOWEEK', 'DAY', 'DAYOFWEEK', 'DAYOFYEAR', 'HOUR', 'MINUTE',
    'SECOND', 'MILLISECOND', 'MICROSECOND', 'SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY',
    'SATURDAY', 'DATE', 'TIME', 'DATETIME', 'TIMESTAMP',
    'INT64', 'INT', 'INTEGER', 'FLOAT64', 'NUMERIC', 'BIGNUMERIC', 'DECIMAL', 'BIGDECIMAL', 'STRING', 'BYTES',
    'BOOL', 'BOOLEAN', 'JSON', 'GEOGRAPHY',
  ]) }}
{% endmacro %}


{% macro _check_measure_expression(expression) %}
  {%- set errors = [] -%}
  {%- set references = [] -%}
  {%- set columns = [] -%}
  {%- set keywords = dbt_bigquery_semantic_graph._expression_keywords() -%}
  {%- set tokens = dbt_bigquery_semantic_graph._expression_tokens(expression) -%}
  {%- set count = tokens | length -%}
  {%- set allowed = dbt_bigquery_semantic_graph._allowed_measure_aggregates() -%}
  {%- set unsupported = dbt_bigquery_semantic_graph._unsupported_measure_aggregates() -%}
  {%- set ns = namespace(aggregates=0, unsupported=0) -%}

  {%- if 'SELECT' in tokens -%}
    {%- do errors.append("subqueries are not allowed in a measure.") -%}
  {%- endif -%}
  {%- if 'OVER' in tokens -%}
    {%- do errors.append("window functions (`OVER`) are not allowed in a measure.") -%}
  {%- endif -%}
  {%- if 'WHERE' in tokens -%}
    {%- do errors.append("`WHERE` is not allowed in a measure. Use a conditional expression such as `SUM(IF(condition, value, 0))`.") -%}
  {%- endif -%}

  {%- for token in tokens -%}
    {%- set i = loop.index0 -%}
    {%- set next = tokens[i + 1] if i + 1 < count else '' -%}
    {%- set second = tokens[i + 2] if i + 2 < count else '' -%}
    {%- set third = tokens[i + 3] if i + 3 < count else '' -%}

    {%- set previous = tokens[i - 1] if i > 0 else '' -%}
    {%- set base = (token | replace('`', '')).split('.')[0] -%}
    {%- set is_name = base | length > 0 and base[0] in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ_' and token != '__STR__' -%}
    {%- set is_measure_reference = previous == '(' and i > 1 and tokens[i - 2] == 'AGG' -%}
    {%- set is_literal_prefix = next == '__STR__' and token in ['R', 'B', 'RB', 'BR'] -%}
    {%- if is_name and next != '(' and base not in keywords and base != 'SAFE' and not is_measure_reference and not is_literal_prefix and base not in columns -%}
      {%- do columns.append(base) -%}
    {%- endif -%}

    {%- if token == 'GROUP' and next == 'BY' -%}
      {%- do errors.append("`GROUP BY` is not allowed in a measure.") -%}
    {%- endif -%}

    {%- if next == '(' -%}
      {%- if token in allowed -%}
        {%- set ns.aggregates = ns.aggregates + 1 -%}
      {%- elif token in unsupported -%}
        {%- set ns.unsupported = ns.unsupported + 1 -%}
        {%- do errors.append("aggregate function `" ~ token ~ "` is not allowed in a measure. BigQuery accepts SUM, AVG, COUNT, MIN, MAX and AGG.") -%}
      {%- endif -%}

      {%- if token == 'COUNT' -%}
        {%- set literal = second in ['*', '__STR__', 'TRUE', 'FALSE', 'NULL'] or (second | replace('.', '')).isdigit() -%}
        {%- if literal and third == ')' -%}
          {%- do errors.append("`COUNT(*)` and `COUNT(<literal>)` are not allowed in a measure. Count a column instead, for example `COUNT(order_id)`.") -%}
        {%- endif -%}
      {%- endif -%}

      {%- if token == 'AGG' -%}
        {%- if second == 'DISTINCT' -%}
          {%- do errors.append("`DISTINCT` cannot be used with `AGG()`.") -%}
        {%- elif third != ')' -%}
          {%- do errors.append("`AGG()` takes the name of one measure, for example `AGG(total_amount)`.") -%}
        {%- else -%}
          {%- do references.append(second | replace('`', '')) -%}
        {%- endif -%}
      {%- endif -%}
    {%- endif -%}
  {%- endfor -%}

  {%- if ns.aggregates == 0 and ns.unsupported == 0 -%}
    {%- do errors.append("a measure must aggregate: use SUM, AVG, COUNT, MIN or MAX over a property, or AGG over another measure.") -%}
  {%- endif -%}

  {{ return({'errors': errors, 'references': references, 'columns': columns}) }}
{% endmacro %}


{% macro _check_name(name, where, errors, warnings) %}
  {%- if '`' in name -%}
    {%- do errors.append(where ~ ": a name cannot contain a backtick.") -%}
  {%- elif not dbt_bigquery_semantic_graph._is_simple_identifier(name) -%}
    {%- do warnings.append(where ~ ": the name is not a plain identifier (ASCII letters, digits and underscores, not starting with a digit). It works, but natural-language interfaces handle plain names more reliably.") -%}
  {%- endif -%}
{% endmacro %}


{% macro _effective_labels(element, name) %}
  {{ return(element['labels'] if element['labels'] | length > 0 else [name]) }}
{% endmacro %}


{% macro _check_labels(element, name, where, kind, label_owners, errors, warnings) %}
  {%- set seen = [] -%}
  {%- set upper_labels = dbt_bigquery_semantic_graph._upper_list(element['labels']) -%}
  {%- for label in element['labels'] -%}
    {%- do dbt_bigquery_semantic_graph._check_name(label, where ~ ", label `" ~ label ~ "`", errors, warnings) -%}
    {%- if label | upper in seen -%}
      {%- do errors.append(where ~ ": label `" ~ label ~ "` is listed more than once.") -%}
    {%- endif -%}
    {%- do seen.append(label | upper) -%}
  {%- endfor -%}
  {%- set has_metadata = element['description'] or element['synonyms'] | length > 0 or element['extensions'] | length > 0 -%}
  {%- if element['labels'] | length > 0 and has_metadata and name | upper not in upper_labels -%}
    {%- do errors.append(where ~ ": `description`, `synonyms` and `extensions` belong to the default label. Add `" ~ name ~ "` to `labels`, or remove them.") -%}
  {%- endif -%}

  {%- set signature = none if element['all_columns'] else dbt_bigquery_semantic_graph._upper_list(element['properties'] | map(attribute='name') | list) | sort | join(', ') -%}
  {%- for label in dbt_bigquery_semantic_graph._effective_labels(element, name) -%}
    {%- set key = label | upper -%}
    {%- if key not in label_owners -%}
      {%- do label_owners.update({key: {'where': where, 'kind': kind, 'signature': signature}}) -%}
    {%- else -%}
      {%- set owner = label_owners[key] -%}
      {%- if owner['kind'] != kind -%}
        {%- do errors.append(where ~ ": label `" ~ label ~ "` is already used by " ~ owner['where'] ~ ". A node and an edge cannot share a label.") -%}
      {%- elif signature is not none and owner['signature'] is not none and signature != owner['signature'] -%}
        {%- do errors.append(where ~ ": label `" ~ label ~ "` is also used by " ~ owner['where'] ~ " with different properties (" ~ owner['signature'] | lower ~ "). Elements that share a label must list the same properties.") -%}
      {%- endif -%}
    {%- endif -%}
  {%- endfor -%}
{% endmacro %}


{% macro _check_columns(names, where, what, errors) %}
  {%- for name in names -%}
    {%- if '`' in name | string -%}
      {%- do errors.append(where ~ ": " ~ what ~ " column `" ~ name | replace('`', "'") ~ "` cannot contain a backtick.") -%}
    {%- endif -%}
  {%- endfor -%}
{% endmacro %}


{% macro _check_properties(element, where, kind, upper_key, has_measures, property_owners, errors, warnings) %}
  {%- set local_names = [] -%}
  {%- for property in element['properties'] -%}
    {%- set property_where = where ~ ", property `" ~ property['name'] ~ "`" -%}
    {%- set upper_name = property['name'] | upper -%}
    {%- do dbt_bigquery_semantic_graph._check_name(property['name'], property_where, errors, warnings) -%}
    {%- if upper_name in local_names -%}
      {%- do errors.append(property_where ~ ": the name is used more than once in this " ~ kind ~ ".") -%}
    {%- endif -%}
    {%- do local_names.append(upper_name) -%}
    {%- if upper_name not in property_owners -%}
      {%- do property_owners.update({upper_name: where}) -%}
    {%- endif -%}
    {%- if has_measures and property['expr'] is not none and upper_name in upper_key
        and (property['expr'] | string | trim | replace('`', '') | upper) != upper_name -%}
      {%- do errors.append(property_where ~ ": a property cannot have the name of a key column and a different expression when the graph has measures. Rename the property.") -%}
    {%- endif -%}
  {%- endfor -%}
  {%- do dbt_bigquery_semantic_graph._check_columns(element['except'], where, '`properties_except`', errors) -%}
{% endmacro %}


{% macro _check_synonyms(item, where, seen, warnings) %}
  {%- for synonym in item['synonyms'] -%}
    {%- set key = synonym | string | lower -%}
    {%- if key in seen -%}
      {%- do warnings.append(where ~ ": synonym `" ~ synonym ~ "` is also used by " ~ seen[key] ~ ".") -%}
    {%- else -%}
      {%- do seen.update({key: where}) -%}
    {%- endif -%}
  {%- endfor -%}
{% endmacro %}


{% macro validate_property_graph(graph) %}
  {%- set errors = [] -%}
  {%- set warnings = [] -%}
  {%- set notes = [] -%}
  {%- set element_names = {} -%}
  {%- set property_owners = {} -%}
  {%- set measure_owners = {} -%}
  {%- set synonyms_seen = {} -%}
  {%- set nodes_by_alias = {} -%}
  {%- set label_owners = {} -%}
  {%- set nodes = graph['nodes'] | selectattr('complete') | list -%}

  {%- for node in nodes -%}
    {%- set where = "node `" ~ node['alias'] ~ "`" -%}
    {%- do dbt_bigquery_semantic_graph._check_name(node['alias'], where, errors, warnings) -%}
    {%- set upper_alias = node['alias'] | upper -%}
    {%- if upper_alias in element_names -%}
      {%- do errors.append(where ~ ": the alias is used more than once. Node and edge names must be unique in a graph (case-insensitive).") -%}
    {%- else -%}
      {%- do element_names.update({upper_alias: where}) -%}
      {%- do nodes_by_alias.update({node['alias']: node}) -%}
    {%- endif -%}

    {%- if node['key'] | length == 0 -%}
      {%- do errors.append(where ~ ": `key` must name at least one column.") -%}
    {%- endif -%}
    {%- do dbt_bigquery_semantic_graph._check_labels(node, node['alias'], where, 'node', label_owners, errors, warnings) -%}
    {%- if node['measures'] | length > 0 and node['all_columns'] -%}
      {%- do errors.append(where ~ ": a node with measures must list its `properties`. BigQuery does not accept measures together with all columns.") -%}
    {%- endif -%}

    {%- do dbt_bigquery_semantic_graph._check_columns(node['key'], where, '`key`', errors) -%}
    {%- do dbt_bigquery_semantic_graph._check_properties(node, where, 'node', dbt_bigquery_semantic_graph._upper_list(node['key']), graph['has_measures'], property_owners, errors, warnings) -%}
  {%- endfor -%}

  {%- for edge in graph['edges'] -%}
    {%- if edge['valid'] -%}
      {%- set where = "edge `" ~ edge['name'] ~ "`" -%}
      {%- do dbt_bigquery_semantic_graph._check_properties(edge, where, 'edge', [], false, property_owners, errors, warnings) -%}
      {#- An edge along a foreign key takes its key from the source node, where it is already checked. -#}
      {%- set own_columns = [] if edge['kind'] == 'reference' else edge['key'] + edge['source_columns'] + edge['source_references'] -%}
      {%- do dbt_bigquery_semantic_graph._check_columns(own_columns + edge['destination_columns'] + edge['destination_references'], where, 'a key or `on`', errors) -%}
    {%- endif -%}
  {%- endfor -%}

  {%- for node in nodes -%}
    {%- set where = "node `" ~ node['alias'] ~ "`" -%}
    {%- set local_properties = dbt_bigquery_semantic_graph._upper_list(node['properties'] | map(attribute='name') | list) -%}
    {%- set local_measures = dbt_bigquery_semantic_graph._upper_list(node['measures'] | map(attribute='name') | list) -%}
    {%- set dependencies = [] -%}
    {%- for measure in node['measures'] -%}
      {%- set measure_where = where ~ ", measure `" ~ measure['name'] ~ "`" -%}
      {%- set upper_name = measure['name'] | upper -%}
      {%- do dbt_bigquery_semantic_graph._check_name(measure['name'], measure_where, errors, warnings) -%}

      {%- if upper_name in measure_owners -%}
        {%- do errors.append(measure_where ~ ": the name is already used by a measure of " ~ measure_owners[upper_name] ~ ". Measure names must be unique in a graph.") -%}
      {%- else -%}
        {%- do measure_owners.update({upper_name: where}) -%}
      {%- endif -%}
      {%- if upper_name in property_owners -%}
        {%- do errors.append(measure_where ~ ": the name is already used by a property of " ~ property_owners[upper_name] ~ ". A measure cannot share its name with any property in the graph.") -%}
      {%- endif -%}

      {%- set checked = dbt_bigquery_semantic_graph._check_measure_expression(measure['expr']) -%}
      {%- for message in checked['errors'] -%}
        {%- do errors.append(measure_where ~ ": " ~ message) -%}
      {%- endfor -%}
      {%- if not node['all_columns'] -%}
        {%- for column in checked['columns'] -%}
          {%- if column not in local_properties and column not in local_measures -%}
            {%- do warnings.append(measure_where ~ ": `" ~ column | lower ~ "` is not a property of " ~ where ~ ". A measure can only use properties, so add the column to `properties`.") -%}
          {%- endif -%}
        {%- endfor -%}
      {%- endif -%}
      {%- for reference in checked['references'] -%}
        {%- if reference in local_measures -%}
          {%- do dependencies.append([upper_name, reference]) -%}
        {%- else -%}
          {%- set ns = namespace(owner=none) -%}
          {%- for other in nodes -%}
            {%- if reference in dbt_bigquery_semantic_graph._upper_list(other['measures'] | map(attribute='name') | list) -%}
              {%- set ns.owner = other['alias'] -%}
            {%- endif -%}
          {%- endfor -%}
          {%- if ns.owner is not none -%}
            {%- do errors.append(measure_where ~ ": `AGG(" ~ reference | lower ~ ")` refers to a measure of node `" ~ ns.owner ~ "`. A measure can only reference measures of its own node.") -%}
          {%- else -%}
            {%- do errors.append(measure_where ~ ": `AGG(" ~ reference | lower ~ ")` refers to a measure that does not exist.") -%}
          {%- endif -%}
        {%- endif -%}
      {%- endfor -%}
    {%- endfor -%}
    {%- set cycle = dbt_bigquery_semantic_graph._cycle_members(local_measures, dependencies) -%}
    {%- if cycle | length > 0 -%}
      {%- do errors.append(where ~ ": measures reference each other in a cycle: " ~ cycle | join(', ') | lower ~ ".") -%}
    {%- endif -%}
  {%- endfor -%}

  {%- set many_to_one = [] -%}
  {%- for edge in graph['edges'] -%}
    {%- set where = "edge `" ~ edge['name'] ~ "`" -%}
    {%- do dbt_bigquery_semantic_graph._check_name(edge['name'], where, errors, warnings) -%}
    {%- set upper_name = edge['name'] | upper -%}
    {%- if upper_name in element_names -%}
      {%- do errors.append(where ~ ": the name is already used by " ~ element_names[upper_name] ~ ". Node and edge names must be unique in a graph (case-insensitive).") -%}
    {%- else -%}
      {%- do element_names.update({upper_name: where}) -%}
    {%- endif -%}

    {%- if edge['valid'] and edge['source_node'] in nodes_by_alias and edge['destination_node'] in nodes_by_alias -%}
      {%- do dbt_bigquery_semantic_graph._check_labels(edge, edge['name'], where, 'edge', label_owners, errors, warnings) -%}
      {%- set source = nodes_by_alias[edge['source_node']] -%}
      {%- set destination = nodes_by_alias[edge['destination_node']] -%}
      {%- if edge['key'] | length == 0 -%}
        {%- do errors.append(where ~ ": `key` must name at least one column.") -%}
      {%- endif -%}

      {%- set on_source_table = edge['table'] == source['table']
          and dbt_bigquery_semantic_graph._upper_list(edge['key']) | sort == dbt_bigquery_semantic_graph._upper_list(source['key']) | sort
          and dbt_bigquery_semantic_graph._upper_list(edge['source_columns']) | sort == dbt_bigquery_semantic_graph._upper_list(source['key']) | sort
          and dbt_bigquery_semantic_graph._upper_list(edge['source_references']) | sort == dbt_bigquery_semantic_graph._upper_list(source['key']) | sort -%}
      {%- set reaches_key = dbt_bigquery_semantic_graph._upper_list(edge['destination_references']) | sort == dbt_bigquery_semantic_graph._upper_list(destination['key']) | sort -%}

      {%- if graph['graph_expand_checks'] -%}
        {%- if on_source_table and reaches_key -%}
          {%- do many_to_one.append([edge['source_node'], edge['destination_node']]) -%}
        {%- elif edge['kind'] == 'reference' -%}
          {%- do errors.append(where ~ ": `on` must map to the key of node `" ~ destination['alias'] ~ "` (" ~ destination['key'] | join(', ') ~ "), but maps to (" ~ edge['destination_references'] | join(', ') ~ "). GRAPH_EXPAND ignores an edge that does not reach the key of its target.") -%}
        {%- else -%}
          {%- do warnings.append(where ~ ": GRAPH_EXPAND ignores this edge, because it is not a many-to-one edge defined on the table of its source node. It is still available to GQL queries.") -%}
        {%- endif -%}
      {%- endif -%}
    {%- endif -%}
  {%- endfor -%}

  {%- if graph['graph_expand_checks'] -%}
    {%- set aliases = nodes_by_alias.keys() | list -%}
    {%- set cycle = dbt_bigquery_semantic_graph._cycle_members(aliases, many_to_one) -%}
    {%- if cycle | length > 0 -%}
      {%- do errors.append("graph: the edges form a cycle through " ~ cycle | join(', ') ~ ". GRAPH_EXPAND needs an acyclic graph. If this graph is only read with GQL, set `graph_expand_checks: false`.") -%}
    {%- else -%}
      {%- set roots = [] -%}
      {%- for alias in aliases -%}
        {%- set ns = namespace(incoming=false) -%}
        {%- for pair in many_to_one -%}
          {%- if pair[1] == alias -%}{%- set ns.incoming = true -%}{%- endif -%}
        {%- endfor -%}
        {%- if not ns.incoming -%}
          {%- do roots.append(alias) -%}
        {%- endif -%}
      {%- endfor -%}
      {%- if roots | length > 1 -%}
        {%- do notes.append("GRAPH_EXPAND needs `start_node`, because the graph has more than one root node: " ~ roots | join(', ') ~ ".") -%}
      {%- endif -%}
    {%- endif -%}
  {%- endif -%}

  {#- In definition order, so that the warning names the item written later. -#}
  {%- for node in nodes -%}
    {%- set where = "node `" ~ node['alias'] ~ "`" -%}
    {%- do dbt_bigquery_semantic_graph._check_synonyms(node, where, synonyms_seen, warnings) -%}
    {%- for property in node['properties'] -%}
      {%- do dbt_bigquery_semantic_graph._check_synonyms(property, where ~ ", property `" ~ property['name'] ~ "`", synonyms_seen, warnings) -%}
    {%- endfor -%}
    {%- for measure in node['measures'] -%}
      {%- do dbt_bigquery_semantic_graph._check_synonyms(measure, where ~ ", measure `" ~ measure['name'] ~ "`", synonyms_seen, warnings) -%}
    {%- endfor -%}
  {%- endfor -%}
  {%- for edge in graph['edges'] -%}
    {%- set where = "edge `" ~ edge['name'] ~ "`" -%}
    {%- do dbt_bigquery_semantic_graph._check_synonyms(edge, where, synonyms_seen, warnings) -%}
    {%- for property in edge.get('properties', []) -%}
      {%- do dbt_bigquery_semantic_graph._check_synonyms(property, where ~ ", property `" ~ property['name'] ~ "`", synonyms_seen, warnings) -%}
    {%- endfor -%}
  {%- endfor -%}

  {{ return({'errors': errors, 'warnings': warnings, 'notes': notes}) }}
{% endmacro %}


{% macro check_property_graph(definition) %}
  {%- set normalized = dbt_bigquery_semantic_graph.normalize_property_graph(definition) -%}
  {%- set validated = dbt_bigquery_semantic_graph.validate_property_graph(normalized['graph']) -%}
  {{ return({
    'graph': normalized['graph'],
    'errors': normalized['errors'] + validated['errors'],
    'warnings': validated['warnings'],
    'notes': validated['notes'],
  }) }}
{% endmacro %}
