import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_edit_validation.dart';
import 'json_node.dart';
import 'json_number.dart';
import 'json_replaced_part.dart';
import 'json_search_options.dart';
import 'search_pattern.dart';

/// Which parts of the JSON a find-and-replace operation edits.
enum JsonTreeReplaceScope {
  /// Both object keys and primitive values.
  all,

  /// Object keys only.
  keys,

  /// Primitive values only.
  ///
  /// Named `valuesOnly` because Dart reserves `values` for the enum's
  /// constant list.
  valuesOnly,
}

/// Outcome of a find-and-replace operation.
///
/// Counts describe what a single call did: [replacedCount] is the number of
/// matched text occurrences substituted, [affectedNodeCount] the number of
/// nodes changed (a node whose key and value both matched counts once), and
/// [skippedCount] the number of candidate nodes left untouched because of a
/// duplicate key, an invalid primitive coercion, a permission callback, or a
/// validator rejection.
@immutable
final class JsonTreeReplaceResult {
  /// Creates a replace result.
  const JsonTreeReplaceResult({
    this.replacedCount = 0,
    this.affectedNodeCount = 0,
    this.skippedCount = 0,
    this.deniedCount = 0,
    this.editResult,
  }) : assert(replacedCount >= 0, 'replacedCount must not be negative'),
       assert(affectedNodeCount >= 0, 'affectedNodeCount must not be negative'),
       assert(skippedCount >= 0, 'skippedCount must not be negative'),
       assert(deniedCount >= 0, 'deniedCount must not be negative');

  /// Number of matched text occurrences replaced.
  final int replacedCount;

  /// Number of nodes modified.
  final int affectedNodeCount;

  /// Number of candidate replacements skipped for non-permission reasons
  /// (duplicate keys, invalid primitive coercion).
  final int skippedCount;

  /// Number of candidate replacements vetoed by a permission callback.
  final int deniedCount;

  /// The applied or rejected edit result, or `null` when nothing was
  /// replaceable.
  final JsonEditResult? editResult;

  /// Whether at least one occurrence was replaced.
  bool get hasReplacements => replacedCount > 0;

  /// Whether this result carries no replacements and no skips.
  bool get isEmpty =>
      replacedCount == 0 && skippedCount == 0 && deniedCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeReplaceResult &&
          replacedCount == other.replacedCount &&
          affectedNodeCount == other.affectedNodeCount &&
          skippedCount == other.skippedCount &&
          editResult == other.editResult;

  @override
  int get hashCode =>
      Object.hash(replacedCount, affectedNodeCount, skippedCount, editResult);

  @override
  String toString() =>
      'JsonTreeReplaceResult(replacedCount: $replacedCount, '
      'affectedNodeCount: $affectedNodeCount, skippedCount: $skippedCount, '
      'deniedCount: $deniedCount, editResult: $editResult)';
}

/// Edits collected by [buildReplacementEdits] together with their counts.
@immutable
@internal
class JsonTreeReplacementPlan {
  /// Creates a replacement plan.
  const JsonTreeReplacementPlan({
    this.edits = const [],
    this.replacedCount = 0,
    this.affectedNodeCount = 0,
    this.skippedCount = 0,
    this.deniedCount = 0,
  });

  /// Ordered edits to apply as one batch.
  final List<JsonEdit> edits;

  /// Number of matched text occurrences replaced.
  final int replacedCount;

  /// Number of nodes modified.
  final int affectedNodeCount;

  /// Number of candidate replacements skipped for non-permission reasons.
  final int skippedCount;

  /// Number of candidate replacements vetoed by the `canReplace` callback.
  final int deniedCount;

  /// Whether no edit was collected.
  bool get isEmpty => edits.isEmpty;
}

/// What happens to one key or value that a replacement would change.
@internal
enum JsonReplacementOutcome {
  /// An edit was collected for it.
  replaced,

  /// The object already has the new key.
  duplicateKey,

  /// The new key is empty.
  emptyKey,

