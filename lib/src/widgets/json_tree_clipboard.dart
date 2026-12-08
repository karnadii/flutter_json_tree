import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/json_document.dart';
import '../core/json_node.dart';

/// One item on the internal clipboard: an optional object property key and the
/// JSON value copied from a node.
typedef JsonTreeClipboardEntry = ({String? key, Object? value});

/// Clipboard text longer than this many code units is parsed in a background
/// isolate on non-web platforms so a huge paste never janks the UI.
const int _isolateParseThreshold = 1024 * 1024;

/// The process-wide memo of the last copied or cut payload.
///
/// The system clipboard stays the source of truth for the text; the memo only
/// restores the information JSON text cannot carry: original object property
/// names and the individual items of a multi-node selection.
@immutable
class _ClipboardMemo {
  const _ClipboardMemo({required this.text, required this.entries});

  /// The exact text written to the system clipboard alongside [entries].
  final String text;

  /// Key-preserving entries, in insertion order.
  final List<JsonTreeClipboardEntry> entries;
}

_ClipboardMemo? _memo;

/// Records [text] and its key-preserving [entries] as the memo used by paste.
///
/// Called whenever the user copies or cuts one or more nodes. The memo is
/// process-wide, so it survives rebuilding or replacing the tree widget.
void rememberClipboardPayload(
  String text,
  List<JsonTreeClipboardEntry> entries,
) {
  _memo = _ClipboardMemo(text: text, entries: List.unmodifiable(entries));
}

/// The text and entries last recorded by [rememberClipboardPayload], or `null`.
({String text, List<JsonTreeClipboardEntry> entries})? get clipboardMemo {
  final memo = _memo;
  if (memo == null) return null;
  return (text: memo.text, entries: memo.entries);
}

/// Clears the process-wide clipboard memo.
///
/// Tests use this to keep paste behavior deterministic between cases.
@visibleForTesting
void resetClipboardMemo() {
  _memo = null;
}

/// Resolved clipboard content for one paste.
@immutable
class JsonTreeClipboardPayload {
  /// Creates a payload from system [text] and resolved [entries].
  const JsonTreeClipboardPayload({
    required this.text,
    required this.entries,
    required this.fromMemo,
  });

  /// The system clipboard text the payload was resolved from.
  final String text;

  /// Key-preserving entries to insert, in order.
  final List<JsonTreeClipboardEntry> entries;

  /// Whether [entries] came from the process-wide memo rather than parsing
  /// [text] as external JSON.
  final bool fromMemo;
}

/// Reads the system clipboard and resolves it into pasteable entries.
///
/// Returns `null` when the clipboard is empty and no memo is available. When
/// the clipboard text equals the memo's text the memo entries are used, which
/// preserves original property names and multi-node selections. Otherwise the
/// text is parsed as JSON with [maxDepth] / [maxNodes] limits and returned as a
/// single keyless entry; text that is not valid JSON is pasted as a plain
/// string. Clipboard read errors fall back to the memo when one exists.
Future<JsonTreeClipboardPayload?> readJsonTreeClipboard({
  required int maxDepth,
  required int maxNodes,
}) async {
  String? text;
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    text = data?.text;
  } catch (_) {
    // Platform or web clipboard access can be denied; fall back to the memo.
    text = null;
  }
  final memo = _memo;
  if (text == null || text.trim().isEmpty) {
    if (memo == null) return null;
    return JsonTreeClipboardPayload(
      text: memo.text,
      entries: memo.entries,
      fromMemo: true,
    );
  }
  if (memo != null && memo.text == text) {
    return JsonTreeClipboardPayload(
      text: text,
      entries: memo.entries,
      fromMemo: true,
    );
  }
  final trimmed = text.trim();
  final request = (text: trimmed, maxDepth: maxDepth, maxNodes: maxNodes);
  Object? value;
  try {
    if (trimmed.length > _isolateParseThreshold && !kIsWeb) {
      try {
        value = await compute(_parseClipboardJson, request);
      } catch (_) {
        // The isolate may be unavailable in some embeddings; parse locally
        // before giving up on the payload.
        value = _parseClipboardJson(request);
      }
    } else {
      value = _parseClipboardJson(request);
    }
  } catch (_) {
    // Not valid JSON (or beyond the configured limits): paste the raw text.
    value = text;
  }
  return JsonTreeClipboardPayload(
    text: text,
    entries: [(key: null, value: value)],
    fromMemo: false,
  );
}

/// Parses clipboard JSON text with the document limits.
Object? _parseClipboardJson(
  ({String text, int maxDepth, int maxNodes}) request,
) {
  return JsonDocument.parse(
    request.text,
    maxDepth: request.maxDepth,
    maxNodes: request.maxNodes,
  ).toJson();
}

/// Converts [node]'s subtree in [document] to a JSON-compatible value.
///
/// Closing-bracket rows convert to `null`. Circular references become the
/// `"[Circular Reference]"` sentinel and non-finite numbers become `null`,
/// matching JSON encoding.
Object? jsonValueOfNode(JsonDocument document, JsonNode node) {
  if (node.isClosingBracket) return null;
  return jsonDecode(document.encodeNode(node));
}
