import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_session.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_search_options.dart';
import '../core/json_tree_replace.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_menu_button.dart';
import 'json_find_bar.dart';
import 'json_replace_preview_dialog.dart';
import 'json_tree_slot_builders.dart';

/// Runs a replace action from the search bar.
///
/// [scope] is the selected replace scope and the returned result drives the
/// status announcement.
typedef JsonTreeReplaceAction = JsonTreeEditResult Function(
  String replacement,
  JsonTreeReplaceScope scope,
);

/// Tree search bar: a thin adapter over the shared [JsonFindBar] bound to a
/// [JsonTreeSession].
///
/// Preserves the tree search behavior (debounced live search, All / Keys /
/// Values replace scope, filter-to-matches, replace semantics with skipped
/// counts, and pattern errors) while rendering the one find bar used by
/// Code and Table. The scope dropdown sits after the field in row 1 and
/// the filter toggle outside the field. Keyboard shortcuts: `Enter` /
/// `Shift+Enter` or `F3` / `Shift+F3` move between matches; `Escape`
/// clears the active query or invokes [onClose] when empty. When
/// [enableReplace] is `true`, the chevron reveals a replace row where
/// `Enter` replaces the current match, `Ctrl`/`Cmd`+`Shift`+`Enter` (or
/// `Alt`+`Enter`) replaces all, and `Escape` clears the replacement,
/// collapses the row, or closes the bar in that order.
class JsonTreeSearchBar extends StatefulWidget {
  /// Creates a search bar bound to [session].
  const JsonTreeSearchBar({
    super.key,
    required this.session,
    this.style,
    this.strings,
    this.debounceDuration = const Duration(milliseconds: 150),
    this.showOptions = true,
    this.showFilterToggle = true,
    this.showMatchNavigation = true,
    this.showResultCount = true,
    this.hintText,
    this.hintStyle,
    this.padding,
    this.textController,
    this.focusNode,
    this.onChanged,
    this.onClose,
    this.trailing = const [],
    this.narrowLayoutBreakpoint = 500,
    this.enableReplace = false,
    this.replaceExpanded,
    this.initialReplaceExpanded = false,
    this.onReplaceExpandedChanged,
    this.replaceController,
    this.replaceFocusNode,
    this.replaceHintText,
    this.onReplace,
    this.onReplaceAll,
    this.canEdit,
    this.editValidator,
  });

  /// Session whose search state is edited.
  final JsonTreeSession session;

  /// Visual style, resolved like the tree when omitted.
  final JsonEditorStyle? style;

  /// Localized labels.
  final JsonEditorStrings? strings;

  /// Debounce delay.
  final Duration debounceDuration;

  /// Whether the mode toggles (`Aa`, `Whole word`, `.*`) are shown.
  final bool showOptions;

  /// Whether the filter-to-matches toggle is shown.
  final bool showFilterToggle;

  /// Whether previous/next match buttons are shown.
  final bool showMatchNavigation;

  /// Whether the match count is shown.
  final bool showResultCount;

  /// Hint override.
  final String? hintText;

  /// Style override for the hint text.
  final TextStyle? hintStyle;

  /// Padding around the bar content inside the header strip; defaults from
  /// `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Optional external text controller.
  final TextEditingController? textController;

  /// Optional external focus node.
  final FocusNode? focusNode;

  /// Called on text change.
  final ValueChanged<String>? onChanged;

  /// Called when the user closes the search bar (via `×` or `Escape` on an
  /// empty query). When `null`, the close button is hidden.
  final VoidCallback? onClose;

  /// Extra widgets appended to the bar.
  ///
  /// In the wide layout they sit before the close button. In the narrow
  /// two-row layout they stay in the top row, before the close button. They
  /// follow the ambient [Directionality] and should be compact enough to fit
  /// next to the search field.
  final List<Widget> trailing;

  /// Width below which the bar switches to its narrow two-row layout.
  final double narrowLayoutBreakpoint;

  /// Whether the replace row can be revealed.
  ///
  /// Defaults to `false`, which keeps the bar a pure search field. Hosts such
  /// as `JsonTree` enable it when the tree is editable.
  final bool enableReplace;

  /// Controls whether the replace row is expanded.
  ///
  /// When `null` the bar manages the state itself, starting from
  /// [initialReplaceExpanded] and reporting changes through
  /// [onReplaceExpandedChanged].
  final bool? replaceExpanded;

  /// Initial expansion of the replace row when [replaceExpanded] is `null`.
  final bool initialReplaceExpanded;