  /// The new text is not a value of the same kind.
  invalidValue,

  /// `canReplace` refused it.
  denied,
}

/// One key or value that a replacement would change.
@internal
typedef JsonReplacementCandidate = ({
  JsonNode node,
  bool isKey,
  String text,
  List<JsonReplacedPart> parts,
  JsonReplacementOutcome outcome,
  JsonEdit? edit,
});

/// Builds the key renames and value updates for a find-and-replace operation.
///
/// This is the pure, iterative core behind `JsonTreeEngine.replaceCurrent`
/// and `JsonTreeEngine.replaceAll`. It matches [query] against raw object
/// keys and primitive values (never collection summaries, brackets, array
/// indices, circular references, or closing rows) using the same rules as
/// search ([options]); when [options] has `regex: true`, capture references
/// (`$&`, `$0`, `$1`-`$9`, `$$`) are expanded in [replacement], otherwise the
/// replacement is literal.
///
/// [scope] limits the work to keys, values, or both. [nodes] limits it to the
/// given nodes (defaulting to the whole document), and [canReplace] can veto a
/// specific node/key pair. Keys that would become empty, duplicate an existing
/// sibling, or duplicate another rename in the same batch are skipped, as are
/// non-string primitives whose replacement text no longer parses as the same
/// JSON kind.
///
/// Set [firstOnly] to stop after the first collected edit when only
/// replaceability matters. [onCandidate] hears about every key and value the
/// replacement would change, also the ones it cannot change.
@internal
JsonTreeReplacementPlan buildReplacementEdits({
  required JsonDocument document,
  required String query,
  required String replacement,
  required JsonSearchOptions options,
  JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
  Iterable<JsonNode>? nodes,
  bool Function(JsonNode node, bool isKey)? canReplace,
  bool firstOnly = false,
  void Function(JsonReplacementCandidate candidate)? onCandidate,
}) {
  if (query.isEmpty) return const JsonTreeReplacementPlan();
  final pattern = compileSearchPattern(query, options).regExp;
  if (pattern == null) return const JsonTreeReplacementPlan();

  final edits = <JsonEdit>[];
  final affected = <JsonNodeId>{};
  final siblingKeys = <JsonNodeId, Set<String>>{};
  var replacedCount = 0;
  var skippedCount = 0;
  var deniedCount = 0;

  for (final node in nodes ?? document.nodes) {
    if (node.isClosingBracket || node.isCircularReference) continue;

    if (scope != JsonTreeReplaceScope.valuesOnly && node.key != null) {
      final parent = document.parentOf(node);
      if (parent != null && parent.isObject) {
        final substituted = _substitute(
          node.key!,
          pattern,
          replacement,
          regex: options.regex,
        );
        if (substituted.count > 0 && substituted.text != node.key) {
          void report(JsonReplacementOutcome outcome, [JsonEdit? edit]) =>
              onCandidate?.call((
                node: node,
                isKey: true,
                text: node.key!,
                parts: substituted.parts,
                outcome: outcome,
                edit: edit,
              ));
          if (substituted.text.isEmpty) {
            skippedCount++;
            report(JsonReplacementOutcome.emptyKey);
          } else if (canReplace != null && !canReplace(node, true)) {
            deniedCount++;
            report(JsonReplacementOutcome.denied);
          } else {
            final used = siblingKeys[parent.id] ??= <String>{
              for (final child in document.childrenOf(parent))
                if (child.key != null) child.key!,
            };
            final previousKey = node.key!;
            used.remove(previousKey);
            if (used.contains(substituted.text)) {
              // Keep the old key reserved: this rename was rejected.
              used.add(previousKey);
              skippedCount++;
              report(JsonReplacementOutcome.duplicateKey);
            } else {
              used.add(substituted.text);
              final edit = JsonRenameKeyEdit(
                targetId: node.id,
                newKey: substituted.text,
              );
              edits.add(edit);
              report(JsonReplacementOutcome.replaced, edit);
              replacedCount += substituted.count;
              affected.add(node.id);
            }
          }
        }
      }
    }

    if (scope != JsonTreeReplaceScope.keys && !node.isCollection) {
      final Object? newValue;
      final String text;
      switch (node.kind) {
        case JsonNodeKind.string:
          text = node.value as String;
        case JsonNodeKind.number:
        case JsonNodeKind.boolean:
          text = '${node.exactValue}';
        case JsonNodeKind.nullValue:
          text = 'null';
        default:
          text = '';
      }
      if (text.isNotEmpty || node.kind == JsonNodeKind.string) {
        final substituted = _substitute(
          text,
          pattern,
          replacement,
          regex: options.regex,
        );
        if (substituted.count > 0 && substituted.text != text) {
          newValue = switch (node.kind) {
            JsonNodeKind.string => substituted.text,
            JsonNodeKind.number ||
            JsonNodeKind.boolean ||
            JsonNodeKind.nullValue => _coercePrimitive(
              node.kind,
              substituted.text,
            ),
            _ => _invalidPrimitive,
          };
          void report(JsonReplacementOutcome outcome, [JsonEdit? edit]) =>
              onCandidate?.call((
                node: node,
                isKey: false,
                text: text,
                parts: substituted.parts,
                outcome: outcome,
                edit: edit,
              ));
          if (identical(newValue, _invalidPrimitive)) {
            skippedCount++;
            report(JsonReplacementOutcome.invalidValue);
          } else if (canReplace != null && !canReplace(node, false)) {
            deniedCount++;
            report(JsonReplacementOutcome.denied);
          } else {
            final edit = JsonSetValueEdit(targetId: node.id, value: newValue);
            edits.add(edit);
            report(JsonReplacementOutcome.replaced, edit);
            replacedCount += substituted.count;
            affected.add(node.id);
          }
        }
      }
    }

    if (firstOnly && edits.isNotEmpty) break;
  }

  return JsonTreeReplacementPlan(
    edits: edits,
    replacedCount: replacedCount,
    affectedNodeCount: affected.length,
    skippedCount: skippedCount,
    deniedCount: deniedCount,
  );
}

