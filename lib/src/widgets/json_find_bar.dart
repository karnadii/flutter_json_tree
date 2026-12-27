import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json_search_options.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_chrome_measure.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_glyphs.dart';

/// Runs a replace action from a [JsonFindBar].
///
/// Receives the replacement text and returns how many matches were replaced
/// (zero when nothing changed), which the bar announces.
typedef JsonFindReplaceAction = int Function(String replacement);

/// Mode-independent Find panel shared by the Tree, Code, and Table panes.
///
/// Renders the same look as the tree search bar — mode toggles (`Aa`,
/// whole word, `.*`), a live match counter, previous/next navigation, and
/// an optional replace row — but talks to its host through plain values
/// and callbacks instead of a tree session, so searching one pane can
/// never disturb another pane's search state. Keyboard: `Enter` /
/// `Shift+Enter` or `F3` / `Shift+F3` in the Find field move between
/// matches; `Escape` clears a non-empty query, then closes the panel.
/// In the replace field `Enter` replaces the current match and
/// `Ctrl`/`Cmd`+`Shift`+`Enter` (or `Alt`+`Enter`) replaces all.
class JsonFindBar extends StatefulWidget {
  /// Creates a Find panel.
  const JsonFindBar({
    super.key,
    required this.query,
    required this.options,
    required this.error,
    required this.totalMatches,
    required this.currentMatchIndex,
    required this.onQueryChanged,
    required this.onOptionsChanged,
    required this.onPreviousMatch,
    required this.onNextMatch,
    this.onClose,
    this.enableReplace = false,
    this.replaceExpanded,
    this.onReplaceExpandedChanged,
    this.onReplace,
    this.onReplaceAll,
    this.onPreviewReplace,
    this.canReplace = false,
    this.canReplaceAll = false,
    this.hintText,
    this.hintStyle,
    this.replaceHintText,
    this.statusMessage,
    this.scope,
    this.filterToMatches,
    this.onFilterToMatchesChanged,
    this.showMatchCount = true,
    this.showMatchNavigation = true,
    this.showOptions = true,
    this.padding,
    this.trailing = const [],
    this.style,
    this.strings,
    this.textController,
    this.focusNode,
    this.replaceController,
    this.replaceFocusNode,
    this.narrowLayoutBreakpoint = 500,
  });

  /// Current query text.
  final String query;

  /// Current matching options.
  final JsonSearchOptions options;

  /// Invalid-pattern message, or `null`.
  final String? error;

  /// Total number of matches.
  final int totalMatches;

  /// Index of the active match, or `-1`.
  final int currentMatchIndex;

  /// Called whenever the query text changes.
  final ValueChanged<String> onQueryChanged;

  /// Called when a mode toggle changes.
  final ValueChanged<JsonSearchOptions> onOptionsChanged;

  /// Moves to the previous match.
  final VoidCallback onPreviousMatch;

  /// Moves to the next match.
  final VoidCallback onNextMatch;

  /// Closes the panel (close button, or `Escape` on an empty query).
  ///
  /// When `null`, no close button is shown and `Escape` on an empty query
  /// is ignored so an ancestor can handle it.
  final VoidCallback? onClose;

  /// Whether the replace row can be revealed.
  final bool enableReplace;

  /// Controls the replace row; `null` lets the bar manage it.
  final bool? replaceExpanded;

  /// Called when the replace row is shown or hidden.
  final ValueChanged<bool>? onReplaceExpandedChanged;

  /// Replaces the current match; returns the replaced count.
  final JsonFindReplaceAction? onReplace;

  /// Replaces every match; returns the replaced count.
  final JsonFindReplaceAction? onReplaceAll;

  /// Shows what replacing every match with the given text would change.
  ///
  /// When `null`, the bar has no preview button.
  final ValueChanged<String>? onPreviewReplace;

  /// Whether replacing the current match is available right now.
  final bool canReplace;

  /// Whether replacing all matches is available right now.
  final bool canReplaceAll;

  /// Hint for the Find field.
  final String? hintText;

