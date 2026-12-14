import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/json_search_options.dart';
import '../core/search_matcher.dart';
import '../core/search_pattern.dart';

/// Owns query, options, caching, and match tracking.
///
/// Presentation-only concerns live in [SearchMatcher]; debouncing is owned by
/// `JsonTreeEngine`. This class focuses on the stateful parts of matching.
class SearchState {
  /// Creates search state using [matcher] for searchable text.
  SearchState(SearchMatcher matcher) : _matcher = matcher;

  JsonDocument _document = JsonDocument(const []);
  SearchMatcher _matcher;

  String _query = '';
  String? _lowerQuery;
  RegExp? _regExp;
  String? _error;
  JsonSearchOptions _options = JsonSearchOptions.defaults;

  /// Whether filter-to-matches mode is active.
  bool filterToMatches = false;
  List<String?> _textCache = const [];

  final List<int> _visibleMatchIndices = <int>[];
  int _visibleMatchCount = 0;
  int _currentMatchIndex = -1;
  final Set<JsonNodeId> _matchPathIds = <JsonNodeId>{};
  Map<JsonNodeId, bool>? _savedExpandStates;

  /// Current query string.
  String get query => _query;

  /// Compiled regular expression, or `null` for literal search.
  RegExp? get regExp => _regExp;

  /// Invalid-pattern error message, or `null`.
  String? get error => _error;

  /// Current matching options.
  JsonSearchOptions get options => _options;

  /// Whether a filter is active.
  bool get isFiltered => _query.isNotEmpty;

  /// Ids on a match path (used by filter-to-matches mode).
  Set<JsonNodeId> get matchPathIds => _matchPathIds;

  /// Visible-row indices that match.
  List<int> get visibleMatchIndices => _visibleMatchIndices;

  /// Number of visible matches.
  int get visibleMatchCount => _visibleMatchCount;

  /// Index of the active match, or `-1`.
  int get currentMatchIndex => _currentMatchIndex;

  /// Replaces the document, clearing all match state.
  void setDocument(JsonDocument document) {
    _document = document;
    _resetMatches();
    _savedExpandStates = null;
    _textCache = List<String?>.filled(document.length, null);
  }

  /// Swaps in an edited [document] while preserving query configuration.
  ///
  /// The query, compiled pattern, error, options, filter mode, and saved
  /// pre-search expansion are kept; only the text cache is rebuilt and saved
  /// expansion ids that no longer exist (or are no longer collections) are
  /// pruned. Match indices are left for `JsonTreeEngine._recompute` to
  /// recompute against the new document.
  void updateDocument(JsonDocument document) {
    _document = document;
    _textCache = List<String?>.filled(document.length, null);
    _savedExpandStates?.removeWhere((id, _) {
      final node = document.nodeById(id);
      return node == null || !node.isCollection;
    });
  }

  /// Points at a structurally identical [document] after a scalar edit and
  /// drops the cached searchable text of the changed row.
  ///
  /// Only used with no active query (the matching paths are otherwise
  /// invalidated by a full recompute): the match lists are empty and the
  /// saved expansion snapshot does not exist.
  void replaceDocumentForEdit(JsonDocument document, int changedIndex) {
    _document = document;
    if (changedIndex >= 0 && changedIndex < _textCache.length) {
      _textCache[changedIndex] = null;
    }
  }

  /// Replaces the text matcher (e.g. after strings or formatting changes).
  void setMatcher(SearchMatcher matcher) {
    if (_matcher == matcher) return;
    _matcher = matcher;
    _clearCache();
  }

  /// Drops cached searchable text after an expansion change.
  ///
  /// Expanding or collapsing [node] changes the text rendered by that
  /// collection row (and by its closing-bracket row). Passing no node clears
  /// every collection and closing row, for bulk expansion mutators.
  void invalidateCollectionCache([JsonNode? node]) {
    if (_textCache.isEmpty) return;
    if (node == null) {
      _invalidatePresentationCache();
      return;
    }
    final index = node.flatIndex;
    if (index >= 0 && index < _textCache.length) {
      _textCache[index] = null;
    }
    final end = node.subtreeEndIndex;
    if (node.isCollection && end > index && end < _textCache.length) {
      _textCache[end] = null;
    }
  }

