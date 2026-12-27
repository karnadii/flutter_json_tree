import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/json_csv.dart';
import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../core/json_edit_validation.dart';

/// One item on the internal clipboard: an optional object property key and the
/// JSON value copied from a node.
typedef JsonTreeClipboardEntry = ({String? key, Object? value});

/// One memo item before it is decoded: the property key and the node's JSON
/// text.
///
/// Storing JSON text keeps a copy cheap: the text is already encoded for the
/// system clipboard, and only a paste decodes it.
typedef JsonTreeEncodedClipboardEntry = ({String? key, String encodedJson});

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

  /// Key-preserving entries, still JSON-encoded, in insertion order.
  final List<JsonTreeEncodedClipboardEntry> entries;

  /// Decodes the entries, at paste time rather than at copy time.
  List<JsonTreeClipboardEntry> decodeEntries() => [
    for (final entry in entries)
      (key: entry.key, value: decodeJson(entry.encodedJson)),
  ];
}

_ClipboardMemo? _memo;

/// Records [text] and its key-preserving [entries] as the memo used by paste.
///
/// Called whenever the user copies or cuts one or more nodes. The memo is
/// process-wide, so it survives rebuilding or replacing the tree widget.
/// [entries] stay JSON-encoded until [readJsonTreeClipboard] decodes them.
void rememberClipboardPayload(
  String text,
  List<JsonTreeEncodedClipboardEntry> entries,
) {
  _memo = _ClipboardMemo(text: text, entries: List.unmodifiable(entries));
}

/// The text and decoded entries last recorded by [rememberClipboardPayload],
/// or `null`.
({String text, List<JsonTreeClipboardEntry> entries})? get clipboardMemo {
  final memo = _memo;
  if (memo == null) return null;
  return (text: memo.text, entries: memo.decodeEntries());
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
    this.errorCode,
  });

  /// The system clipboard text the payload was resolved from.
  final String text;

  /// Key-preserving entries to insert, in order.
  final List<JsonTreeClipboardEntry> entries;

  /// Whether [entries] came from the process-wide memo rather than parsing
  /// [text] as external JSON.
  final bool fromMemo;

  /// Why the clipboard text was rejected, or `null` when it is pasteable.
  ///
  /// Set when the text is valid JSON but exceeds the document limits. In that
  /// case [entries] is empty and nothing must be pasted.
  final JsonEditErrorCode? errorCode;

  /// Whether [text] holds cells copied from a spreadsheet, which come as
  /// lines with tabs.
  bool get isSpreadsheet =>
      !fromMemo &&
      errorCode == null &&
      entries.length == 1 &&
      identical(entries.single.value, text) &&
      text.contains('\t') &&
      JsonCsv.detectDelimiter(text) == '\t' &&
      JsonCsv.looksLikeTable(text);

  /// The payload for the [rows] read from [text], as one array or
  /// [asItems] of the array they go into.
  JsonTreeClipboardPayload withRows(
    List<Object?> rows, {
    required bool asItems,
  }) => JsonTreeClipboardPayload(
    text: text,
    entries: asItems
        ? [for (final row in rows) (key: null, value: row)]
        : [(key: null, value: rows)],
    fromMemo: false,
  );
}

/// Reads the system clipboard and resolves it into pasteable entries.
///
/// Returns `null` when the clipboard is empty and no memo is available. When
/// the clipboard text equals the memo's text the memo entries are used, which
/// preserves original property names and multi-node selections. Otherwise the
/// text is parsed as JSON with [maxDepth] / [maxNodes] limits and returned as a
/// single keyless entry; text that is not valid JSON is pasted as a plain
/// string. Valid JSON that exceeds a limit instead returns a payload whose
/// [JsonTreeClipboardPayload.errorCode] is set, so callers can report the
/// rejection rather than pasting the whole blob as one string. Clipboard read
/// errors fall back to the memo when one exists, and whitespace-only clipboard
/// text only uses the memo when it is exactly the memo's text.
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
  if (text == null) {
    if (memo == null) return null;
    return JsonTreeClipboardPayload(
      text: memo.text,
      entries: memo.decodeEntries(),
      fromMemo: true,
    );
  }
  if (text.trim().isEmpty) {
    // A whitespace-only clipboard is either a stale copy of the memo itself or
    // nothing pasteable; never resurrect an unrelated older payload.
    if (memo == null || memo.text != text) return null;
    return JsonTreeClipboardPayload(
      text: text,
      entries: memo.decodeEntries(),
      fromMemo: true,
    );
  }
  if (memo != null && memo.text == text) {
    return JsonTreeClipboardPayload(
      text: text,
      entries: memo.decodeEntries(),
      fromMemo: true,
    );
  }
  final trimmed = text.trim();
  final request = (text: trimmed, maxDepth: maxDepth, maxNodes: maxNodes);
  ({Object? value, JsonEditErrorCode? limitError}) parsed;
  try {
    if (trimmed.length > _isolateParseThreshold && !kIsWeb) {
      try {
        parsed = await compute(_parseClipboardJson, request);
      } catch (_) {
        // The isolate may be unavailable in some embeddings; parse locally
        // before giving up on the payload.
        parsed = _parseClipboardJson(request);
      }
    } else {
      parsed = _parseClipboardJson(request);
    }
  } catch (_) {
    // Not valid JSON: paste the raw text.
    return JsonTreeClipboardPayload(
      text: text,
      entries: [(key: null, value: text)],
      fromMemo: false,
    );
  }
  final limitError = parsed.limitError;
  if (limitError != null) {
    return JsonTreeClipboardPayload(
      text: text,
      entries: const [],
      fromMemo: false,
      errorCode: limitError,
    );
  }
  return JsonTreeClipboardPayload(
    text: text,
    entries: [(key: null, value: parsed.value)],
    fromMemo: false,
  );
}

/// Parses clipboard JSON text with the document limits.
///
/// A syntax error throws (the caller then pastes the raw text); exceeding the
/// requested depth or node limits is reported in the result instead, because
/// that text is valid JSON and must not be pasted as one opaque string.
({Object? value, JsonEditErrorCode? limitError}) _parseClipboardJson(
  ({String text, int maxDepth, int maxNodes}) request,
) {
  final decoded = decodeJson(request.text);
  try {
    return (
      value: JsonDocument.fromValue(
        decoded,
        maxDepth: request.maxDepth,
        maxNodes: request.maxNodes,
      ).toJson(exactNumbers: true),
      limitError: null,
    );
  } on FormatException catch (error) {
    final message = error.message;
    return (
      value: null,
      limitError: message.contains('depth')
          ? JsonEditErrorCode.maxDepthExceeded
          : JsonEditErrorCode.maxNodesExceeded,
    );
  }
}
