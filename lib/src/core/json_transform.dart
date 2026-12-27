import 'dart:convert';

import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';
import 'json_order.dart';
import 'json_path.dart';

/// Filters, sorts, and reshapes the items of an array, or the values of an
/// object.
///
/// ```dart
/// const transform = JsonTransform(
///   filter: '@.age >= 18',
///   sortBy: ['address', 'city'],
///   fields: [['name'], ['address', 'city']],
/// );
/// controller.transform(users.id, transform); // one step to undo
/// ```
///
/// The parts apply in this order, and each is optional.
@immutable
final class JsonTransform {
  /// Creates a transform. Without any part it changes nothing.
  const JsonTransform({
    this.filter,
    this.sortBy,
    this.descending = false,
    this.fields,
    this.valuesOnly = false,
  });

  /// Keeps the items for which this is true: a JSONPath filter as in
  /// `$[?...]`, for example `@.price < 10 && @.stock`.
  final String? filter;

  /// Sorts the items by the value at this path inside them; an empty path
  /// sorts by the item itself.
  ///
  /// Uses the order of `JsonSortMode.byValues`. Items without the value come
  /// last, and equal items keep their order.
  final List<Object>? sortBy;

  /// Whether [sortBy] starts with the largest value.
  final bool descending;

  /// Keeps only these fields of each item, given by their path inside it.
  ///
  /// A nested field moves up and gets the last part of its path as its name,
  /// or the whole path with dots when two fields would share a name. Fields
  /// an item does not have are left out. Items that are not objects stay as
  /// they are.
  final List<List<Object>>? fields;

  /// Whether to replace each item by the value of the only one of [fields],
  /// dropping items that do not have it.
  ///
  /// Has no effect with several fields.
  final bool valuesOnly;

  /// Whether this changes nothing.
  bool get isEmpty =>
      (filter == null || filter!.trim().isEmpty) &&
      sortBy == null &&
      fields == null;

  /// The transformed value of the array or object [node] in [document].
  ///
  /// A node of another kind stays as it is. Numbers that a [num] cannot hold
  /// are `JsonNumber`s, so nothing is rounded. With [maxItems] the value
  /// stops there, for a preview.
  ///
  /// Throws a [FormatException] when [filter] is malformed.
  JsonTransformResult applyTo(
    JsonDocument document,
    JsonNode node, {
    int? maxItems,
  }) {
    Object? valueOf(JsonNode node) =>
        document.subtreeJsonValue(node, exactNumbers: true);
    final filter = this.filter;
    var items = filter == null || filter.trim().isEmpty
        ? document.childrenOf(node).toList()
        : filterJsonChildren(document.nodes, node, filter);
    if (!node.isObject && !node.isArray) {
      return JsonTransformResult._(valueOf(node), 1, 1);
    }

    if (sortBy case final path?) {
      final keys = [
        for (final item in items)
          switch (jsonNodeInside(document, item, path)) {
            final found? => (value: valueOf(found)),
            null => null,
          },
      ];
      final order = List.generate(items.length, (i) => i)
        ..sort((a, b) {
          final x = keys[a];
          final y = keys[b];
          var result = 0;
          if (x == null || y == null) {
            result = (x == null ? 1 : 0) - (y == null ? 1 : 0);
          } else {
            result = compareJsonValues(x.value, y.value);
            if (descending) result = -result;
          }
          return result != 0 ? result : a - b;
        });
      items = [for (final i in order) items[i]];
    }

    final fields = this.fields;
    final single = valuesOnly && fields?.length == 1 ? fields!.single : null;
    if (single != null) {
      items = [
        for (final item in items) ?jsonNodeInside(document, item, single),
      ];
    }
    final names = fields == null ? const <String>[] : _fieldNames(fields);
    Object? shape(JsonNode item) {
      if (fields == null || single != null || !item.isObject) {
        return valueOf(item);
      }
      return <String, Object?>{
        for (final (i, field) in fields.indexed)
          if (jsonNodeInside(document, item, field) case final found?)
            names[i]: valueOf(found),
      };
    }

    final shown = maxItems == null ? items : items.take(maxItems);
    return JsonTransformResult._(
      node.isArray || single != null
          ? [for (final item in shown) shape(item)]
          : <String, Object?>{
              for (final item in shown) item.key ?? '': shape(item),
            },
      items.length,
      node.childCount,
    );
  }