  /// Called when the replace row is shown or hidden.
  final ValueChanged<bool>? onReplaceExpandedChanged;

  /// Optional external controller for the replace input.
  final TextEditingController? replaceController;

  /// Optional external focus node for the replace input.
  final FocusNode? replaceFocusNode;

  /// Hint override for the replace input.
  final String? replaceHintText;

  /// Overrides the replace-current action.
  ///
  /// When `null`, [JsonTreeSession.replaceCurrent] runs with [canEdit] and
  /// [editValidator].
  final JsonTreeReplaceAction? onReplace;

  /// Overrides the replace-all action.
  ///
  /// When `null`, [JsonTreeSession.replaceAll] runs with [canEdit] and
  /// [editValidator].
  final JsonTreeReplaceAction? onReplaceAll;

  /// Gates which nodes and fields may be replaced.
  ///
  /// Key candidates are checked with [JsonEditAction.editKey] and value
  /// candidates with [JsonEditAction.editValue]. When `null`, every
  /// structurally valid candidate is allowed.
  final JsonEditorCanEdit? canEdit;

  /// Validator forwarded to the controller's replace methods.
  final JsonEditValidator? editValidator;

  @override
  State<JsonTreeSearchBar> createState() => _JsonTreeSearchBarState();
}

class _JsonTreeSearchBarState extends State<JsonTreeSearchBar> {
  late TextEditingController _text;
  late FocusNode _focus;
  late bool _ownsText;
  late bool _ownsFocus;

  late TextEditingController _replace;
  late FocusNode _replaceFocus;
  late bool _ownsReplaceText;
  late bool _ownsReplaceFocus;
  bool _replaceExpanded = false;
  JsonTreeReplaceScope _replaceScope = JsonTreeReplaceScope.all;
  String? _replaceStatus;
  Timer? _replaceStatusTimer;

  late String _lastReplaceText;
  late Listenable _searchListenable;

  Object? _cachedReplaceDocument;
  String? _cachedReplaceQuery;
  JsonSearchOptions? _cachedReplaceOptions;
  String? _cachedReplaceText;
  JsonTreeReplaceScope? _cachedReplaceScope;
  JsonEditorCanEdit? _cachedCanEdit;
  int _cachedMatchIndex = -1;
  int _cachedVisibleMatchCount = -1;
  bool _cachedCanReplace = false;
  bool _cachedCanReplaceAll = false;

  @override
  void initState() {
    super.initState();
    _ownsText = widget.textController == null;
    _text =
        widget.textController ??
        TextEditingController(text: widget.session.searchQuery);
    _ownsFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonTreeSearchBar');
    _ownsReplaceText = widget.replaceController == null;
    _replace = widget.replaceController ?? TextEditingController();
    _lastReplaceText = _replace.text;
    _replace.addListener(_onReplaceTextChanged);
    _ownsReplaceFocus = widget.replaceFocusNode == null;
    _replaceFocus =
        widget.replaceFocusNode ??
        FocusNode(debugLabel: 'JsonTreeSearchBar.replace');
    _replaceExpanded =
        widget.enableReplace &&
        (widget.replaceExpanded ?? widget.initialReplaceExpanded);
    _searchListenable = Listenable.merge([
      widget.session.searchListenable,
      widget.session.documentListenable,
    ]);
    widget.session.searchListenable.addListener(_onController);
  }

  @override
  void didUpdateWidget(covariant JsonTreeSearchBar old) {
    super.didUpdateWidget(old);
    if (widget.session != old.session) {
      old.session.searchListenable.removeListener(_onController);
      widget.session.searchListenable.addListener(_onController);
      _searchListenable = Listenable.merge([
        widget.session.searchListenable,
        widget.session.documentListenable,
      ]);
      _syncText();
    }
    if (widget.textController != old.textController) {
      if (_ownsText) _text.dispose();
      _ownsText = widget.textController == null;
      _text =
          widget.textController ??
          TextEditingController(text: widget.session.searchQuery);
    }
    if (widget.focusNode != old.focusNode) {
      if (_ownsFocus) _focus.dispose();
      _ownsFocus = widget.focusNode == null;
      _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonTreeSearchBar');
    }
    if (widget.replaceController != old.replaceController) {
      _replace.removeListener(_onReplaceTextChanged);
      if (_ownsReplaceText) _replace.dispose();
      _ownsReplaceText = widget.replaceController == null;
      _replace = widget.replaceController ?? TextEditingController();
      _lastReplaceText = _replace.text;
      _replace.addListener(_onReplaceTextChanged);
    }
    if (widget.replaceFocusNode != old.replaceFocusNode) {
      if (_ownsReplaceFocus) _replaceFocus.dispose();
      _ownsReplaceFocus = widget.replaceFocusNode == null;
      _replaceFocus =
          widget.replaceFocusNode ??
          FocusNode(debugLabel: 'JsonTreeSearchBar.replace');
    }
    if (!widget.enableReplace && _replaceExpanded) {
      _replaceExpanded = false;
    }
  }

