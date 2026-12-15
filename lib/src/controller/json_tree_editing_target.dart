import 'package:meta/meta.dart';

import '../core/json_node.dart';

/// The editable field of a [JsonTreeEditingTarget].
enum JsonTreeEditField {
  /// The object property key.
  key,

  /// The node value.
  value,
}

/// The node and field an inline or modal editor is editing.
///
/// Part of the Flutter-facing API only: the Flutter-free core barrel does not
/// expose editing-target UI types.
@immutable
final class JsonTreeEditingTarget {
  /// Creates an editing target for [nodeId] and [field].
  const JsonTreeEditingTarget({required this.nodeId, required this.field});

  /// The node being edited.
  final JsonNodeId nodeId;

  /// The field being edited.
  final JsonTreeEditField field;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeEditingTarget &&
          other.nodeId == nodeId &&
          other.field == field;

  @override
  int get hashCode => Object.hash(nodeId, field);

  @override
  String toString() => 'JsonTreeEditingTarget(nodeId: $nodeId, field: $field)';
}
