# Changelog

## Unreleased

- Docs: filter periods on the partition column, and say so in the descriptions.

## 0.2.3

- Docs: declare primary keys on node tables so that `GRAPH_EXPAND` skips unused joins.
- A backtick in a node key is reported once, not again for each edge that starts at the node.
- The warning for an unusual name also covers names that start with a digit.

## 0.2.2

- Check the properties of edges on their own table: duplicate names, and a measure named like an edge property.
- A key column listed as a property with backticks around its expression is no longer rejected.
- `--empty` builds the graph on the tables themselves instead of failing on a zero-row subquery.
- An edge can reference a node whose alias YAML reads as a number.
- Reject a backtick in key, `on` and `properties_except` column names and in `drop_property_graph` arguments, and a mapping given as `properties_except`.

## 0.2.1

- Quote every name in the generated statement. A reserved word such as `Order` or `group` used as a node, edge, property, measure, label or key column name no longer causes a syntax error in BigQuery.
- `validated()` fails when the model is not materialized as `property_graph`, instead of letting the YAML reach BigQuery as a view.
- An expression that ends with a line comment no longer breaks the statement. Comments are ignored when measure expressions are checked.
- `drop_property_graph` operation, and a note that deleted or renamed models leave their graph behind.

## 0.2.0

- `measures_match` generic test: compares measures read through `GRAPH_EXPAND` with expressions aggregated over another table.
- The duplicate synonym warning names the item written later in the definition.
- CI runs the checks that need no warehouse on dbt 2.0.20 and 2.0.21.

## 0.1.1

- Report structural problems and measure problems in one pass. Previously a structural problem hid the measure problems until the next run.
- Warn when a measure uses a name that is not a property of its node.
- `validated()` shows warnings and notes at compile time, not only errors.
- The integration test script accepts any dbt version in `>=2.0.20,<3.0.0`.
- Docs: where the executed statement is written, a star schema example, and that readers of a graph need no `static_analysis` setting.

## 0.1.0

- First release: `property_graph` materialization, definition checks, `validated()`, `graph_expand()`, `show_graph_expand_schema`.