  /// Style override for the Find field hint.
  final TextStyle? hintStyle;

  /// Scope selector shown after the field (Tree replace scope, Table
  /// column scope), or `null` to hide the slot.
  final Widget? scope;

  /// Filter-to-matches state, or `null` to hide the filter toggle.
  final bool? filterToMatches;

  /// Called when the filter toggle changes.
  final ValueChanged<bool>? onFilterToMatchesChanged;

  /// Whether the `n of m` match counter is shown.
  final bool showMatchCount;

  /// Whether previous/next match buttons are shown.
  final bool showMatchNavigation;

  /// Whether the mode toggles (`Aa`, whole word, `.*`) inside the field
  /// are shown.
  final bool showOptions;

  /// Padding around the bar content; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Hint for the replace field.
  final String? replaceHintText;

  /// Host status shown in the live region (for example the cell a table
  /// replace was rejected in), taking precedence over replace feedback.
  final String? statusMessage;

  /// Extra widgets before the close button (for example a scope picker).
  final List<Widget> trailing;

  /// Visual style; resolves via [JsonEditorTheme] when omitted.
  final JsonEditorStyle? style;

  /// Localized labels.
  final JsonEditorStrings? strings;

  /// Optional external query controller.
  final TextEditingController? textController;

  /// Optional external Find-field focus node.
  final FocusNode? focusNode;

  /// Optional external replace controller.
  final TextEditingController? replaceController;

  /// Optional external replace-field focus node.
  final FocusNode? replaceFocusNode;

  /// Width below which the bar switches to its narrow layout.
  final double narrowLayoutBreakpoint;

  @override
  State<JsonFindBar> createState() => _JsonFindBarState();
}

class _JsonFindBarState extends State<JsonFindBar> {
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
  bool _hasReplaceText = false;
  bool _replaceExpanded = false;

  /// The query this bar last sent, to tell a search started elsewhere (such
  /// as `session.search`) from the echo of its own.
  late String _sentQuery = widget.query;

  JsonEditorStrings get _resolvedStrings =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  bool get _isReplaceExpanded =>
      widget.enableReplace && (widget.replaceExpanded ?? _replaceExpanded);

  @override
  void initState() {
    super.initState();
    _ownsText = widget.textController == null;
    _text = widget.textController ?? TextEditingController(text: widget.query);
    if (_text.text != widget.query) _showQuery();
    _ownsFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonFindBar');
    _hasFocus = _focus.hasFocus;
    _focus.addListener(_onFocusChanged);
    _ownsReplaceText = widget.replaceController == null;
    _replace = widget.replaceController ?? TextEditingController();
    _hasReplaceText = _replace.text.isNotEmpty;
    _replace.addListener(_onReplaceTextChanged);
    _ownsReplaceFocus = widget.replaceFocusNode == null;
    _replaceFocus =
        widget.replaceFocusNode ?? FocusNode(debugLabel: 'JsonFindBar.replace');
    _hasReplaceFocus = _replaceFocus.hasFocus;
    _replaceFocus.addListener(_onReplaceFocusChanged);
    _replaceExpanded =
        widget.enableReplace && (widget.replaceExpanded ?? false);
  }

