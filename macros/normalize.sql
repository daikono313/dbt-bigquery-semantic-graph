{% macro _check_keys(item, allowed, where, errors) %}
  {%- for key in item.keys() -%}
    {%- if key not in allowed -%}
      {%- do errors.append(where ~ ": unknown key `" ~ key ~ "`. Allowed keys: " ~ allowed | join(', ') ~ ".") -%}
    {%- endif -%}
  {%- endfor -%}
{% endmacro %}


{% macro _normalize_metadata(item, where, errors) %}
  {%- set synonyms = item.get('synonyms') -%}
  {%- set extensions = item.get('extensions') -%}
  {%- if synonyms is not none and (synonyms is string or synonyms is mapping) -%}
    {%- do errors.append(where ~ ": `synonyms` must be a list of strings.") -%}
    {%- set synonyms = none -%}
  {%- endif -%}
  {%- if extensions is not none and extensions is not mapping -%}
    {%- do errors.append(where ~ ": `extensions` must be a mapping of names to values.") -%}
    {%- set extensions = none -%}
  {%- endif -%}
  {{ return({
    'description': item.get('description'),
    'synonyms': synonyms if synonyms is not none else [],
    'extensions': extensions if extensions is not none else {},
  }) }}
{% endmacro %}


{% macro _normalize_properties(raw, where, errors) %}
  {%- set properties = [] -%}
  {%- if raw is string or raw is mapping -%}
    {%- do errors.append(where ~ ": `properties` must be a list, or `all`.") -%}
  {%- else -%}
    {%- for item in raw -%}
      {%- if item is mapping -%}
        {%- set item_where = where ~ ", property `" ~ item.get('name', loop.index0) ~ "`" -%}
        {%- do dbt_bigquery_semantic_graph._check_keys(item, ['name', 'expr', 'description', 'synonyms', 'extensions'], item_where, errors) -%}
        {%- if item.get('name') is none -%}
          {%- do errors.append(item_where ~ ": `name` is required.") -%}
        {%- else -%}
          {%- set property = dbt_bigquery_semantic_graph._normalize_metadata(item, item_where, errors) -%}
          {%- do property.update({'name': item['name'] | string, 'expr': item.get('expr')}) -%}
          {%- do properties.append(property) -%}
        {%- endif -%}
      {%- else -%}
        {%- do properties.append({'name': item | string, 'expr': none, 'description': none, 'synonyms': [], 'extensions': {}}) -%}
      {%- endif -%}
    {%- endfor -%}
  {%- endif -%}
  {{ return(properties) }}
{% endmacro %}


{% macro _normalize_property_selection(raw, default_all, where, errors) %}
  {%- set raw_properties = raw.get('properties') -%}
  {%- set raw_except = raw.get('properties_except') -%}
  {%- set selection = {'properties': [], 'all_columns': false, 'except': []} -%}
  {%- if raw_except is not none -%}
    {%- if raw_properties is not none and raw_properties != 'all' -%}
      {%- do errors.append(where ~ ": use either `properties` or `properties_except`, not both.") -%}
    {%- endif -%}
    {%- if raw_except is mapping -%}
      {%- do errors.append(where ~ ": `properties_except` must be a list of column names.") -%}
      {%- set raw_except = [] -%}
    {%- endif -%}
    {%- do selection.update({'all_columns': true, 'except': dbt_bigquery_semantic_graph._as_list(raw_except)}) -%}
  {%- elif raw_properties == 'all' or (raw_properties is none and default_all) -%}
    {%- do selection.update({'all_columns': true}) -%}
  {%- elif raw_properties is not none -%}
    {%- do selection.update({'properties': dbt_bigquery_semantic_graph._normalize_properties(raw_properties, where, errors)}) -%}
  {%- endif -%}
  {{ return(selection) }}
{% endmacro %}


{% macro _normalize_labels(raw, where, errors) %}
  {%- set labels = [] -%}
  {%- if raw.get('labels') is not none -%}
    {%- if raw['labels'] is mapping -%}
      {%- do errors.append(where ~ ": `labels` must be a list of names.") -%}
    {%- else -%}
      {%- for label in dbt_bigquery_semantic_graph._as_list(raw['labels']) -%}
        {%- do labels.append(label | string) -%}
      {%- endfor -%}
    {%- endif -%}
  {%- endif -%}
  {{ return(labels) }}
{% endmacro %}