/// Sentinel for a replacement text that cannot represent the node's kind.
const Object _invalidPrimitive = Object();

/// Parses [text] as a primitive of [kind], or returns [_invalidPrimitive].
Object? _coercePrimitive(JsonNodeKind kind, String text) {
  switch (kind) {
    case JsonNodeKind.number:
      final value = tryParseExactJsonNumber(text);
      if (value == null || !(plainScalar(value)! as num).isFinite) {
        return _invalidPrimitive;
      }
      return value;
    case JsonNodeKind.boolean:
      if (text == 'true') return true;
      if (text == 'false') return false;
      return _invalidPrimitive;
    case JsonNodeKind.nullValue:
      return text == 'null' ? null : _invalidPrimitive;
    default:
      return _invalidPrimitive;
  }
}

/// Substitutes every match of [pattern] in [source].
///
/// In regex mode the replacement expands capture references; otherwise it is
/// inserted literally. Returns the original text and a zero count when nothing
/// matched.
({String text, int count, List<JsonReplacedPart> parts}) _substitute(
  String source,
  RegExp pattern,
  String replacement, {
  required bool regex,
}) {
  final iterator = pattern.allMatches(source).iterator;
  if (!iterator.moveNext()) return (text: source, count: 0, parts: const []);
  final parts = <JsonReplacedPart>[];
  var last = 0;
  final buffer = StringBuffer();
  do {
    final match = iterator.current;
    buffer.write(source.substring(last, match.start));
    final text = regex
        ? expandRegexReplacement(match, replacement)
        : replacement;
    buffer.write(text);
    parts.add(JsonReplacedPart(match.start, match.end, text));
    last = match.end;
  } while (iterator.moveNext());
  buffer.write(source.substring(last));
  return (text: buffer.toString(), count: parts.length, parts: parts);
}