  @override
  void didUpdateWidget(covariant JsonFindBar old) {
    super.didUpdateWidget(old);
    if (widget.textController != old.textController) {
      if (_ownsText) _text.dispose();
      _ownsText = widget.textController == null;
      _text =
          widget.textController ?? TextEditingController(text: widget.query);
    }
    if (widget.focusNode != old.focusNode) {
      _focus.removeListener(_onFocusChanged);
      if (_ownsFocus) _focus.dispose();
      _ownsFocus = widget.focusNode == null;
      _focus = widget.focusNode ?? FocusNode(debugLabel: 'JsonFindBar');
      _hasFocus = _focus.hasFocus;
      _focus.addListener(_onFocusChanged);
    }
    if (widget.replaceController != old.replaceController) {
      _replace.removeListener(_onReplaceTextChanged);
      if (_ownsReplaceText) _replace.dispose();
      _ownsReplaceText = widget.replaceController == null;
      _replace = widget.replaceController ?? TextEditingController();
      _hasReplaceText = _replace.text.isNotEmpty;
      _replace.addListener(_onReplaceTextChanged);
    }
    if (widget.replaceFocusNode != old.replaceFocusNode) {
      _replaceFocus.removeListener(_onReplaceFocusChanged);
      if (_ownsReplaceFocus) _replaceFocus.dispose();
      _ownsReplaceFocus = widget.replaceFocusNode == null;
      _replaceFocus =
          widget.replaceFocusNode ??
          FocusNode(debugLabel: 'JsonFindBar.replace');
      _hasReplaceFocus = _replaceFocus.hasFocus;
      _replaceFocus.addListener(_onReplaceFocusChanged);
    }
    if (!widget.enableReplace && _replaceExpanded) {
      _replaceExpanded = false;
    }
    final startedElsewhere =
        widget.query != old.query && widget.query != _sentQuery;
    if (_text.text != widget.query && (!_focus.hasFocus || startedElsewhere)) {
      _showQuery();
    }
  }

  void _showQuery() {
    _sentQuery = widget.query;
    _text.value = TextEditingValue(
      text: widget.query,
      selection: TextSelection.collapsed(offset: widget.query.length),
    );
  }

  void _sendQuery(String query) {
    _sentQuery = query;
    widget.onQueryChanged(query);
  }

  @override
  void dispose() {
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
    final hasText = _replace.text.isNotEmpty;
    if (mounted && hasText != _hasReplaceText) {
      setState(() => _hasReplaceText = hasText);
    }
  }

