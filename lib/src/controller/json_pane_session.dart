import 'package:flutter/foundation.dart';

import '../core/json_edit_validation.dart';
import '../core/json_search_options.dart';
import 'json_document_controller.dart';
import 'json_replace_preview.dart';

/// Outcome of a command every pane session has, such as
/// [JsonPaneSession.undo].
///
/// The sessions return their own type (`JsonTreeEditResult`,
/// `JsonCodeDraftResult`, `JsonTableEditResult`), which adds why the command
/// failed. New members can appear in any minor release, so read this type and
/// do not implement it.
abstract interface class JsonPaneResult {
  /// Whether the command succeeded.
  bool get succeeded;

  /// Number of affected rows or replaced occurrences (`0` on failure).
  int get count;

  /// The document edit result, applied or rejected, or `null`.
  JsonEditResult? get editResult;
}

/// What an app can do with a pane without knowing whether it shows a tree,
/// code, or a table.
///
/// `JsonTreeSession`, `JsonCodeSession`, and `JsonTableSession` implement it,
/// and `JsonEditorController.activeSession` returns the one on screen, so one
/// toolbar can drive every mode:
///
/// ```dart
/// ListenableBuilder(
///   listenable: editor,
///   builder: (context, _) => ListenableBuilder(
///     listenable: editor.activeSession,
///     builder: (context, _) => IconButton(
///       icon: const Icon(Icons.undo),
///       onPressed: editor.activeSession.canUndo
///           ? editor.activeSession.undo
///           : null,
///     ),
///   ),
/// );
/// ```
///
/// New members can appear in any minor release, so use this type and do not
/// implement it.
abstract interface class JsonPaneSession implements Listenable {
  /// The document this session belongs to.
  JsonDocumentController get documentController;

  /// Whether a pane currently shows this session.
  bool get isMounted;

  /// Whether [undo] has something to undo and the pane allows it.
  bool get canUndo;

  /// Whether [redo] has something to redo and the pane allows it.
  bool get canRedo;

  /// Undoes the last edit through this pane.
  JsonPaneResult undo();

  /// Redoes the last undone edit through this pane.
  JsonPaneResult redo();

  /// Finishes what the user is still typing, so the document holds it.
  ///
  /// Commits an open inline edit or table cell, and applies the draft of
  /// Code. Returns `false` when that is not possible, for example because
  /// the text is not valid; the pane then shows why. Returns `true` when
  /// nothing was open.
  ///
  /// Call it before you save, copy, or replace the document from your own
  /// controls.
  bool commitEdits();

  /// The text the built-in Copy action copies, or `null` when there is none.
  String? copyTargetText();

  /// Whether the find bar is open.
  bool get searchVisible;

  /// Opens or closes the find bar.
  void setSearchVisible(bool visible);

  /// The current search text, empty when there is none.
  String get searchQuery;

  /// The options of the current search.
  JsonSearchOptions get searchOptions;

  /// Why the search text is not a valid pattern, or `null`.
  String? get searchError;

  /// Number of matches of the current search.
  int get searchMatchCount;

  /// Index of the current match, or `-1`.
  int get currentSearchMatchIndex;

  /// Searches for [query].
  void search(String query, {JsonSearchOptions? options});

  /// Searches again with [options].
  void setSearchOptions(JsonSearchOptions options);

  /// Clears the search.
  void clearSearch();

  /// Moves to the next match; returns whether there is one.
  bool nextMatch();

  /// Moves to the previous match; returns whether there is one.
  bool previousMatch();

  /// Replaces the current match.
  JsonPaneResult replaceCurrent(String replacement);

  /// Replaces every match.
  JsonPaneResult replaceAll(String replacement);

  /// What [replaceAll] would change, before it happens.
  ///
  /// Apply it as a whole or without the changes the user does not want.
  /// `showJsonReplacePreviewDialog` lets the user choose. It has no changes
  /// while the pane is read-only or not on screen.
  JsonReplacePreview previewReplaceAll(String replacement);
}