{% macro _normalize_measures(raw, where, errors) %}
  {%- set measures = [] -%}
  {%- if raw is string or raw is mapping -%}
    {%- do errors.append(where ~ ": `measures` must be a list.") -%}
  {%- else -%}
    {%- for item in raw -%}
      {%- if item is not mapping -%}
        {%- do errors.append(where ~ ": each measure must be a mapping with `name` and `expr`.") -%}
      {%- else -%}
        {%- set item_where = where ~ ", measure `" ~ item.get('name', loop.index0) ~ "`" -%}
        {%- do dbt_bigquery_semantic_graph._check_keys(item, ['name', 'expr', 'description', 'synonyms', 'extensions'], item_where, errors) -%}
        {%- if item.get('name') is none or item.get('expr') is none -%}
          {%- do errors.append(item_where ~ ": `name` and `expr` are required.") -%}
        {%- else -%}
          {%- set measure = dbt_bigquery_semantic_graph._normalize_metadata(item, item_where, errors) -%}
          {%- do measure.update({'name': item['name'] | string, 'expr': item['expr'] | string}) -%}
          {%- do measures.append(measure) -%}
        {%- endif -%}
      {%- endif -%}
    {%- endfor -%}
  {%- endif -%}
  {{ return(measures) }}
{% endmacro %}


{% macro _normalize_column_map(raw, where, errors) %}
  {%- set columns = [] -%}
  {%- set references = [] -%}
  {%- if raw is not mapping or raw | length == 0 -%}
    {%- do errors.append(where ~ ": `on` must be a mapping of an edge table column to a node column, for example `{ customer_id: customer_id }`.") -%}
  {%- else -%}
    {%- for column, reference in raw.items() -%}
      {%- do columns.append(column | string) -%}
      {%- do references.append(reference | string) -%}
    {%- endfor -%}
  {%- endif -%}
  {{ return({'columns': columns, 'references': references}) }}
{% endmacro %}


{% macro _normalize_node(raw, index, errors) %}
  {%- set where = "node `" ~ raw.get('alias', index) ~ "`" -%}
  {%- do dbt_bigquery_semantic_graph._check_keys(raw, ['table', 'alias', 'key', 'labels', 'description', 'synonyms', 'extensions', 'properties', 'properties_except', 'measures'], where, errors) -%}
  {%- set node = dbt_bigquery_semantic_graph._normalize_metadata(raw, where, errors) -%}
  {%- set ns = namespace(complete=true) -%}
  {%- for required in ['table', 'alias', 'key'] -%}
    {%- if raw.get(required) is none -%}
      {%- do errors.append(where ~ ": `" ~ required ~ "` is required.") -%}
      {%- set ns.complete = false -%}
    {%- endif -%}
  {%- endfor -%}
  {%- do node.update({
    'complete': ns.complete,
    'table': dbt_bigquery_semantic_graph._table_name(raw.get('table')),
    'alias': raw.get('alias') | string,
    'key': dbt_bigquery_semantic_graph._as_list(raw.get('key')),
    'labels': dbt_bigquery_semantic_graph._normalize_labels(raw, where, errors),
    'measures': [],
  }) -%}
  {%- do node.update(dbt_bigquery_semantic_graph._normalize_property_selection(raw, true, where, errors)) -%}
  {%- if raw.get('measures') is not none -%}
    {%- do node.update({'measures': dbt_bigquery_semantic_graph._normalize_measures(raw['measures'], where, errors)}) -%}
  {%- endif -%}
  {{ return(node) }}
{% endmacro %}


