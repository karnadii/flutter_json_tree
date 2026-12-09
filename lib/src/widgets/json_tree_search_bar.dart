import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_tree_replace.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_icons.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'json_tree_slot_builders.dart';

/// Runs a replace action from the search bar.
///
/// [scope] is the selected replace scope and the returned result drives the
/// status announcement.
typedef JsonTreeReplaceAction = JsonTreeReplaceResult Function(
  String replacement,
  JsonTreeReplaceScope scope,
);

/// A compact, code-editor style search bar with match navigation, inline mode
/// toggles, filter-to-matches mode, optional find-and-replace, and optional
/// close action.
///
/// Adapts automatically between wide single-row layouts and narrow mobile
/// widths. Keyboard shortcuts: `Enter` / `Shift+Enter` or `F3` / `Shift+F3`
/// move between matches; `Escape` clears the active query or invokes [onClose]
/// when empty. When [enableReplace] is `true`, a chevron reveals a replace row
/// where `Enter` replaces the current match, `Ctrl`/`Cmd`+`Shift`+`Enter` (or
/// `Alt`+`Enter`) replaces all, and `Escape` clears the replacement, collapses
/// the row, or closes the bar in that order.
class JsonTreeSearchBar extends StatefulWidget {
  /// Creates a search bar bound to [controller].
  const JsonTreeSearchBar({
    super.key,
    required this.controller,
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

  /// Controller whose search state is edited.
  final JsonTreeController controller;

  /// Visual style, resolved like the tree when omitted.
  final JsonTreeStyle? style;

  /// Localized labels.
  final JsonTreeStrings? strings;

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
  /// When `null`, [JsonTreeController.replaceCurrent] runs with [canEdit] and
  /// [editValidator].
  final JsonTreeReplaceAction? onReplace;

  /// Overrides the replace-all action.
  ///
  /// When `null`, [JsonTreeController.replaceAll] runs with [canEdit] and
  /// [editValidator].
  final JsonTreeReplaceAction? onReplaceAll;

  /// Gates which nodes and fields may be replaced.
  ///
  /// Key candidates are checked with [JsonTreeEditAction.editKey] and value
  /// candidates with [JsonTreeEditAction.editValue]. When `null`, every
  /// structurally valid candidate is allowed.
  final JsonTreeCanEdit? canEdit;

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
  bool _hasFocus = false;

  late TextEditingController _replace;
  late FocusNode _replaceFocus;
  late bool _ownsReplaceText;
  late bool _ownsReplaceFocus;
  bool _hasReplaceFocus = false;
  bool _replaceExpanded = false;
  JsonTreeReplaceScope _replaceScope = JsonTreeReplaceScope.all;
  String? _replaceStatus;
  Timer? _replaceStatusTimer;

  @override
  void initState() {
    super.initState();
    _ownsText = widget.textController == null;
    _text =
        widget.textController ??
        TextEditingController(text: widget.controller.searchQuery);
    _ownsFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonTreeSearchBar');
    _hasFocus = _focus.hasFocus;
    _focus.addListener(_onFocusChanged);
    _ownsReplaceText = widget.replaceController == null;
    _replace = widget.replaceController ?? TextEditingController();
    _replace.addListener(_onReplaceTextChanged);
    _ownsReplaceFocus = widget.replaceFocusNode == null;
    _replaceFocus =
        widget.replaceFocusNode ??
        FocusNode(debugLabel: 'JsonTreeSearchBar.replace');
    _hasReplaceFocus = _replaceFocus.hasFocus;
    _replaceFocus.addListener(_onReplaceFocusChanged);
    _replaceExpanded =
        widget.enableReplace &&
        (widget.replaceExpanded ?? widget.initialReplaceExpanded);
    widget.controller.addListener(_onController);
  }

  @override
  void didUpdateWidget(covariant JsonTreeSearchBar old) {
    super.didUpdateWidget(old);
    if (widget.controller != old.controller) {
      old.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
      _syncText();
    }
    if (widget.textController != old.textController) {
      if (_ownsText) _text.dispose();
      _ownsText = widget.textController == null;
      _text =
          widget.textController ??
          TextEditingController(text: widget.controller.searchQuery);
    }
    if (widget.focusNode != old.focusNode) {
      _focus.removeListener(_onFocusChanged);
      if (_ownsFocus) _focus.dispose();
      _ownsFocus = widget.focusNode == null;
      _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonTreeSearchBar');
      _hasFocus = _focus.hasFocus;
      _focus.addListener(_onFocusChanged);
    }
    if (widget.replaceController != old.replaceController) {
      _replace.removeListener(_onReplaceTextChanged);
      if (_ownsReplaceText) _replace.dispose();
      _ownsReplaceText = widget.replaceController == null;
      _replace = widget.replaceController ?? TextEditingController();
      _replace.addListener(_onReplaceTextChanged);
    }
    if (widget.replaceFocusNode != old.replaceFocusNode) {
      _replaceFocus.removeListener(_onReplaceFocusChanged);
      if (_ownsReplaceFocus) _replaceFocus.dispose();
      _ownsReplaceFocus = widget.replaceFocusNode == null;
      _replaceFocus =
          widget.replaceFocusNode ??
          FocusNode(debugLabel: 'JsonTreeSearchBar.replace');
      _hasReplaceFocus = _replaceFocus.hasFocus;
      _replaceFocus.addListener(_onReplaceFocusChanged);
    }
    if (!widget.enableReplace && _replaceExpanded) {
      _replaceExpanded = false;
    }
  }

  @override
  void dispose() {
    _replaceStatusTimer?.cancel();
    _replaceStatusTimer = null;
    widget.controller.removeListener(_onController);
    _focus.removeListener(_onFocusChanged);
    _replaceFocus.removeListener(_onReplaceFocusChanged);
    _replace.removeListener(_onReplaceTextChanged);
    if (_ownsText) _text.dispose();
    if (_ownsFocus) _focus.dispose();
    if (_ownsReplaceText) _replace.dispose();
    if (_ownsReplaceFocus) _replaceFocus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted && _hasFocus != _focus.hasFocus) {
      setState(() => _hasFocus = _focus.hasFocus);
    }
  }

  void _onReplaceFocusChanged() {
    if (mounted && _hasReplaceFocus != _replaceFocus.hasFocus) {
      setState(() => _hasReplaceFocus = _replaceFocus.hasFocus);
    }
  }

  void _onReplaceTextChanged() {
    if (mounted) setState(() {});
  }

  void _onController() {
    if (!_focus.hasFocus) _syncText();
  }

  void _syncText() {
    final query = widget.controller.searchQuery;
    if (_text.text == query) return;
    _text.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
  }

  JsonTreeStrings get _resolvedStrings =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  bool get _isReplaceExpanded =>
      widget.enableReplace && (widget.replaceExpanded ?? _replaceExpanded);

  void _changed(String value) {
    widget.onChanged?.call(value);
    widget.controller.searchDebounced(
      value,
      delay: widget.debounceDuration,
      options: widget.controller.searchOptions,
    );
  }

  void _clear() {
    _text.clear();
    widget.controller.clearSearch();
  }

  bool _canReplace(JsonNode node, bool isKey) {
    final gate = widget.canEdit;
    if (gate == null) return true;
    return gate(
      node,
      isKey ? JsonTreeEditAction.editKey : JsonTreeEditAction.editValue,
    );
  }

  void _setReplaceExpanded(bool value, {bool moveFocus = true}) {
    if (!widget.enableReplace) return;
    if (widget.replaceExpanded == null && value != _replaceExpanded) {
      setState(() => _replaceExpanded = value);
    }
    widget.onReplaceExpandedChanged?.call(value);
    if (!moveFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (value && _isReplaceExpanded) {
        _replaceFocus.requestFocus();
      } else if (!value) {
        _focus.requestFocus();
      }
    });
  }

