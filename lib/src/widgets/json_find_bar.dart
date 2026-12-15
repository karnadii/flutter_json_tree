import 'dart:async';
import 'dart:math' as math;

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
  String? _replaceStatus;
  Timer? _replaceStatusTimer;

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
    if (_text.text != widget.query && !_focus.hasFocus) {
      _text.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _replaceStatusTimer?.cancel();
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
    widget.onQueryChanged('');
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

  void _showReplaceStatus(int count) {
    _replaceStatusTimer?.cancel();
    _replaceStatusTimer = null;
    if (count <= 0) return;
    setState(
      () => _replaceStatus = _resolvedStrings.edit.replacedAnnouncement(count),
    );
    _replaceStatusTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _replaceStatus = null);
    });
  }

  void _performReplace() {
    final action = widget.onReplace;
    if (action == null) return;
    _showReplaceStatus(action(_replace.text));
  }

  void _performReplaceAll() {
    final action = widget.onReplaceAll;
    if (action == null) return;
    _showReplaceStatus(action(_replace.text));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.f3) {
      if (HardwareKeyboard.instance.isShiftPressed) {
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
    // Controls inside the input box sit two steps below the bar size.
    final fieldSize = barSize.stepDown(2);
    // Slot of the replace-expand button: its height plus a gap before the
    // input, also used to indent the replace row and messages.
    final replaceSlot = barHeight + 4;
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
        // One field width for the find and replace fields, so both line up
        // and every pane's find bar looks the same regardless of what else
        // sits in the row (scope, filter, trailing actions).
        final fieldWidth = (constraints.maxWidth * 0.42).clamp(260.0, 440.0);
        final isNarrow = () {
          if (constraints.maxWidth < widget.narrowLayoutBreakpoint) {
            return true;
          }
          final textDirection = Directionality.of(context);
          final textScaler = MediaQuery.textScalerOf(context);
          double measure(String text, TextStyle textStyle) =>
              measureChromeTextWidth(
                text,
                textStyle,
                textDirection,
                textScaler,
              );

          final barPadding = (widget.padding ?? chrome.barPadding).resolve(
            textDirection,
          );
          final counterText = !hasQuery
              ? ''
              : total == 0
              ? strings.noMatches
              : strings.matchCount(current: current + 1, total: total);
          // The text field scrolls horizontally, so it only needs a small
          // minimum editable width; the fixed-size occupants of the field
          // (search icon, clear button, mode toggles) drive the minimum.
          // The scope slot is estimated generously because its label is
          // host-provided (a column name can be long). A safety buffer
          // keeps the wide row from overflowing its field.
          var minimum =
              barPadding.horizontal +
              (widget.enableReplace ? replaceSlot : 0) +
              fieldWidth +
              8 +
              barHeight +
              2 +
              32;
          if (widget.scope != null) minimum += 170;
          if (widget.showMatchCount) {
            minimum +=
                math.min(
                  160,
                  measure(
                    counterText,
                    TextStyle(
                      fontSize: chrome.secondaryFontSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ) +
                12;
          }
          if (widget.showMatchNavigation) {
            minimum += barHeight * 2 + 4;
          }
          if (widget.filterToMatches != null) {
            minimum += barHeight + 2;
          }
          if (widget.trailing.isNotEmpty) minimum += 160;
          if (_isReplaceExpanded) {
            final buttonText = TextStyle(
              fontSize: chrome.fontSize,
              fontWeight: FontWeight.w500,
            );
            final replaceRowWidth =
                barPadding.horizontal +
                replaceSlot +
                fieldWidth +
                4 +
                measure(strings.edit.replace, buttonText) +
                measure(strings.edit.replaceAll, buttonText) +
                chrome.buttonHorizontalPadding * 4 +
                24;
            minimum = math.max(minimum, replaceRowWidth);
          }
          return constraints.maxWidth < minimum;
        }();

        Widget toggle({
          required String tooltip,
          required bool selected,
          required VoidCallback onPressed,
          required String label,
          required TextStyle labelStyle,
        }) {
          return JsonEditorButton(
            label: label,
            tooltip: tooltip,
            selected: selected,
            onPressed: onPressed,
            size: fieldSize,
            minWidth: 28,
            labelMode: JsonEditorButtonLabelMode.always,
            labelStyle: labelStyle,
            style: style,
          );
        }

        const toggleStyle = TextStyle(fontFamily: 'monospace');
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
            labelStyle: toggleStyle,
          ),
          toggle(
            tooltip: strings.wholeWord,
            selected: widget.options.wholeWord,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(wholeWord: !widget.options.wholeWord),
            ),
            label: 'ab',
            labelStyle: toggleStyle.copyWith(
              decoration: TextDecoration.underline,
            ),
          ),
          toggle(
            tooltip: strings.regex,
            selected: widget.options.regex,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(regex: !widget.options.regex),
            ),
            label: '.*',
            labelStyle: toggleStyle,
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

        final inputBox = SizedBox(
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
                        onChanged: widget.onQueryChanged,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: widget.hintText ?? strings.searchHint,
                          hintStyle:
                              widget.hintStyle ??
                              TextStyle(
                                color: foreground.withValues(alpha: 0.52),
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
        );

        Widget replaceRow() {
          final replaceBox = SizedBox(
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
                      color: foreground.withValues(alpha: 0.52),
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
                              color: foreground.withValues(alpha: 0.52),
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
          );
          // Text labels: replace glyphs are ambiguous, and both labels are
          // short enough to fit even in the narrow layout.
          final replaceLabelMode = isNarrow
              ? JsonEditorButtonLabelMode.never
              : JsonEditorButtonLabelMode.always;
          final replaceButton = JsonEditorButton(
            glyph: jsonEditorReplaceGlyph,
            label: strings.edit.replace,
            tooltip: strings.edit.replace,
            variant: JsonEditorButtonVariant.outline,
            size: barSize,
            labelMode: replaceLabelMode,
            onPressed: widget.canReplace ? _performReplace : null,
            style: style,
          );
          final replaceAllButton = JsonEditorButton(
            glyph: jsonEditorReplaceAllGlyph,
            label: strings.edit.replaceAll,
            tooltip: strings.edit.replaceAll,
            variant: JsonEditorButtonVariant.outline,
            size: barSize,
            labelMode: replaceLabelMode,
            onPressed: widget.canReplaceAll ? _performReplaceAll : null,
            style: style,
          );
          if (isNarrow) {
            // Icon-only Replace / Replace all share the field's row so the
            // small-screen bar needs no extra line.
            return Row(
              children: [
                if (widget.enableReplace) SizedBox(width: replaceSlot),
                Expanded(child: replaceBox),
                const SizedBox(width: 8),
                replaceButton,
                const SizedBox(width: 4),
                replaceAllButton,
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: replaceSlot),
              SizedBox(width: fieldWidth, child: replaceBox),
              const SizedBox(width: 8),
              replaceButton,
              const SizedBox(width: 4),
              replaceAllButton,
            ],
          );
        }

        // Fixed slot so the replace row can indent by exactly this width.
        final replaceToggle = widget.enableReplace
            ? SizedBox(
                width: replaceSlot,
                height: barHeight,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: JsonEditorIconButton(
                    glyph: jsonEditorReplaceGlyph,
                    tooltip: strings.edit.toggleReplace,
                    size: barSize,
                    selected: _isReplaceExpanded,
                    onPressed: () => _setReplaceExpanded(!_isReplaceExpanded),
                    style: style,
                  ),
                ),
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
        final status = widget.statusMessage ?? _replaceStatus;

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
                if (isNarrow) ...[
                  Row(
                    children: [
                      ?replaceToggle,
                      Expanded(child: inputBox),
                      if (closeButton != null) ...[
                        const SizedBox(width: 8),
                        closeButton,
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Two groups wrap as units, so a narrow bar never strands one
                  // button on its own line.
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < toggles.length; i++) ...[
                            if (i > 0) const SizedBox(width: 4),
                            toggles[i],
                          ],
                          if (widget.scope != null) ...[
                            if (toggles.isNotEmpty) const SizedBox(width: 8),
                            widget.scope!,
                          ],
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.showMatchCount && hasQuery) ...[
                            counter,
                            const SizedBox(width: 4),
                          ],
                          if (widget.showMatchNavigation) ...[
                            nav.first,
                            const SizedBox(width: 4),
                            nav.last,
                          ],
                          if (filterButton != null) ...[
                            const SizedBox(width: 4),
                            filterButton,
                          ],
                        ],
                      ),
                      ...widget.trailing,
                    ],
                  ),
                ] else
                  Row(
                    children: [
                      ?replaceToggle,
                      SizedBox(width: fieldWidth, child: inputBox),
                      if (widget.scope != null) ...[
                        const SizedBox(width: 8),
                        widget.scope!,
                      ],
                      if (widget.showMatchCount ||
                          widget.showMatchNavigation) ...[
                        const SizedBox(width: 8),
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
                          const SizedBox(width: 4),
                          nav.last,
                        ],
                      ],
                      if (filterButton != null) ...[
                        const SizedBox(width: 4),
                        filterButton,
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
                      const Spacer(),
                      if (closeButton != null) ...[
                        const SizedBox(width: 2),
                        closeButton,
                      ],
                    ],
                  ),
                if (_isReplaceExpanded)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      top: (style.metrics.verticalPadding * 0.5 + 3).clamp(
                        3.0,
                        7.0,
                      ),
                    ),
                    child: replaceRow(),
                  ),
                if (status != null)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      top: 4,
                      start: isNarrow || !widget.enableReplace
                          ? 0
                          : replaceSlot,
                    ),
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
                      padding: EdgeInsetsDirectional.only(
                        top: 5,
                        start: isNarrow || !widget.enableReplace
                            ? 0
                            : replaceSlot,
                      ),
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