  @override
  void dispose() {
    _replaceStatusTimer?.cancel();
    _replaceStatusTimer = null;
    widget.session.searchListenable.removeListener(_onController);
    _replace.removeListener(_onReplaceTextChanged);
    if (_ownsText) _text.dispose();
    if (_ownsFocus) _focus.dispose();
    if (_ownsReplaceText) _replace.dispose();
    if (_ownsReplaceFocus) _replaceFocus.dispose();
    super.dispose();
  }

  void _onReplaceTextChanged() {
    final text = _replace.text;
    if (text == _lastReplaceText) return;
    _lastReplaceText = text;
    if (mounted) setState(() {});
  }

  void _onController() {
    if (!_focus.hasFocus) _syncText();
  }

  void _syncText() {
    final query = widget.session.searchQuery;
    if (_text.text == query) return;
    _text.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
  }

  JsonEditorStrings get _resolvedStrings =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  bool get _isReplaceExpanded =>
      widget.enableReplace && (widget.replaceExpanded ?? _replaceExpanded);

  void _changed(String value) {
    widget.onChanged?.call(value);
    if (value.isEmpty) {
      widget.session.clearSearch();
    } else {
      widget.session.searchDebounced(
        value,
        delay: widget.debounceDuration,
        options: widget.session.searchOptions,
      );
    }
  }

  void _optionsChanged(JsonSearchOptions options) {
    widget.session.search(_text.text, options: options);
  }

  bool _canReplace(JsonNode node, bool isKey) {
    final gate = widget.canEdit;
    if (gate == null) return true;
    return gate(
      node,
      isKey ? JsonEditAction.editKey : JsonEditAction.editValue,
    );
  }

  String? _replaceStatusMessage(JsonTreeEditResult result) {
    if (result.failure == JsonTreeEditFailure.permissionRestricted) {
      return _resolvedStrings.edit.permissionRestricted;
    }
    final replace = result.replaceResult;
    if (replace == null || replace.skippedCount == 0) return null;
    return _resolvedStrings.edit.replacedWithSkippedAnnouncement(
      replaced: replace.replacedCount,
      skipped: replace.skippedCount,
    );
  }