  /// Updates matching options and re-applies the current query.
  set options(JsonSearchOptions value) {
    if (_options == value) return;
    _options = value;
    _clearCache();
    if (_query.isNotEmpty) {
      _buildRegExp(_query);
    }
  }

  /// Applies a filter immediately.
  void filter(String query, {JsonSearchOptions? options}) {
    if (options != null && options != _options) {
      _options = options;
      _clearCache();
    }
    if (query.isEmpty) {
      clearFilter();
      return;
    }

    if (query != _query) _currentMatchIndex = -1;
    _query = query;
    _lowerQuery = query.toLowerCase();
    _buildRegExp(query);
    if (_textCache.length != _document.length) {
      _textCache = List<String?>.filled(_document.length, null);
    }
  }

  /// Clears the filter and returns `true` when saved expansion must be restored.
  ///
  /// The saved expansion snapshot is deliberately left in place so the
  /// controller can consume it via [restoreExpansion] after this call.
  bool clearFilter() {
    final hadFilter = _query.isNotEmpty || _regExp != null;
    _query = '';
    _lowerQuery = null;
    _regExp = null;
    _error = null;
    _clearCache();
    _resetMatches();
    return hadFilter && _savedExpandStates != null;
  }

  /// Captures expansion state when transitioning from unfiltered to filtered.
  ///
  /// The controller calls this before applying a new query, so an empty
  /// [_query] means no filter is active yet. Once a snapshot exists (or a
  /// filter is already active) it is not overwritten, which makes repeated
  /// `filter()` calls restore the state that predates the first filter.
  void captureExpansion(
    JsonDocument document,
    bool Function(JsonNode) isExpanded,
  ) {
    if (_savedExpandStates != null || _query.isNotEmpty) return;
    _savedExpandStates = {
      for (final node in document.nodes)
        if (node.isCollection) node.id: isExpanded(node),
    };
  }

  /// Restores expansion state captured before filtering.
  void restoreExpansion(void Function(JsonNodeId, bool) apply) {
    final saved = _savedExpandStates;
    if (saved == null) return;
    for (final entry in saved.entries) {
      apply(entry.key, entry.value);
    }
    _savedExpandStates = null;
  }

  /// Recomputes matches and expands ancestors of matching nodes.
  ///
  /// Returns `true` when expansion changed.
  bool updateMatchesAndPaths(
    JsonDocument document, {
    required bool Function(JsonNode) isExpanded,
    required bool Function(JsonNode) setExpanded,
  }) {
    _matchPathIds.clear();
    if (_error != null) return false;

    var expansionChanged = false;
    final matchedSubtree = List<bool>.filled(document.length, false);
    for (var i = document.length - 1; i >= 0; i--) {
      final node = document.nodes[i];
      final selfMatch = matches(node, isExpanded: isExpanded(node));
      final descendantMatch = matchedSubtree[i];
      if (!selfMatch && !descendantMatch) continue;

      _matchPathIds.add(node.id);
      if (node.isCollection) {
        if (descendantMatch && !isExpanded(node)) {
          if (setExpanded(node)) {
            expansionChanged = true;
            // The row now renders its open bracket instead of the collapsed
            // summary, so its cached searchable text is stale.
            invalidateCollectionCache(node);
          }
        }
        final end = node.subtreeEndIndex;
        if (end > i && end < document.length) {
          _matchPathIds.add(document.nodes[end].id);
        }
      }
      final parent = document.parentOf(node);
      if (parent != null && parent.flatIndex < matchedSubtree.length) {
        matchedSubtree[parent.flatIndex] = true;
      }
    }
    return expansionChanged;
  }

