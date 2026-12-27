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

  JsonDocument _document = JsonDocument.empty();
  SearchMatcher _matcher;

  String _query = '';
  String? _lowerQuery;
  RegExp? _regExp;
  String? _error;
  JsonSearchOptions _options = JsonSearchOptions.defaults;

  /// Whether filter-to-matches mode is active.
  bool filterToMatches = false;
  List<String?> _textCache = const [];
  List<bool?>? _matchedFlags;

  final List<int> _visibleMatchIndices = <int>[];
  int _visibleMatchCount = 0;
  int _currentMatchIndex = -1;
  final Set<JsonNodeId> _matchPathIds = <JsonNodeId>{};
  bool _matchPathsBuilt = false;
  Set<JsonNodeId>? _savedCollapsedIds;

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
    _savedCollapsedIds = null;
    _textCache = const [];
    _matchedFlags = null;
  }

  /// Swaps in an edited [document] while preserving query configuration.
  ///
  /// The query, compiled pattern, error, options, filter mode, and saved
  /// pre-search expansion are kept; only the text cache is reset lazily and
  /// saved expansion ids that no longer exist (or are no longer collections)
  /// are pruned. Match indices are left for `JsonTreeEngine._recompute` to
  /// recompute against the new document.
  void updateDocument(JsonDocument document) {
    _document = document;
    _textCache = _query.isEmpty
        ? const []
        : List<String?>.filled(document.length, null);
    _matchedFlags = null;
    _matchPathsBuilt = false;
    _savedCollapsedIds?.removeWhere((id) {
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
    if (_matchedFlags != null &&
        changedIndex >= 0 &&
        changedIndex < _matchedFlags!.length) {
      _matchedFlags![changedIndex] = null;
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
  /// only collection and closing rows, preserving primitive leaf caches.
  void invalidateCollectionCache([JsonNode? node]) {
    final flags = _matchedFlags;
    if (_textCache.isEmpty && flags == null) return;
    if (node == null) {
      final nodes = _document.nodes;
      final cacheLen = _textCache.length < nodes.length
          ? _textCache.length
          : nodes.length;
      final flagsLen = flags != null && flags.length < nodes.length
          ? flags.length
          : (flags == null ? 0 : nodes.length);
      for (var i = 0; i < nodes.length; i++) {
        final n = nodes[i];
        if (n.isCollection || n.isClosingBracket) {
          if (i < cacheLen) _textCache[i] = null;
          if (flags != null && i < flagsLen) flags[i] = null;
        }
      }
      return;
    }
    final index = node.flatIndex;
    if (index >= 0 && index < _textCache.length) {
      _textCache[index] = null;
    }
    if (flags != null && index >= 0 && index < flags.length) {
      flags[index] = null;
    }
    final end = node.subtreeEndIndex;
    if (node.isCollection && end > index) {
      if (end < _textCache.length) _textCache[end] = null;
      if (flags != null && end < flags.length) flags[end] = null;
    }
  }

  /// Updates matching options and re-applies the current query.
  set options(JsonSearchOptions value) {
    if (_options == value) return;
    _options = value;
    _clearCache();
    _matchPathsBuilt = false;
    if (_query.isNotEmpty) {
      _lowerQuery = _options.caseSensitive ? null : _query.toLowerCase();
      _buildRegExp(_query);
    } else {
      _lowerQuery = null;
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
    _lowerQuery = _options.caseSensitive ? null : query.toLowerCase();
    _matchedFlags = null;
    _matchPathsBuilt = false;
    _buildRegExp(query);
    if (_textCache.length != _document.length) {
      _textCache = List<String?>.filled(_document.length, null);
    }
  }

  /// Clears the filter and returns `true` when saved expansion must be restored.
  ///
  /// The saved expansion snapshot is deliberately left in place so the
  /// controller can consume it via [restoreCollapsedIds] after this call.
  bool clearFilter() {
    final hadFilter = _query.isNotEmpty || _regExp != null;
    _query = '';
    _lowerQuery = null;
    _regExp = null;
    _error = null;
    _clearCache();
    _resetMatches();
    return hadFilter && _savedCollapsedIds != null;
  }

  /// Captures the pre-search collapsed collection ids when transitioning from
  /// unfiltered to filtered.
  ///
  /// The controller calls this before applying a new query, so an empty
  /// [_query] means no filter is active yet. Once a snapshot exists (or a
  /// filter is already active) it is not overwritten, which makes repeated
  /// `filter()` calls restore the state that predates the first filter.
  void captureCollapsedIds(Set<JsonNodeId> collapsedIds) {
    if (_savedCollapsedIds != null || _query.isNotEmpty) return;
    _savedCollapsedIds = Set<JsonNodeId>.of(collapsedIds);
  }

  /// Restores pre-search collapsed ids captured before filtering.
  void restoreCollapsedIds(void Function(Set<JsonNodeId> collapsedIds) apply) {
    final saved = _savedCollapsedIds;
    if (saved == null) return;
    apply(saved);
    _savedCollapsedIds = null;
  }

  /// Recomputes matches and expands ancestors of matching nodes.
  ///
  /// [openMatches] can show more of an expanded ancestor: it gets the
  /// ancestor and a test for the children that match or hold a match.
  ///
  /// Returns `true` when expansion changed.
  bool updateMatchesAndPaths(
    JsonDocument document, {
    required bool Function(JsonNode) isExpanded,
    required bool Function(JsonNode) setExpanded,
    bool Function(JsonNode parent, bool Function(JsonNode child) hasMatch)?
    openMatches,
  }) {
    _matchPathIds.clear();
    _matchPathsBuilt = false;
    if (_error != null || _query.isEmpty) {
      _matchedFlags = null;
      return false;
    }

    final len = document.length;
    final flags = List<bool?>.filled(len, null);
    final buildPaths = filterToMatches;
    var expansionChanged = false;
    final matchedSubtree = List<bool>.filled(len, false);
    bool hasMatch(JsonNode child) =>
        flags[child.flatIndex] == true || matchedSubtree[child.flatIndex];
    for (var i = len - 1; i >= 0; i--) {
      final node = document.nodes[i];
      var selfMatch = matches(node, isExpanded: isExpanded(node));
      final descendantMatch = matchedSubtree[i];
      if (!selfMatch && !descendantMatch) {
        flags[i] = false;
        continue;
      }

      if (buildPaths) _matchPathIds.add(node.id);
      if (node.isCollection) {
        if (descendantMatch && !isExpanded(node)) {
          if (setExpanded(node)) {
            expansionChanged = true;
            // The row now renders its open bracket instead of the collapsed
            // summary, so its cached searchable text and self-match are stale.
            invalidateCollectionCache(node);
            selfMatch = matches(node, isExpanded: true);
          }
        }
        if (descendantMatch && (openMatches?.call(node, hasMatch) ?? false)) {
          expansionChanged = true;
        }
        if (buildPaths) {
          final end = node.subtreeEndIndex;
          if (end > i && end < len) {
            _matchPathIds.add(document.nodes[end].id);
          }
        }
      }
      flags[i] = selfMatch;
      final parent = document.parentOf(node);
      if (parent != null && parent.flatIndex < matchedSubtree.length) {
        matchedSubtree[parent.flatIndex] = true;
      }
    }
    _matchedFlags = flags;
    _matchPathsBuilt = buildPaths;
    return expansionChanged;
  }

  /// Ensures [_matchPathIds] is populated when toggling [filterToMatches] on
  /// without re-scanning every node's searchable text if cached match flags
  /// already exist.
  void ensureMatchPaths(
    JsonDocument document, {
    required bool Function(JsonNode) isExpanded,
  }) {
    if (_matchPathsBuilt || _error != null || _query.isEmpty) return;
    _matchPathIds.clear();
    final flags = _matchedFlags;
    final len = document.length;
    final matchedSubtree = List<bool>.filled(len, false);
    for (var i = len - 1; i >= 0; i--) {
      final node = document.nodes[i];
      final cached = flags != null && i < flags.length ? flags[i] : null;
      final selfMatch = cached ?? matches(node, isExpanded: isExpanded(node));
      if (flags != null && i < flags.length && cached == null) {
        flags[i] = selfMatch;
      }
      final descendantMatch = matchedSubtree[i];
      if (!selfMatch && !descendantMatch) continue;
      _matchPathIds.add(node.id);
      if (node.isCollection) {
        final end = node.subtreeEndIndex;
        if (end > i && end < len) {
          _matchPathIds.add(document.nodes[end].id);
        }
      }
      final parent = document.parentOf(node);
      if (parent != null && parent.flatIndex < matchedSubtree.length) {
        matchedSubtree[parent.flatIndex] = true;
      }
    }
    _matchPathsBuilt = true;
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
    final flags = _matchedFlags;
    final flagsLen = flags?.length ?? 0;
    for (var i = 0; i < visibleNodes.length; i++) {
      final node = visibleNodes[i];
      // A chunk row is no data. Its children are counted when it is open.
      if (node.isRangeChunk) continue;
      final flat = node.flatIndex;
      bool matched;
      if (flags != null && flat >= 0 && flat < flagsLen) {
        final cached = flags[flat];
        if (cached != null) {
          matched = cached;
        } else {
          matched = matches(node, isExpanded: isExpandedForVisible(node));
          flags[flat] = matched;
        }
      } else {
        matched = matches(node, isExpanded: isExpandedForVisible(node));
      }
      if (matched) _visibleMatchIndices.add(i);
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
    if (_query.isEmpty) return false;
    final index = node.flatIndex;
    final cacheable = index >= 0 && index < _textCache.length;
    final cached = cacheable ? _textCache[index] : null;
    if (!_options.regex && !_options.wholeWord) {
      if (_options.caseSensitive) {
        final text =
            cached ?? _matcher.searchableText(node, isExpanded: isExpanded);
        if (cacheable && cached == null) _textCache[index] = text;
        return text.contains(_query);
      }
      final text =
          cached ??
          _matcher.searchableText(node, isExpanded: isExpanded).toLowerCase();
      if (cacheable && cached == null) _textCache[index] = text;
      return text.contains(_lowerQuery!);
    }
    final text =
        cached ?? _matcher.searchableText(node, isExpanded: isExpanded);
    if (cacheable && cached == null) _textCache[index] = text;
    return _matcher.matchesText(
      text,
      fastPath: false,
      lowerQuery: _lowerQuery,
      regExp: _regExp,
      textAlreadyLowercased: false,
    );
  }

  /// Moves to the next visible match, wrapping once. Returns `false` when
  /// there is no match.
  bool nextMatch() {
    if (_visibleMatchIndices.isEmpty) return false;
    _currentMatchIndex = (_currentMatchIndex + 1) % _visibleMatchIndices.length;
    return true;
  }

  /// Moves to the previous visible match, wrapping once. Returns `false`
  /// when there is no match.
  bool previousMatch() {
    if (_visibleMatchIndices.isEmpty) return false;
    _currentMatchIndex = _currentMatchIndex <= 0
        ? _visibleMatchIndices.length - 1
        : _currentMatchIndex - 1;
    return true;
  }

  /// Makes the visible match at [index] current, clamped to the match range.
  void selectMatch(int index) {
    if (_visibleMatchIndices.isEmpty) {
      _currentMatchIndex = -1;
      return;
    }
    _currentMatchIndex = index.clamp(0, _visibleMatchIndices.length - 1);
  }

  void _clearCache() {
    _textCache = _query.isEmpty
        ? const []
        : List<String?>.filled(_document.length, null);
    _matchedFlags = null;
  }

  void _resetMatches() {
    _visibleMatchIndices.clear();
    _visibleMatchCount = 0;
    _currentMatchIndex = -1;
    _matchPathIds.clear();
    _matchPathsBuilt = false;
    _matchedFlags = null;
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