{% macro _normalize_edge(raw, index, nodes_by_alias, errors) %}
  {%- set is_reference = 'from' in raw or 'to' in raw or 'on' in raw -%}
  {%- set is_table = 'table' in raw or 'source' in raw or 'destination' in raw -%}
  {%- set default_name = (raw.get('from') ~ '_' ~ raw.get('to')) if (raw.get('from') and raw.get('to')) else index -%}
  {%- set name = raw.get('name', default_name) | string -%}
  {%- set where = "edge `" ~ name ~ "`" -%}
  {%- set edge = dbt_bigquery_semantic_graph._normalize_metadata(raw, where, errors) -%}
  {%- do edge.update({'name': name, 'valid': false}) -%}

  {%- if is_reference and is_table -%}
    {%- do errors.append(where ~ ": use either `from`/`to`/`on` or `table`/`key`/`source`/`destination`, not both.") -%}
  {%- elif is_reference -%}
    {%- do dbt_bigquery_semantic_graph._check_keys(raw, ['name', 'from', 'to', 'on', 'labels', 'description', 'synonyms', 'extensions'], where, errors) -%}
    {%- set ns = namespace(ok=true) -%}
    {%- for required in ['from', 'to', 'on'] -%}
      {%- if raw.get(required) is none -%}
        {%- do errors.append(where ~ ": `" ~ required ~ "` is required.") -%}
        {%- set ns.ok = false -%}
      {%- endif -%}
    {%- endfor -%}
    {%- for endpoint in ['from', 'to'] -%}
      {%- if raw.get(endpoint) is not none and raw[endpoint] | string not in nodes_by_alias -%}
        {%- do errors.append(where ~ ": `" ~ endpoint ~ ": " ~ raw[endpoint] ~ "` is not the alias of a node. Nodes: " ~ nodes_by_alias.keys() | join(', ') ~ ".") -%}
        {%- set ns.ok = false -%}
      {%- endif -%}
    {%- endfor -%}
    {%- if ns.ok -%}
      {%- set source = nodes_by_alias[raw['from'] | string] -%}
      {%- set destination = dbt_bigquery_semantic_graph._normalize_column_map(raw['on'], where, errors) -%}
      {%- do edge.update({
        'valid': true,
        'kind': 'reference',
        'table': source['table'],
        'key': source['key'],
        'source_node': source['alias'],
        'source_columns': source['key'],
        'source_references': source['key'],
        'destination_node': raw['to'] | string,
        'destination_columns': destination['columns'],
        'destination_references': destination['references'],
        'labels': dbt_bigquery_semantic_graph._normalize_labels(raw, where, errors),
        'properties': [],
        'all_columns': false,
        'except': [],
      }) -%}
    {%- endif -%}
  {%- elif is_table -%}
    {%- do dbt_bigquery_semantic_graph._check_keys(raw, ['name', 'table', 'key', 'source', 'destination', 'labels', 'properties', 'properties_except', 'description', 'synonyms', 'extensions'], where, errors) -%}
    {%- set ns = namespace(ok=true) -%}
    {%- for required in ['name', 'table', 'key', 'source', 'destination'] -%}
      {%- if raw.get(required) is none -%}
        {%- do errors.append(where ~ ": `" ~ required ~ "` is required.") -%}
        {%- set ns.ok = false -%}
      {%- endif -%}
    {%- endfor -%}
    {%- set endpoints = {} -%}
    {%- for endpoint in ['source', 'destination'] -%}
      {%- set raw_endpoint = raw.get(endpoint) -%}
      {%- if raw_endpoint is not none -%}
        {%- if raw_endpoint is not mapping or raw_endpoint.get('node') is none or raw_endpoint.get('on') is none -%}
          {%- do errors.append(where ~ ": `" ~ endpoint ~ "` must be a mapping with `node` and `on`.") -%}
          {%- set ns.ok = false -%}
        {%- elif raw_endpoint['node'] | string not in nodes_by_alias -%}
          {%- do errors.append(where ~ ": `" ~ endpoint ~ ".node: " ~ raw_endpoint['node'] ~ "` is not the alias of a node. Nodes: " ~ nodes_by_alias.keys() | join(', ') ~ ".") -%}
          {%- set ns.ok = false -%}
        {%- else -%}
          {%- do dbt_bigquery_semantic_graph._check_keys(raw_endpoint, ['node', 'on'], where ~ ", " ~ endpoint, errors) -%}
          {%- do endpoints.update({endpoint: dbt_bigquery_semantic_graph._normalize_column_map(raw_endpoint['on'], where ~ ", " ~ endpoint, errors)}) -%}
        {%- endif -%}
      {%- endif -%}
    {%- endfor -%}
    {%- if ns.ok -%}
      {%- do edge.update({
        'valid': true,
        'kind': 'table',
        'table': dbt_bigquery_semantic_graph._table_name(raw['table']),
        'key': dbt_bigquery_semantic_graph._as_list(raw['key']),
        'source_node': raw['source']['node'] | string,
        'source_columns': endpoints['source']['columns'],
        'source_references': endpoints['source']['references'],
        'destination_node': raw['destination']['node'] | string,
        'destination_columns': endpoints['destination']['columns'],
        'destination_references': endpoints['destination']['references'],
        'labels': dbt_bigquery_semantic_graph._normalize_labels(raw, where, errors),
      }) -%}
      {%- do edge.update(dbt_bigquery_semantic_graph._normalize_property_selection(raw, false, where, errors)) -%}
    {%- endif -%}
  {%- else -%}
    {%- do errors.append(where ~ ": an edge needs `from`, `to` and `on`.") -%}
  {%- endif -%}
  {{ return(edge) }}
{% endmacro %}