  String? _replaceStatusMessage(JsonTreeReplaceResult result) {
    if (result.replacedCount == 0 && result.skippedCount == 0) return null;
    final edit = _resolvedStrings.edit;
    if (result.skippedCount > 0) {
      return edit.replacedWithSkippedAnnouncement(
        replaced: result.replacedCount,
        skipped: result.skippedCount,
      );
    }
    return edit.replacedAnnouncement(result.replacedCount);
  }

  void _showReplaceStatus(JsonTreeReplaceResult result) {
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

  void _performReplace() {
    final action = widget.onReplace;
    final result = action != null
        ? action(_replace.text, _replaceScope)
        : widget.controller.replaceCurrent(
            _replace.text,
            scope: _replaceScope,
            canReplace: _canReplace,
            validator: widget.editValidator,
          );
    _showReplaceStatus(result);
  }

  void _performReplaceAll() {
    final action = widget.onReplaceAll;
    final result = action != null
        ? action(_replace.text, _replaceScope)
        : widget.controller.replaceAll(
            _replace.text,
            scope: _replaceScope,
            canReplace: _canReplace,
            validator: widget.editValidator,
          );
    _showReplaceStatus(result);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.f3) {
      if (shift) {
        widget.controller.previousMatch();
      } else {
        widget.controller.nextMatch();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_text.text.isNotEmpty) {
        _clear();
        return KeyEventResult.handled;
      }
      if (widget.onClose != null) {
        widget.onClose!();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onReplaceKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final replaceAll =
          keyboard.isAltPressed ||
          ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
              keyboard.isShiftPressed);
      if (replaceAll) {
        _performReplaceAll();
      } else {
        _performReplace();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_replace.text.isNotEmpty) {
        _replace.clear();
        return KeyEventResult.handled;
      }
      if (_isReplaceExpanded) {
        _setReplaceExpanded(false);
        return KeyEventResult.handled;
      }
      if (widget.onClose != null) {
        widget.onClose!();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  List<Widget> _buildToggles({
    required JsonTreeController controller,
    required JsonTreeStyle style,
    required JsonTreeChromeMetrics chrome,
    required JsonTreeStrings strings,
    required Color foreground,
    required Color accent,
  }) {
    final options = controller.searchOptions;
    final buttonExtent = chrome.toggleExtent;
    final toggleStyle = TextStyle(
      fontSize: chrome.toggleFontSize,
      fontFamily: 'monospace',
    );
    final toggles = <Widget>[];

    if (widget.showOptions) {
      toggles.addAll([
        _EditorToggle(
          tooltip: strings.caseSensitive,
          selected: options.caseSensitive,
          accent: accent,
          foreground: foreground,
          size: buttonExtent,
          onPressed: () => controller.search(
            _text.text,
            options: options.copyWith(caseSensitive: !options.caseSensitive),
          ),
          child: Text('Aa', style: toggleStyle),
        ),
        _EditorToggle(
          tooltip: strings.wholeWord,
          selected: options.wholeWord,
          accent: accent,
          foreground: foreground,
          size: buttonExtent,
          onPressed: () => controller.search(
            _text.text,
            options: options.copyWith(wholeWord: !options.wholeWord),
          ),
          child: Text(
            'ab',
            style: toggleStyle.copyWith(decoration: TextDecoration.underline),
          ),
        ),
        _EditorToggle(
          tooltip: strings.regex,
          selected: options.regex,
          accent: accent,
          foreground: foreground,
          size: buttonExtent,
          onPressed: () => controller.search(
            _text.text,
            options: options.copyWith(regex: !options.regex),
          ),
          child: Text('.*', style: toggleStyle),
        ),
      ]);
    }
    if (widget.showFilterToggle) {
      toggles.add(
        _EditorToggle(
          tooltip: strings.filterToMatches,
          selected: controller.filterToMatches,
          accent: accent,
          foreground: foreground,
          size: buttonExtent,
          onPressed: () =>
              controller.filterToMatches = !controller.filterToMatches,
          child: Icon(style.icons.filter, size: chrome.toggleIconSize),
        ),
      );
    }
    return toggles;
  }

  Widget _buildMatchStatus({
    required int total,
    required int current,
    required JsonTreeChromeMetrics chrome,
    required JsonTreeStrings strings,
    required Color foreground,
    required Color errorColor,
  }) {
    final noMatches = total == 0;
    return Semantics(
      liveRegion: true,
      child: Text(
        noMatches
            ? strings.noMatches
            : strings.matchCount(current: current + 1, total: total),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: chrome.secondaryFontSize,
          fontFeatures: const [FontFeature.tabularFigures()],
          fontWeight: noMatches ? FontWeight.w600 : FontWeight.w500,
          color: noMatches ? errorColor : foreground.withValues(alpha: 0.78),
        ),
      ),
    );
  }

  List<Widget> _buildMatchNavigation({
    required JsonTreeController controller,
    required JsonTreeStyle style,
    required JsonTreeChromeMetrics chrome,
    required JsonTreeStrings strings,
    required Color foreground,
    required bool enabled,
  }) {
    final color = enabled ? foreground : foreground.withValues(alpha: 0.35);
    return [
      _CompactIconButton(
        icon: style.icons.previousMatch,
        tooltip: strings.previousMatch,
        color: color,
        iconSize: chrome.iconSize,
        size: chrome.buttonExtent,
        onPressed: enabled ? controller.previousMatch : null,
      ),
      _CompactIconButton(
        icon: style.icons.nextMatch,
        tooltip: strings.nextMatch,
        color: color,
        iconSize: chrome.iconSize,
        size: chrome.buttonExtent,
        onPressed: enabled ? controller.nextMatch : null,
      ),
    ];
  }

  /// The `[chevron] [search input]` leading cluster of the find row.
  Widget _buildReplaceToggle({
    required JsonTreeStyle style,
    required JsonTreeChromeMetrics chrome,
    required JsonTreeStrings strings,
    required Color foreground,
  }) {
    final expanded = _isReplaceExpanded;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final IconData icon;
    if (expanded) {
      icon = style.icons.expanded;
    } else if (rtl && style.icons.collapsed == Icons.chevron_right) {
      icon = Icons.chevron_left;
    } else {
      icon = style.icons.collapsed;
    }
    return _CompactIconButton(
      icon: icon,
      tooltip: strings.edit.toggleReplace,
      color: foreground.withValues(alpha: 0.8),
      iconSize: chrome.iconSize,
      size: chrome.buttonExtent,
      onPressed: () => _setReplaceExpanded(!expanded),
    );
  }

  Widget _buildReplaceScopeToggle({
    required JsonTreeStrings strings,
    required JsonTreeChromeMetrics chrome,
    required Color foreground,
    required Color accent,
  }) {
    final options = <(JsonTreeReplaceScope, String)>[
      (JsonTreeReplaceScope.all, strings.edit.replaceScopeAll),
      (JsonTreeReplaceScope.keys, strings.edit.replaceScopeKeys),
      (JsonTreeReplaceScope.valuesOnly, strings.edit.replaceScopeValues),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: foreground.withValues(alpha: 0.2)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (scope, label) in options)
              _ScopeButton(
                label: label,
                selected: _replaceScope == scope,
                onPressed: () {
                  setState(() => _replaceScope = scope);
                  _replaceFocus.requestFocus();
                },
                accent: accent,
                foreground: foreground,
                fontSize: chrome.toggleFontSize,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplaceRow({
    required bool isNarrow,
    required JsonTreeStyle style,
    required JsonTreeChromeMetrics chrome,
    required JsonTreeStrings strings,
    required Color foreground,
    required Color accent,
    required Color surface,
    required bool canReplace,
    required bool canReplaceAll,
  }) {
    final clearIconSize = (chrome.clearButtonExtent * 0.65)
        .clamp(13.0, 18.0)
        .toDouble();
    final replaceBox = DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(
          math.min(style.metrics.borderRadius, 6),
        ),
        border: Border.all(
          color: _hasReplaceFocus ? accent : foreground.withValues(alpha: 0.24),
          width: _hasReplaceFocus ? 1.4 : 1,
        ),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: (style.metrics.horizontalPadding + 4).clamp(6.0, 12.0),
          end: 4,
          top: chrome.searchBoxInnerVerticalPadding,
          bottom: chrome.searchBoxInnerVerticalPadding,
        ),
        child: Row(
          children: [
            Icon(
              style.icons.replace,
              size: chrome.toggleIconSize,
              color: foreground.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Focus(
                onKeyEvent: _onReplaceKey,
                child: TextField(
                  key: const ValueKey('jsonTreeReplaceField'),
                  controller: _replace,
                  focusNode: _replaceFocus,
                  cursorColor: accent,
                  onSubmitted: (_) => _performReplace(),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText:
                        widget.replaceHintText ?? strings.edit.replaceHint,
                    hintStyle: TextStyle(
                      color: foreground.withValues(alpha: 0.52),
                    ),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: chrome.searchInputVerticalPadding,
                    ),
                  ),
                  style: style.bracketTextStyle.copyWith(
                    color: foreground,
                    fontSize: style.metrics.fontSize.clamp(12.0, 15.5),
                  ),
                  textInputAction: TextInputAction.done,
                ),
              ),
            ),
            if (_replace.text.isNotEmpty)
              _CompactIconButton(
                icon: style.icons.clearSearch,
                tooltip: strings.clearSearch,
                color: foreground.withValues(alpha: 0.78),
                iconSize: clearIconSize,
                size: chrome.clearButtonExtent,
                onPressed: () {
                  _replace.clear();
                  _replaceFocus.requestFocus();
                },
              ),
          ],
        ),
      ),
    );