  void _showReplaceStatus(JsonTreeEditResult result) {
    final message = _replaceStatusMessage(result);
    _replaceStatusTimer?.cancel();
    _replaceStatusTimer = null;
    if (message == null) return;
    setState(() => _replaceStatus = message);
    _replaceStatusTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _replaceStatus = null);
    });
  }

  // Returns 0 so the shared bar does not also show its generic replace
  // status over the tree-specific (skipped-aware) message above.
  int _performReplace(String replacement) {
    final action = widget.onReplace;
    final result = action != null
        ? action(replacement, _replaceScope)
        : widget.session.replaceCurrent(
            replacement,
            scope: _replaceScope,
            canReplace: _canReplace,
            validator: widget.editValidator,
          );
    _showReplaceStatus(result);
    return 0;
  }

  int _performReplaceAll(String replacement) {
    final action = widget.onReplaceAll;
    final result = action != null
        ? action(replacement, _replaceScope)
        : widget.session.replaceAll(
            replacement,
            scope: _replaceScope,
            canReplace: _canReplace,
            validator: widget.editValidator,
          );
    _showReplaceStatus(result);
    return 0;
  }

  Future<void> _previewReplace(String replacement) async {
    final scope = _replaceScope;
    await showJsonReplacePreviewDialog(
      context,
      session: widget.session,
      preview: () => widget.session.previewReplaceAll(
        replacement,
        scope: scope,
        canReplace: _canReplace,
        validator: widget.editValidator,
      ),
      style: widget.style,
      strings: widget.strings,
    );
  }

  Widget _scopeButton(JsonEditorStyle style, JsonEditorStrings strings) {
    final options = <(JsonTreeReplaceScope, String)>[
      (JsonTreeReplaceScope.all, strings.edit.replaceScopeAll),
      (JsonTreeReplaceScope.keys, strings.edit.replaceScopeKeys),
      (JsonTreeReplaceScope.valuesOnly, strings.edit.replaceScopeValues),
    ];
    final currentLabel = options
        .firstWhere((option) => option.$1 == _replaceScope)
        .$2;
    return JsonEditorMenuButton(
      label: currentLabel,
      tooltip: currentLabel,
      variant: JsonEditorButtonVariant.outline,
      size: JsonEditorButtonSize.forBar(context, style: style),
      labelMode: JsonEditorButtonLabelMode.always,
      ellipsize: true,
      style: style,
      items: [
        for (final (scope, label) in options)
          JsonEditorMenuItem(
            label: label,
            selected: scope == _replaceScope,
            onInvoke: () {
              setState(() => _replaceScope = scope);
              if (_isReplaceExpanded) _replaceFocus.requestFocus();
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final strings =
        widget.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    return ListenableBuilder(
      listenable: _searchListenable,
      builder: (context, _) {
        final session = widget.session;
        final replaceExpanded = _isReplaceExpanded;
        final bool canReplace;
        final bool canReplaceAll;
        if (!replaceExpanded) {
          canReplace = false;
          canReplaceAll = false;
        } else {
          final doc = session.document;
          final query = session.searchQuery;
          final opts = session.searchOptions;
          final replaceText = _replace.text;
          final matchIndex = session.currentSearchMatchIndex;
          final visibleCount = session.searchMatchCount;
          final allKeyChanged =
              !identical(_cachedReplaceDocument, doc) ||
              _cachedReplaceQuery != query ||
              _cachedReplaceOptions != opts ||
              _cachedReplaceText != replaceText ||
              _cachedReplaceScope != _replaceScope ||
              _cachedCanEdit != widget.canEdit;
          if (allKeyChanged) {
            _cachedReplaceDocument = doc;
            _cachedReplaceQuery = query;
            _cachedReplaceOptions = opts;
            _cachedReplaceText = replaceText;
            _cachedReplaceScope = _replaceScope;
            _cachedCanEdit = widget.canEdit;
            _cachedCanReplaceAll = session.hasReplaceableMatches(
              replacement: replaceText,
              scope: _replaceScope,
              canReplace: _canReplace,
            );
          }
          if (allKeyChanged ||
              _cachedMatchIndex != matchIndex ||
              _cachedVisibleMatchCount != visibleCount) {
            _cachedMatchIndex = matchIndex;
            _cachedVisibleMatchCount = visibleCount;
            _cachedCanReplace = session.canReplaceCurrent(
              replacement: replaceText,
              scope: _replaceScope,
              canReplace: _canReplace,
            );
          }
          canReplace = _cachedCanReplace;
          canReplaceAll = _cachedCanReplaceAll;
        }
        return JsonFindBar(
          query: session.searchQuery,
          options: session.searchOptions,
          error: session.searchError,
          totalMatches: session.searchMatchCount,
          currentMatchIndex: session.currentSearchMatchIndex,
          onQueryChanged: _changed,
          onOptionsChanged: _optionsChanged,
          onPreviousMatch: session.previousMatch,
          onNextMatch: session.nextMatch,
          onClose: widget.onClose,
          enableReplace: widget.enableReplace,
          replaceExpanded: replaceExpanded,
          onReplaceExpandedChanged: (value) {
            widget.onReplaceExpandedChanged?.call(value);
            if (widget.replaceExpanded == null && mounted) {
              setState(() => _replaceExpanded = value);
            }
          },
          onReplace: _performReplace,
          onReplaceAll: _performReplaceAll,
          onPreviewReplace: widget.onReplaceAll == null
              ? (replacement) => unawaited(_previewReplace(replacement))
              : null,
          canReplace: canReplace,
          canReplaceAll: canReplaceAll,
          hintText: widget.hintText,
          hintStyle: widget.hintStyle,
          replaceHintText: widget.replaceHintText,
          statusMessage: _replaceStatus,
          scope: widget.enableReplace && replaceExpanded
              ? _scopeButton(style, strings)
              : null,
          filterToMatches: widget.showFilterToggle
              ? session.filterToMatches
              : null,
          onFilterToMatchesChanged: (value) => session.filterToMatches = value,
          showMatchCount: widget.showResultCount,
          showMatchNavigation: widget.showMatchNavigation,
          showOptions: widget.showOptions,
          padding: widget.padding,
          trailing: widget.trailing,
          style: style,
          strings: strings,
          textController: _text,
          focusNode: _focus,
          replaceController: _replace,
          replaceFocusNode: _replaceFocus,
          narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
        );
      },
    );
  }
}