{% macro normalize_property_graph(definition) %}
  {%- set errors = [] -%}
  {%- set nodes = [] -%}
  {%- set edges = [] -%}
  {%- set nodes_by_alias = {} -%}
  {%- set ns = namespace(expand_checks=none, has_measures=false) -%}

  {%- if definition is not mapping -%}
    {%- do errors.append("the model body must be a YAML mapping with a `nodes` key. If the body uses `ref`, keep the quotes: `table: \"{{ ref('my_model') }}\"`.") -%}
  {%- else -%}
    {%- do dbt_bigquery_semantic_graph._check_keys(definition, ['nodes', 'edges', 'graph_expand_checks'], 'graph', errors) -%}
    {%- set raw_nodes = definition.get('nodes') -%}
    {%- if raw_nodes is none or raw_nodes is string or raw_nodes is mapping or raw_nodes | length == 0 -%}
      {%- do errors.append("graph: `nodes` must be a list with at least one node.") -%}
    {%- else -%}
      {%- for raw in raw_nodes -%}
        {%- if raw is not mapping -%}
          {%- do errors.append("node " ~ loop.index0 ~ ": must be a mapping with `table`, `alias` and `key`.") -%}
        {%- else -%}
          {%- set node = dbt_bigquery_semantic_graph._normalize_node(raw, loop.index0, errors) -%}
          {%- do nodes.append(node) -%}
          {%- if raw.get('alias') is not none and node['alias'] not in nodes_by_alias -%}
            {%- do nodes_by_alias.update({node['alias']: node}) -%}
          {%- endif -%}
          {%- if node['measures'] | length > 0 -%}
            {%- set ns.has_measures = true -%}
          {%- endif -%}
        {%- endif -%}
      {%- endfor -%}
    {%- endif -%}

    {%- set raw_edges = definition.get('edges') -%}
    {%- if raw_edges is not none -%}
      {%- if raw_edges is string or raw_edges is mapping -%}
        {%- do errors.append("graph: `edges` must be a list.") -%}
      {%- else -%}
        {%- for raw in raw_edges -%}
          {%- if raw is not mapping -%}
            {%- do errors.append("edge " ~ loop.index0 ~ ": must be a mapping.") -%}
          {%- else -%}
            {%- do edges.append(dbt_bigquery_semantic_graph._normalize_edge(raw, loop.index0, nodes_by_alias, errors)) -%}
          {%- endif -%}
        {%- endfor -%}
      {%- endif -%}
    {%- endif -%}

    {%- set raw_checks = definition.get('graph_expand_checks') -%}
    {%- if raw_checks is not none and raw_checks is not boolean -%}
      {%- do errors.append("graph: `graph_expand_checks` must be true or false.") -%}
    {%- else -%}
      {%- set ns.expand_checks = raw_checks -%}
    {%- endif -%}
  {%- endif -%}

  {{ return({
    'graph': {
      'nodes': nodes,
      'edges': edges,
      'has_measures': ns.has_measures,
      'graph_expand_checks': ns.expand_checks if ns.expand_checks is not none else ns.has_measures,
    },
    'errors': errors,
  }) }}
{% endmacro %}