  static List<String> _fieldNames(List<List<Object>> fields) {
    final short = [
      for (final field in fields) field.isEmpty ? 'value' : '${field.last}',
    ];
    return [
      for (final (i, name) in short.indexed)
        short.where((other) => other == name).length > 1 && fields[i].isNotEmpty
            ? fields[i].join('.')
            : name,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is JsonTransform &&
      other.filter == filter &&
      other.descending == descending &&
      other.valuesOnly == valuesOnly &&
      jsonEncode([other.sortBy, other.fields]) == jsonEncode([sortBy, fields]);

  @override
  int get hashCode =>
      Object.hash(filter, descending, valuesOnly, jsonEncode([sortBy, fields]));

  @override
  String toString() =>
      'JsonTransform(filter: $filter, sortBy: $sortBy, '
      'descending: $descending, fields: $fields, valuesOnly: $valuesOnly)';
}

/// The outcome of [JsonTransform.applyTo].
@immutable
final class JsonTransformResult {
  const JsonTransformResult._(this.value, this.count, this.total);

  /// The new array or object.
  final Object? value;

  /// Number of items the full result has.
  final int count;

  /// Number of items before.
  final int total;
}

/// The node at [path] inside [node], or `null`.
@internal
JsonNode? jsonNodeInside(
  JsonDocument document,
  JsonNode node,
  List<Object> path,
) {
  JsonNode? current = node;
  for (final segment in path) {
    JsonNode? next;
    for (final child in document.childrenOf(current!)) {
      if ((child.key ?? child.arrayIndex) == segment) {
        next = child;
        break;
      }
    }
    if (next == null) return null;
    current = next;
  }
  return current;
}

/// A field that items of a collection have.
@internal
final class JsonItemField {
  JsonItemField._(this.path);

  /// Where it is inside an item; empty for the item itself.
  final List<Object> path;

  /// The kinds of values it has.
  final Set<JsonNodeKind> kinds = {};

  /// The path with dots.
  String get label => path.join('.');

  /// Whether every value seen is an object or array.
  bool get isCollection => kinds.every(
    (kind) => kind == JsonNodeKind.object || kind == JsonNodeKind.array,
  );
}

/// The fields of the items in [node], looking at the first [maxItems] items
/// and into objects up to [maxDepth] levels.
///
/// An entry with an empty path stands for items that are not objects.
@internal
List<JsonItemField> jsonItemFields(
  JsonDocument document,
  JsonNode node, {
  int maxItems = 300,
  int maxFields = 200,
  int maxDepth = 4,
}) {
  final fields = <String, JsonItemField>{};
  void add(List<Object> path, JsonNode value) {
    final id = jsonEncode(path);
    if (fields.length >= maxFields && !fields.containsKey(id)) return;
    (fields[id] ??= JsonItemField._(path)).kinds.add(value.kind);
  }

  void visit(List<Object> path, JsonNode item) {
    if (path.isNotEmpty || !item.isObject) add(path, item);
    if (!item.isObject || path.length >= maxDepth) return;
    for (final child in document.childrenOf(item)) {
      visit([...path, child.key ?? ''], child);
    }
  }

  for (final item in document.childrenOf(node).take(maxItems)) {
    visit(const [], item);
  }
  // Nested fields right after the object that holds them, also when only a
  // later item has them.
  final result = <JsonItemField>[];
  void collect(List<Object> parent) {
    for (final field in fields.values) {
      if (field.path.length == parent.length + 1 &&
          _startsWith(field.path, parent)) {
        result.add(field);
        collect(field.path);
      }
    }
  }

  if (fields['[]'] case final self?) result.add(self);
  collect(const []);
  return result;
}

bool _startsWith(List<Object> path, List<Object> start) {
  for (var i = 0; i < start.length; i++) {
    if (path[i] != start[i]) return false;
  }
  return true;
}

/// The JSONPath of [path] inside an item, for example `@.address.city`.
@internal
String jsonItemPath(List<Object> path) {
  final name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  return [
    '@',
    for (final segment in path)
      if (segment is int)
        '[$segment]'
      else if (name.hasMatch('$segment'))
        '.$segment'
      else
        '[${jsonEncode('$segment')}]',
  ].join();
}
