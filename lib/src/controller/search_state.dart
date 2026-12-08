import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/json_tree_search_options.dart';
import '../core/search_matcher.dart';

/// Owns query, options, caching, and match tracking.
///
/// Presentation-only concerns live in [SearchMatcher]; debouncing is owned by
/// `JsonTreeController`. This class focuses on the stateful parts of matching.
class SearchState {
  /// Creates search state using [matcher] for searchable text.
  SearchState(SearchMatcher matcher) : _matcher = matcher;

  JsonDocument _document = JsonDocument(const []);
  SearchMatcher _matcher;

  String _query = '';
  String? _lowerQuery;
  RegExp? _regExp;
  String? _error;
  JsonTreeSearchOptions _options = JsonTreeSearchOptions.defaults;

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
  JsonTreeSearchOptions get options => _options;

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
  /// pruned. Match indices are left for `JsonTreeController._recompute` to
  /// recompute against the new document.
  void updateDocument(JsonDocument document) {
    _document = document;
    _textCache = List<String?>.filled(document.length, null);
    _savedExpandStates?.removeWhere((id, _) {
      final node = document.nodeById(id);
      return node == null || !node.isCollection;
    });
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
  set options(JsonTreeSearchOptions value) {
    if (_options == value) return;
    _options = value;
    _clearCache();
    if (_query.isNotEmpty) {
      _buildRegExp(_query);
    }
  }

  /// Applies a filter immediately.
  void filter(String query, {JsonTreeSearchOptions? options}) {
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
    if (_options.regex && query.length > _options.maxPatternLength) {
      _regExp = null;
      _error =
          'Regex pattern exceeds the maximum length of '
          '${_options.maxPatternLength} characters.';
      return;
    }
    var pattern = _options.regex ? query : RegExp.escape(query);
    // Validate the raw pattern first. Wrapping an invalid pattern such as `[`
    // in a non-capturing group can turn it into a syntactically valid pattern,
    // which would hide the user's error.
    try {
      RegExp(pattern, caseSensitive: _options.caseSensitive, unicode: true);
    } on FormatException catch (error) {
      _regExp = null;
      _error = error.message;
      return;
    }
    if (_options.wholeWord && pattern.isNotEmpty) {
      // Unicode-aware boundaries: letters, digits, and underscore are word
      // characters regardless of script. Applied to every pattern (including
      // regex patterns such as \d+) so "a123b" is not a whole-word match.
      pattern = '(?<![\\p{L}\\p{N}_])(?:$pattern)(?![\\p{L}\\p{N}_])';
    }
    if (_hasNestedQuantifiedGroup(pattern)) {
      _regExp = null;
      _error =
          'Regex pattern contains a quantified group with a nested '
          'quantifier and was rejected.';
      return;
    }
    try {
      _regExp = RegExp(
        pattern,
        caseSensitive: _options.caseSensitive,
        unicode: true,
      );
      _error = null;
    } on FormatException catch (error) {
      _regExp = null;
      _error = error.message;
    }
  }

  /// Conservative guard against shapes like `(a+)+`, `(a*)*`, or `(a+)*`,
  /// where a quantified group's body already contains a quantifier.
  ///
  /// This is deliberately a text scan, not a full regex parser: escaped
  /// characters and character classes are skipped so literal searches and
  /// patterns such as `[+]` never trigger a false positive.
  static bool _hasNestedQuantifiedGroup(String pattern) {
    final groupHasQuantifier = <bool>[];
    var inClass = false;
    var escaped = false;
    for (var i = 0; i < pattern.length; i++) {
      final char = pattern[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (char == r'\') {
        escaped = true;
        continue;
      }
      if (inClass) {
        if (char == ']') inClass = false;
        continue;
      }
      if (char == '[') {
        inClass = true;
        continue;
      }
      if (char == '(') {
        groupHasQuantifier.add(false);
        continue;
      }
      if (char == ')') {
        final hadQuantifier = groupHasQuantifier.isEmpty
            ? false
            : groupHasQuantifier.removeLast();
        if (hadQuantifier && _isQuantifierAt(pattern, i + 1)) return true;
        if (hadQuantifier && groupHasQuantifier.isNotEmpty) {
          groupHasQuantifier[groupHasQuantifier.length - 1] = true;
        }
        continue;
      }
      // `?` directly after `(` is a group modifier (?:, ?=, ?!, ?<=, ?<!),
      // not a quantifier.
      if (char == '?' && i > 0 && pattern[i - 1] == '(') continue;
      if (_isQuantifierAt(pattern, i)) {
        if (groupHasQuantifier.isNotEmpty) {
          groupHasQuantifier[groupHasQuantifier.length - 1] = true;
        }
        final close = char == '{' ? pattern.indexOf('}', i + 1) : -1;
        if (close != -1) i = close;
      }
    }
    return false;
  }

  /// Whether a quantifier starts at [index] in [pattern].
  static bool _isQuantifierAt(String pattern, int index) {
    if (index >= pattern.length) return false;
    final char = pattern[index];
    if (char == '+' || char == '*' || char == '?') return true;
    if (char != '{') return false;
    final close = pattern.indexOf('}', index + 1);
    if (close <= index + 1) return false;
    for (var i = index + 1; i < close; i++) {
      final digit = pattern.codeUnitAt(i);
      final isDigit = digit >= 0x30 && digit <= 0x39;
      if (!isDigit && digit != 0x2C) return false;
    }
    return true;
  }

  /// Releases cached state.
  void dispose() {
    _textCache = const [];
    _resetMatches();
  }
}