  /// Recomputes which visible rows match, preserving the active match when
  /// possible across visibility changes.
  void recomputeVisibleMatches(List<JsonNode> visibleNodes) {
    JsonNodeId? previousId;
    if (_currentMatchIndex >= 0 &&
        _currentMatchIndex < _visibleMatchIndices.length) {
      final idx = _visibleMatchIndices[_currentMatchIndex];
      if (idx >= 0 && idx < visibleNodes.length) {
        previousId = visibleNodes[idx].id;
      }
    }

    _visibleMatchIndices.clear();
    if (_regExp == null) {
      _visibleMatchCount = 0;
      _currentMatchIndex = -1;
      return;
    }
    for (var i = 0; i < visibleNodes.length; i++) {
      if (matches(
        visibleNodes[i],
        isExpanded: isExpandedForVisible(visibleNodes[i]),
      )) {
        _visibleMatchIndices.add(i);
      }
    }
    _visibleMatchCount = _visibleMatchIndices.length;
    if (_visibleMatchIndices.isEmpty) {
      _currentMatchIndex = -1;
      return;
    }
    if (previousId != null) {
      for (var i = 0; i < _visibleMatchIndices.length; i++) {
        final idx = _visibleMatchIndices[i];
        if (visibleNodes[idx].id == previousId) {
          _currentMatchIndex = i;
          return;
        }
      }
    }
    _currentMatchIndex = _currentMatchIndex.clamp(
      0,
      _visibleMatchIndices.length - 1,
    );
  }

  /// Set by the controller before [recomputeVisibleMatches] so collection
  /// summaries match their current expansion state.
  bool Function(JsonNode) isExpandedForVisible = (_) => true;

  /// Whether [node] matches the current filter.
  bool matches(JsonNode node, {required bool isExpanded}) {
    final fastPath =
        !_options.caseSensitive && !_options.regex && !_options.wholeWord;
    final index = node.flatIndex;
    final cacheable = index >= 0 && index < _textCache.length;
    final cached = cacheable ? _textCache[index] : null;
    // Both the cached and the freshly-built branch hold lowercase text on the
    // fast path (options changes clear the cache), so the matcher must not
    // lowercase a second time.
    final textAlreadyLowercased = fastPath;
    final text =
        cached ??
        (fastPath
            ? _matcher
                  .searchableText(node, isExpanded: isExpanded)
                  .toLowerCase()
            : _matcher.searchableText(node, isExpanded: isExpanded));
    if (cacheable && cached == null) _textCache[index] = text;
    return _matcher.matchesText(
      text,
      fastPath: fastPath,
      lowerQuery: _lowerQuery,
      regExp: _regExp,
      textAlreadyLowercased: textAlreadyLowercased,
    );
  }

  /// Moves to the next visible match.
  void nextMatch() {
    if (_visibleMatchIndices.isEmpty) return;
    _currentMatchIndex = (_currentMatchIndex + 1) % _visibleMatchIndices.length;
  }

  /// Moves to the previous visible match.
  void previousMatch() {
    if (_visibleMatchIndices.isEmpty) return;
    _currentMatchIndex = _currentMatchIndex <= 0
        ? _visibleMatchIndices.length - 1
        : _currentMatchIndex - 1;
  }

  /// Makes the visible match at [index] current, clamped to the match range.
  void selectMatch(int index) {
    if (_visibleMatchIndices.isEmpty) {
      _currentMatchIndex = -1;
      return;
    }
    _currentMatchIndex = index.clamp(0, _visibleMatchIndices.length - 1);
  }

  /// Invalidates cache entries affected by bracket/string presentation.
  void _invalidatePresentationCache() => _clearCache();

  void _clearCache() {
    _textCache = _regExp == null
        ? const []
        : List<String?>.filled(_document.length, null);
  }

  void _resetMatches() {
    _visibleMatchIndices.clear();
    _visibleMatchCount = 0;
    _currentMatchIndex = -1;
    _matchPathIds.clear();
  }

  void _buildRegExp(String query) {
    final compiled = compileSearchPattern(query, _options);
    _regExp = compiled.regExp;
    _error = compiled.error;
  }

  /// Releases cached state.
  void dispose() {
    _textCache = const [];
    _resetMatches();
  }
}