  void _clear() {
    _text.clear();
    _sendQuery('');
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

  void _performReplace() {
    widget.onReplace?.call(_replace.text);
  }

  void _performReplaceAll() {
    widget.onReplaceAll?.call(_replace.text);
  }

  /// Lets a tap beside the text of [field] focus it too.
  static Widget _wholeFieldFocuses(FocusNode focus, Widget field) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: focus.requestFocus,
        child: field,
      );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    // `Ctrl`/`Cmd`+`Enter` confirms the window or draft around the bar.
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.f3) {
      if (keyboard.isShiftPressed) {
        widget.onPreviousMatch();
      } else {
        widget.onNextMatch();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_text.text.isNotEmpty) {
        _clear();
        return KeyEventResult.handled;
      }
      if (widget.onClose == null) return KeyEventResult.ignored;
      widget.onClose!();
      return KeyEventResult.handled;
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
      if (widget.onClose == null) return KeyEventResult.ignored;
      widget.onClose!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final barSize = JsonEditorButtonSize.forBar(context, style: style);
    final barHeight = barSize.metrics.height;
    final touch = barSize.metrics.tapInset > 0;
    // Controls inside the input box are smaller than the bar's.
    final fieldSize = barSize.stepDown(touch ? 1 : 2);
    final buttonExtent = barSize.metrics.tapExtent;
    final iconGap = barSize.metrics.iconGap;
    final strings = _resolvedStrings;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;

    return LayoutBuilder(
      builder: (context, constraints) {
        final paletteBg = style.palette.background;
        final surface = paletteBg != null && paletteBg.a > 0
            ? paletteBg
            : Theme.of(context).colorScheme.surface;
        final foreground = style.palette.foreground ?? style.palette.bracket;
        final dark = relativeLuminance(surface) < 0.2;
        final stripBackground = Color.alphaBlend(
          foreground.withValues(alpha: dark ? 0.05 : 0.03),
          surface,
        );
        final accent = style.palette.focusRing;
        final hasQuery = widget.query.isNotEmpty;
        final total = widget.totalMatches;
        final current = widget.currentMatchIndex;
        // Narrow when below the breakpoint or when the measured wide row
        // (field minimum plus scope, counter, navigation, filter, and
        // close) would not fit.
        // One field width for the find and replace fields, so both line up.
        // Reserve space for the right-side controls (including steady room for
        // the match counter so the field width does not jump as results appear),
        // then let the find and replace fields share the remaining width up to
        // a comfortable maximum.
        final textDirection = Directionality.of(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final barPadding = (widget.padding ?? chrome.barPadding).resolve(
          textDirection,
        );
        final counterText = !hasQuery
            ? ''
            : total == 0
            ? strings.noMatches
            : strings.matchCount(current: current + 1, total: total);
        double counterWidth(String text) => measureChromeTextWidth(
          text,
          TextStyle(
            fontSize: chrome.secondaryFontSize,
            fontWeight: FontWeight.w600,
          ),
          textDirection,
          textScaler,
        );
        final measuredCounter = widget.showMatchCount
            ? counterWidth(counterText)
            : 0.0;
        var controlsWidth = barPadding.horizontal + 16.0;
        if (widget.onClose != null) controlsWidth += buttonExtent + 8;
        if (widget.scope != null) controlsWidth += 204;
        if (widget.showMatchCount && hasQuery) {
          controlsWidth += math.min(160.0, measuredCounter) + 16;
        }
        if (widget.showMatchNavigation) controlsWidth += buttonExtent * 2 + 8;
        if (widget.filterToMatches != null) controlsWidth += buttonExtent + 4;
        if (widget.enableReplace) controlsWidth += buttonExtent + 4;
        if (widget.trailing.isNotEmpty) controlsWidth += 160;
        if (_isReplaceExpanded) {
          final replaceControls =
              barPadding.horizontal + 8 + buttonExtent * 2 + 4;
          controlsWidth = math.max(controlsWidth, replaceControls);
        }
        final minFieldWidth = widget.showOptions ? 300.0 : 220.0;
        final isNarrow =
            constraints.maxWidth < widget.narrowLayoutBreakpoint ||
            constraints.maxWidth < controlsWidth + minFieldWidth;
        final pinCloseToEdge = constraints.maxWidth > 840.0;
        final showCounter = widget.showMatchCount && hasQuery;
        // On a narrow bar the counter moves into the field when the row below
        // would break in two with it. Room for a few digits more keeps it in
        // place while moving through the matches.
        final innerWidth = constraints.maxWidth - barPadding.horizontal;
        final toggleSize = isNarrow && touch ? barSize : fieldSize;
        final counterReserve = !showCounter
            ? 0.0
            : math.max(
                measuredCounter,
                counterWidth(strings.matchCount(current: 99, total: 999)),
              );
        final optionsWidth =
            (widget.showOptions
                ? toggleSize.metrics.tapExtent * 3 +
                      toggleSize.metrics.iconGap * 2
                : 0) +
            (widget.scope != null ? 204 : 0) +
            (widget.showMatchNavigation ? buttonExtent * 2 + iconGap : 0) +
            (widget.filterToMatches != null ? buttonExtent + iconGap : 0) +
            8;
        final fieldText =
            innerWidth -
            (widget.onClose != null ? buttonExtent + 8 : 0) -
            (widget.enableReplace ? buttonExtent + 8 : 0) -
            fieldSize.metrics.tapExtent -
            48;
        final counterInField =
            isNarrow &&
            showCounter &&
            optionsWidth + counterReserve + 4 > innerWidth &&
            fieldText - counterReserve >= 90;

        Widget toggle({
          required String tooltip,
          required bool selected,
          required VoidCallback onPressed,
          required String label,
          bool underline = false,
        }) {
          return JsonEditorIconButton(
            glyph: (color, size) => SizedBox.square(
              dimension: size,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ExcludeSemantics(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontFamily: style.metrics.fontFamily,
                        fontFamilyFallback: style.metrics.fontFamilyFallback,
                        fontSize: size * 0.85,
                        fontWeight: FontWeight.w600,
                        height: 1.0,
                        color: color,
                        decoration: underline ? TextDecoration.underline : null,
                        decorationColor: color,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            tooltip: tooltip,
            selected: selected,
            onPressed: onPressed,
            size: toggleSize,
            style: style,
          );
        }

        final allToggles = <Widget>[
          toggle(
            tooltip: strings.caseSensitive,
            selected: widget.options.caseSensitive,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(
                caseSensitive: !widget.options.caseSensitive,
              ),
            ),
            label: 'Aa',
          ),
          toggle(
            tooltip: strings.wholeWord,
            selected: widget.options.wholeWord,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(wholeWord: !widget.options.wholeWord),
            ),
            label: 'ab',
            underline: true,
          ),
          toggle(
            tooltip: strings.regex,
            selected: widget.options.regex,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(regex: !widget.options.regex),
            ),
            label: '.*',
          ),
        ];
        final toggles = widget.showOptions ? allToggles : const <Widget>[];

        final counter = Semantics(
          liveRegion: true,
          child: Text(
            !hasQuery
                ? ''
                : total == 0
                ? strings.noMatches
                : strings.matchCount(current: current + 1, total: total),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: chrome.secondaryFontSize,
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: total == 0 && hasQuery
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: total == 0 && hasQuery
                  ? errorColor
                  : foreground.withValues(alpha: 0.78),
            ),
          ),
        );

        Widget navButton(
          IconData icon,
          String tooltip,
          VoidCallback? onPressed,
        ) => JsonEditorIconButton(
          icon: icon,
          tooltip: tooltip,
          size: barSize,
          onPressed: onPressed,
          style: style,
        );

        final nav = <Widget>[
          navButton(
            style.icons.previousMatch,
            strings.previousMatch,
            total > 0 ? widget.onPreviousMatch : null,
          ),
          navButton(
            style.icons.nextMatch,
            strings.nextMatch,
            total > 0 ? widget.onNextMatch : null,
          ),
        ];

        final inputBox = _wholeFieldFocuses(
          _focus,
          SizedBox(
            height: barHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(
                  math.min(style.metrics.borderRadius, 6),
                ),
                border: Border.all(
                  color: widget.error != null
                      ? errorColor
                      : _hasFocus
                      ? accent
                      : foreground.withValues(alpha: 0.24),
                  width: _hasFocus || widget.error != null ? 1.4 : 1,
                ),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: (style.metrics.horizontalPadding + 4).clamp(6.0, 12.0),
                  end: 4,
                  top: 0,
                  bottom: 0,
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
                          key: const ValueKey('jsonFindField'),
                          controller: _text,
                          focusNode: _focus,
                          cursorColor: accent,
                          onChanged: _sendQuery,
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: widget.hintText ?? strings.searchHint,
                            hintStyle:
                                widget.hintStyle ??
                                TextStyle(
                                  color: foreground.withValues(alpha: 0.66),
                                ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          style: style.bracketTextStyle.copyWith(
                            color: foreground,
                            fontSize: style.metrics.fontSize.clamp(12.0, 15.5),
                          ),
                          textInputAction: TextInputAction.search,
                        ),
                      ),
                    ),
                    if (counterInField) ...[
                      const SizedBox(width: 6),
                      counter,
                      const SizedBox(width: 2),
                    ],
                    if (_text.text.isNotEmpty)
                      JsonEditorIconButton(
                        icon: style.icons.clearSearch,
                        tooltip: strings.clearSearch,
                        size: fieldSize,
                        onPressed: _clear,
                        style: style,
                      ),
                    if (!isNarrow) ...[
                      const SizedBox(width: 2),
                      for (var i = 0; i < toggles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        toggles[i],
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );

        Widget buildReplaceField() => _wholeFieldFocuses(
          _replaceFocus,
          SizedBox(
            height: barHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(
                  math.min(style.metrics.borderRadius, 6),
                ),
                border: Border.all(
                  color: _hasReplaceFocus
                      ? accent
                      : foreground.withValues(alpha: 0.24),
                  width: _hasReplaceFocus ? 1.4 : 1,
                ),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: (style.metrics.horizontalPadding + 4).clamp(6.0, 12.0),
                  end: 4,
                  top: 0,
                  bottom: 0,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.subdirectory_arrow_right_rounded,
                      size: chrome.toggleIconSize,
                      color: foreground.withValues(alpha: 0.66),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Focus(
                        onKeyEvent: _onReplaceKey,
                        child: TextField(
                          key: const ValueKey('jsonFindReplaceField'),
                          controller: _replace,
                          focusNode: _replaceFocus,
                          cursorColor: accent,
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText:
                                widget.replaceHintText ??
                                strings.edit.replaceHint,
                            hintStyle: TextStyle(
                              color: foreground.withValues(alpha: 0.66),
                            ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          style: style.bracketTextStyle.copyWith(
                            color: foreground,
                            fontSize: style.metrics.fontSize.clamp(12.0, 15.5),
                          ),
                          textInputAction: TextInputAction.done,
                        ),
                      ),
                    ),
                    if (_hasReplaceText)
                      JsonEditorIconButton(
                        icon: style.icons.clearSearch,
                        tooltip: strings.clearSearch,
                        size: fieldSize,
                        onPressed: _replace.clear,
                        style: style,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        Widget buildReplaceActions() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            JsonEditorIconButton(
              glyph: jsonEditorReplaceGlyph,
              tooltip: strings.edit.replace,
              size: barSize,
              onPressed: widget.canReplace ? _performReplace : null,
              style: style,
            ),
            SizedBox(width: iconGap),
            JsonEditorIconButton(
              glyph: jsonEditorReplaceAllGlyph,
              tooltip: strings.edit.replaceAll,
              size: barSize,
              onPressed: widget.canReplaceAll ? _performReplaceAll : null,
              style: style,
            ),
            if (widget.onPreviewReplace case final preview?) ...[
              SizedBox(width: iconGap),
              JsonEditorIconButton(
                key: const ValueKey('jsonFindPreviewReplace'),
                icon: style.icons.previewReplace,
                tooltip: strings.edit.previewReplace,
                size: barSize,
                onPressed: widget.totalMatches > 0
                    ? () => preview(_replace.text)
                    : null,
                style: style,
              ),
            ],
          ],
        );

        Widget narrowReplaceRow() => Row(
          children: [
            Expanded(child: buildReplaceField()),
            SizedBox(width: iconGap * 2),
            buildReplaceActions(),
          ],
        );

        final replaceToggle = widget.enableReplace
            ? JsonEditorIconButton(
                glyph: jsonEditorReplaceToggleGlyph,
                tooltip: strings.edit.toggleReplace,
                size: barSize,
                selected: _isReplaceExpanded,
                onPressed: () => _setReplaceExpanded(!_isReplaceExpanded),
                style: style,
              )
            : null;
        final closeButton = widget.onClose == null
            ? null
            : JsonEditorIconButton(
                icon: style.icons.closeSearch,
                tooltip: strings.closeSearch,
                size: barSize,
                onPressed: widget.onClose,
                style: style,
              );
        final filterButton = widget.filterToMatches == null
            ? null
            : JsonEditorIconButton(
                icon: style.icons.filter,
                tooltip: strings.filterToMatches,
                selected: widget.filterToMatches!,
                size: barSize,
                onPressed: widget.onFilterToMatchesChanged == null
                    ? null
                    : () => widget.onFilterToMatchesChanged!(
                        !widget.filterToMatches!,
                      ),
                style: style,
              );
        final replaceGap = touch
            ? 0.0
            : (style.metrics.verticalPadding * 0.5 + 3).clamp(3.0, 7.0);
        final status = widget.statusMessage;
        final closeAtEdge = closeButton != null || filterButton != null;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: stripBackground,
            border: Border(
              bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
            ),
          ),
          child: Padding(
            padding: barSize.metrics.barPadding(
              barPadding,
              left: closeAtEdge && textDirection == TextDirection.rtl,
              right: closeAtEdge && textDirection == TextDirection.ltr,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isNarrow) ...[
                  Row(
                    children: [
                      Expanded(child: inputBox),
                      if (replaceToggle != null) ...[
                        SizedBox(width: iconGap * 2),
                        replaceToggle,
                      ],
                      if (closeButton != null) ...[
                        SizedBox(
                          width: replaceToggle != null ? iconGap : iconGap * 2,
                        ),
                        closeButton,
                      ],
                    ],
                  ),
                  if (_isReplaceExpanded)
                    Padding(
                      padding: EdgeInsetsDirectional.only(top: replaceGap),
                      child: narrowReplaceRow(),
                    ),
                  SizedBox(height: touch ? 0 : 6),
                  // Two groups wrap as units, split left (query options) and
                  // right (match counter, navigation, filter).
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < toggles.length; i++) ...[
                            if (i > 0)
                              SizedBox(width: toggleSize.metrics.iconGap),
                            toggles[i],
                          ],
                          if (widget.scope != null) ...[
                            if (toggles.isNotEmpty) const SizedBox(width: 8),
                            Flexible(child: widget.scope!),
                          ],
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showCounter && !counterInField) ...[
                            Flexible(child: counter),
                            const SizedBox(width: 4),
                          ],
                          if (widget.showMatchNavigation) ...[
                            nav.first,
                            SizedBox(width: iconGap),
                            nav.last,
                          ],
                          if (filterButton != null) ...[
                            SizedBox(width: iconGap),
                            filterButton,
                          ],
                        ],
                      ),
                      ...widget.trailing,
                    ],
                  ),
                ] else
                  _WideFindReplaceRows(
                    maxFieldWidth: pinCloseToEdge ? 640.0 : double.infinity,
                    pinCloseToEdge: pinCloseToEdge,
                    replaceGap: replaceGap,
                    textDirection: textDirection,
                    findField: inputBox,
                    findControls: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.scope != null) widget.scope!,
                        if (widget.showMatchCount ||
                            widget.showMatchNavigation) ...[
                          if (widget.scope != null) const SizedBox(width: 8),
                          if (widget.showMatchCount)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: counter,
                            ),
                          if (widget.showMatchCount &&
                              widget.showMatchNavigation &&
                              hasQuery)
                            const SizedBox(width: 4),
                          if (widget.showMatchNavigation) ...[
                            nav.first,
                            SizedBox(width: iconGap),
                            nav.last,
                          ],
                        ],
                        if (filterButton != null) ...[
                          SizedBox(width: iconGap),
                          filterButton,
                        ],
                        if (replaceToggle != null) ...[
                          SizedBox(width: iconGap),
                          replaceToggle,
                        ],
                        if (widget.trailing.isNotEmpty) ...[
                          const SizedBox(width: 2),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: widget.trailing,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    closeButton: closeButton ?? const SizedBox.shrink(),
                    replaceField: _isReplaceExpanded
                        ? buildReplaceField()
                        : null,
                    replaceControls: _isReplaceExpanded
                        ? buildReplaceActions()
                        : null,
                  ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: chrome.secondaryFontSize,
                          color: foreground.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  ),
                if (widget.error != null)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(top: 5),
                      child: Row(
                        children: [
                          Icon(style.icons.error, size: 14, color: errorColor),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${strings.searchError}: ${widget.error}',
                              style: TextStyle(
                                fontSize: chrome.secondaryFontSize,
                                color: errorColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WideFindReplaceRows extends MultiChildRenderObjectWidget {
  _WideFindReplaceRows({
    required this.maxFieldWidth,
    required this.pinCloseToEdge,
    required this.replaceGap,
    required this.textDirection,
    required Widget findField,
    required Widget findControls,
    required Widget closeButton,
    Widget? replaceField,
    Widget? replaceControls,
  }) : super(
         children: [
           findField,
           findControls,
           closeButton,
           ?replaceField,
           ?replaceControls,
         ],
       );

  final double maxFieldWidth;
  final bool pinCloseToEdge;
  final double replaceGap;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWideFindReplaceRows(
        maxFieldWidth,
        pinCloseToEdge,
        replaceGap,
        textDirection,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWideFindReplaceRows renderObject,
  ) {
    renderObject
      ..maxFieldWidth = maxFieldWidth
      ..pinCloseToEdge = pinCloseToEdge
      ..replaceGap = replaceGap
      ..textDirection = textDirection;
  }
}

class _WideFindReplaceParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderWideFindReplaceRows extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WideFindReplaceParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WideFindReplaceParentData> {
  _RenderWideFindReplaceRows(
    this._maxFieldWidth,
    this._pinCloseToEdge,
    this._replaceGap,
    this._textDirection,
  );

  double _maxFieldWidth;
  set maxFieldWidth(double value) {
    if (_maxFieldWidth == value) return;
    _maxFieldWidth = value;
    markNeedsLayout();
  }

  bool _pinCloseToEdge;
  set pinCloseToEdge(bool value) {
    if (_pinCloseToEdge == value) return;
    _pinCloseToEdge = value;
    markNeedsLayout();
  }

  double _replaceGap;
  set replaceGap(double value) {
    if (_replaceGap == value) return;
    _replaceGap = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WideFindReplaceParentData) {
      child.parentData = _WideFindReplaceParentData();
    }
  }

  @override
  void performLayout() {
    final maxWidth = constraints.maxWidth;
    final findField = firstChild!;
    final findControls = childAfter(findField)!;
    final closeButton = childAfter(findControls)!;
    final replaceField = childAfter(closeButton);
    final replaceControls = replaceField != null
        ? childAfter(replaceField)
        : null;

    findControls.layout(
      BoxConstraints(maxWidth: maxWidth),
      parentUsesSize: true,
    );
    closeButton.layout(
      BoxConstraints(maxWidth: maxWidth),
      parentUsesSize: true,
    );

    final controlsW = findControls.size.width;
    final closeW = closeButton.size.width;
    final controlsGap = controlsW > 0 ? 8.0 : 0.0;
    final closeGap = closeW > 0 ? 4.0 : 0.0;
    final availableForField = math.max(
      0.0,
      maxWidth - controlsW - controlsGap - closeGap - closeW,
    );
    final fieldW = math.min(_maxFieldWidth, availableForField);

    findField.layout(
      BoxConstraints.tightFor(width: fieldW),
      parentUsesSize: true,
    );

    final row1H = math.max(
      findField.size.height,
      math.max(findControls.size.height, closeButton.size.height),
    );

    void placeStart(RenderBox child, double start, double rowY, double rowH) {
      final y = rowY + (rowH - child.size.height) * 0.5;
      final x = _textDirection == TextDirection.ltr
          ? start
          : maxWidth - start - child.size.width;
      (child.parentData! as _WideFindReplaceParentData).offset = Offset(x, y);
    }

    placeStart(findField, 0, 0, row1H);
    placeStart(findControls, fieldW + controlsGap, 0, row1H);
    final closeStart = _pinCloseToEdge
        ? maxWidth - closeW
        : fieldW + controlsGap + controlsW + closeGap;
    placeStart(closeButton, closeStart, 0, row1H);

    var totalH = row1H;
    if (replaceField != null && replaceControls != null) {
      replaceControls.layout(
        BoxConstraints(maxWidth: maxWidth),
        parentUsesSize: true,
      );
      final replaceFieldW = math.min(
        fieldW,
        math.max(0.0, maxWidth - replaceControls.size.width - 8.0),
      );
      replaceField.layout(
        BoxConstraints.tightFor(width: replaceFieldW),
        parentUsesSize: true,
      );
      final row2H = math.max(
        replaceField.size.height,
        replaceControls.size.height,
      );
      final row2Y = row1H + _replaceGap;
      placeStart(replaceField, 0, row2Y, row2H);
      placeStart(replaceControls, replaceFieldW + 8.0, row2Y, row2H);
      totalH += _replaceGap + row2H;
    }

    size = constraints.constrain(Size(maxWidth, totalH));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