    final scopeToggle = _buildReplaceScopeToggle(
      strings: strings,
      chrome: chrome,
      foreground: foreground,
      accent: accent,
    );
    const defaultIcons = JsonTreeIcons();
    final replaceColor = canReplace
        ? foreground
        : foreground.withValues(alpha: 0.35);
    final replaceAllColor = canReplaceAll
        ? foreground
        : foreground.withValues(alpha: 0.35);
    final replaceButton = _CompactIconButton(
      icon: style.icons.replace,
      iconWidget: style.icons.replace == defaultIcons.replace
          ? _ReplaceGlyph(
              size: chrome.iconSize,
              color: replaceColor,
              all: false,
            )
          : null,
      tooltip: strings.edit.replace,
      color: replaceColor,
      iconSize: chrome.iconSize,
      size: chrome.buttonExtent,
      onPressed: canReplace ? _performReplace : null,
    );
    final replaceAllButton = _CompactIconButton(
      icon: style.icons.replaceAll,
      iconWidget: style.icons.replaceAll == defaultIcons.replaceAll
          ? _ReplaceGlyph(
              size: chrome.iconSize,
              color: replaceAllColor,
              all: true,
            )
          : null,
      tooltip: strings.edit.replaceAll,
      color: replaceAllColor,
      iconSize: chrome.iconSize,
      size: chrome.buttonExtent,
      onPressed: canReplaceAll ? _performReplaceAll : null,
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          replaceBox,
          const SizedBox(height: 4),
          Row(
            children: [
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: scopeToggle,
                ),
              ),
              const Spacer(),
              replaceButton,
              replaceAllButton,
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(width: chrome.buttonExtent),
        Expanded(child: replaceBox),
        const SizedBox(width: 4),
        scopeToggle,
        const SizedBox(width: 2),
        replaceButton,
        replaceAllButton,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final chrome = JsonTreeChromeMetrics.from(style.metrics);
    final strings =
        widget.strings ??
        Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
        JsonTreeStrings.defaults;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < widget.narrowLayoutBreakpoint;
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final total = controller.visibleMatchCount;
            final current = controller.currentMatchIndex;
            final paletteBg = style.palette.background;
            final surface = paletteBg != null && paletteBg.a > 0
                ? paletteBg
                : Theme.of(context).colorScheme.surface;
            final foreground =
                style.palette.foreground ?? style.palette.bracket;
            final dark = relativeLuminance(surface) < 0.2;
            final stripBackground = Color.alphaBlend(
              foreground.withValues(alpha: dark ? 0.05 : 0.03),
              surface,
            );
            final accent = style.palette.focusRing;
            final hasText = _text.text.isNotEmpty;
            final hasToggles = widget.showOptions || widget.showFilterToggle;
            final showInlineResults =
                !isNarrow &&
                controller.hasSearchQuery &&
                widget.showResultCount;
            final showInlineNav =
                !isNarrow &&
                controller.hasSearchQuery &&
                widget.showMatchNavigation;
            final showCompactSecondary =
                isNarrow &&
                (hasToggles ||
                    (controller.hasSearchQuery &&
                        (widget.showResultCount ||
                            widget.showMatchNavigation)));
            final replaceExpanded = _isReplaceExpanded;
            final canReplace =
                replaceExpanded &&
                controller.canReplaceCurrent(
                  replacement: _replace.text,
                  scope: _replaceScope,
                  canReplace: _canReplace,
                );
            final canReplaceAll =
                replaceExpanded &&
                controller.hasReplaceableMatches(
                  replacement: _replace.text,
                  scope: _replaceScope,
                  canReplace: _canReplace,
                );

            final toggles = hasToggles
                ? _buildToggles(
                    controller: controller,
                    style: style,
                    chrome: chrome,
                    strings: strings,
                    foreground: foreground,
                    accent: accent,
                  )
                : const <Widget>[];
            final clearIconSize = (chrome.clearButtonExtent * 0.65)
                .clamp(13.0, 18.0)
                .toDouble();

            final inputBox = DecoratedBox(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(
                  math.min(style.metrics.borderRadius, 6),
                ),
                border: Border.all(
                  color: controller.searchError != null
                      ? errorColor
                      : _hasFocus
                      ? accent
                      : foreground.withValues(alpha: 0.24),
                  width: _hasFocus || controller.searchError != null ? 1.4 : 1,
                ),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: (style.metrics.horizontalPadding + 4).clamp(6.0, 12.0),
                  end: 4,
                  top: chrome.searchBoxInnerVerticalPadding,
                  bottom: chrome.searchBoxInnerVerticalPadding,
                ),
                child: Row(
                  children: [
                    Icon(
                      style.icons.search,
                      size: chrome.toggleIconSize,
                      color: foreground.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Focus(
                        onKeyEvent: _onKey,
                        child: TextField(
                          key: const ValueKey('jsonTreeSearchField'),
                          controller: _text,
                          focusNode: _focus,
                          cursorColor: accent,
                          onChanged: _changed,
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: widget.hintText ?? strings.searchHint,
                            hintStyle:
                                widget.hintStyle ??
                                TextStyle(
                                  color: foreground.withValues(alpha: 0.52),
                                ),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              vertical: chrome.searchInputVerticalPadding,
                            ),
                          ),
                          style: style.bracketTextStyle.copyWith(
                            color: foreground,
                            fontSize: style.metrics.fontSize.clamp(12.0, 15.5),
                          ),
                          textInputAction: TextInputAction.search,
                        ),
                      ),
                    ),
                    if (hasText)
                      _CompactIconButton(
                        icon: style.icons.clearSearch,
                        tooltip: strings.clearSearch,
                        color: foreground.withValues(alpha: 0.78),
                        iconSize: clearIconSize,
                        size: chrome.clearButtonExtent,
                        onPressed: _clear,
                      ),
                    if (!isNarrow && toggles.isNotEmpty) ...[
                      const SizedBox(width: 2),
                      for (var i = 0; i < toggles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        toggles[i],
                      ],
                    ],
                  ],
                ),
              ),
            );

            return DecoratedBox(
              decoration: BoxDecoration(
                color: stripBackground,
                border: Border(
                  bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
                ),
              ),
              child: Padding(
                padding: widget.padding ?? chrome.barPadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (widget.enableReplace)
                          _buildReplaceToggle(
                            style: style,
                            chrome: chrome,
                            strings: strings,
                            foreground: foreground,
                          ),
                        Expanded(child: inputBox),
                        if (showInlineResults) ...[
                          const SizedBox(width: 10),
                          _buildMatchStatus(
                            total: total,
                            current: current,
                            chrome: chrome,
                            strings: strings,
                            foreground: foreground,
                            errorColor: errorColor,
                          ),
                        ],
                        if (showInlineNav) ...[
                          const SizedBox(width: 4),
                          ..._buildMatchNavigation(
                            controller: controller,
                            style: style,
                            chrome: chrome,
                            strings: strings,
                            foreground: foreground,
                            enabled: total > 0,
                          ),
                        ],
                        if (widget.trailing.isNotEmpty) ...[
                          const SizedBox(width: 2),
                          ...widget.trailing,
                        ],
                        if (widget.onClose != null) ...[
                          const SizedBox(width: 2),
                          _CompactIconButton(
                            icon: style.icons.closeSearch,
                            tooltip: strings.closeSearch,
                            color: foreground.withValues(alpha: 0.8),
                            iconSize: chrome.iconSize,
                            size: chrome.buttonExtent,
                            onPressed: widget.onClose,
                          ),
                        ],
                      ],
                    ),
                    if (replaceExpanded)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: (style.metrics.verticalPadding * 0.5 + 3).clamp(
                            3.0,
                            7.0,
                          ),
                        ),
                        child: _buildReplaceRow(
                          isNarrow: isNarrow,
                          style: style,
                          chrome: chrome,
                          strings: strings,
                          foreground: foreground,
                          accent: accent,
                          surface: surface,
                          canReplace: canReplace,
                          canReplaceAll: canReplaceAll,
                        ),
                      ),
                    if (_replaceStatus != null)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: 4,
                          start: isNarrow ? 0 : chrome.buttonExtent,
                        ),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _replaceStatus!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: chrome.secondaryFontSize,
                              color: foreground.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                      ),
                    if (showCompactSecondary)
                      Padding(
                        padding: EdgeInsets.only(
                          top: (style.metrics.verticalPadding * 0.5 + 3).clamp(
                            3.0,
                            7.0,
                          ),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (toggles.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < toggles.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 3),
                                    toggles[i],
                                  ],
                                ],
                              ),
                            if (controller.hasSearchQuery &&
                                (widget.showResultCount ||
                                    widget.showMatchNavigation))
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.showResultCount)
                                    Flexible(
                                      child: _buildMatchStatus(
                                        total: total,
                                        current: current,
                                        chrome: chrome,
                                        strings: strings,
                                        foreground: foreground,
                                        errorColor: errorColor,
                                      ),
                                    ),
                                  if (widget.showMatchNavigation) ...[
                                    const SizedBox(width: 4),
                                    ..._buildMatchNavigation(
                                      controller: controller,
                                      style: style,
                                      chrome: chrome,
                                      strings: strings,
                                      foreground: foreground,
                                      enabled: total > 0,
                                    ),
                                  ],
                                ],
                              ),
                          ],
                        ),
                      ),
                    if (controller.searchError != null)
                      Semantics(
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            '${strings.searchError}: ${controller.searchError}',
                            style: TextStyle(
                              fontSize: chrome.secondaryFontSize,
                              color: errorColor,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _EditorToggle extends StatelessWidget {
  const _EditorToggle({
    required this.tooltip,
    required this.selected,
    required this.accent,
    required this.foreground,
    required this.size,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final bool selected;
  final Color accent;
  final Color foreground;
  final double size;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? foreground : foreground.withValues(alpha: 0.72);
    return Semantics(
      button: true,
      toggled: selected,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.2) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(
              color: selected
                  ? accent.withValues(alpha: 0.75)
                  : Colors.transparent,
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(4),
            hoverColor: foreground.withValues(alpha: 0.08),
            child: SizedBox(
              width: size + 2,
              height: size - 1,
              child: Center(
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: fg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    height: 1,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: fg),
                    child: ExcludeSemantics(child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScopeButton extends StatelessWidget {
  const _ScopeButton({
    required this.label,
    required this.selected,
    required this.onPressed,
    required this.accent,
    required this.foreground,
    required this.fontSize,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final Color accent;
  final Color foreground;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = selected ? foreground : foreground.withValues(alpha: 0.7);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: fontSize,
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    required this.icon,
    this.iconWidget,
    required this.tooltip,
    required this.color,
    required this.iconSize,
    required this.size,
    required this.onPressed,
  });

  final IconData icon;
  final Widget? iconWidget;
  final String tooltip;
  final Color color;
  final double iconSize;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: iconWidget ?? Icon(icon, size: iconSize, color: color),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      style: ButtonStyle(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      constraints: BoxConstraints.tightFor(width: size, height: size),
      onPressed: onPressed,
    );
  }
}

/// Zed-inspired compact glyph for Replace (`R` + curved arrow) and Replace All
/// (`R` + asterisk).
class _ReplaceGlyph extends StatelessWidget {
  const _ReplaceGlyph({
    required this.size,
    required this.color,
    required this.all,
  });

  final double size;
  final Color color;
  final bool all;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: Text(
              'R',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: size * 0.62,
                fontWeight: FontWeight.w700,
                height: 1.0,
                color: color,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: _ReplaceGlyphBadgePainter(color: color, all: all),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReplaceGlyphBadgePainter extends CustomPainter {
  const _ReplaceGlyphBadgePainter({required this.color, required this.all});

  final Color color;
  final bool all;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = (w * 0.095).clamp(1.2, 1.8);

    if (all) {
      final center = Offset(w * 0.72, h * 0.72);
      final r = w * 0.23;
      final diag = r * 0.72;
      canvas
        ..drawLine(
          Offset(center.dx - r, center.dy),
          Offset(center.dx + r, center.dy),
          paint,
        )
        ..drawLine(
          Offset(center.dx, center.dy - r),
          Offset(center.dx, center.dy + r),
          paint,
        )
        ..drawLine(
          Offset(center.dx - diag, center.dy - diag),
          Offset(center.dx + diag, center.dy + diag),
          paint,
        )
        ..drawLine(
          Offset(center.dx + diag, center.dy - diag),
          Offset(center.dx - diag, center.dy + diag),
          paint,
        );
    } else {
      final path = Path()
        ..moveTo(w * 0.48, h * 0.48)
        ..quadraticBezierTo(w * 0.74, h * 0.48, w * 0.74, h * 0.86);
      canvas.drawPath(path, paint);
      final head = Path()
        ..moveTo(w * 0.56, h * 0.70)
        ..lineTo(w * 0.74, h * 0.88)
        ..lineTo(w * 0.92, h * 0.70);
      canvas.drawPath(head, paint);
    }
  }

  @override
  bool shouldRepaint(_ReplaceGlyphBadgePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.all != all;
}
