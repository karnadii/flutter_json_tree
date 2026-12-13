import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json_tree_search_options.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Runs a replace action from a [JsonFindBar].
///
/// Receives the replacement text and returns how many matches were replaced
/// (zero when nothing changed), which the bar announces.
typedef JsonFindReplaceAction = int Function(String replacement);

/// Mode-independent Find panel shared by the Code and Table panes.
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
    required this.onClose,
    this.enableReplace = false,
    this.replaceExpanded,
    this.onReplaceExpandedChanged,
    this.onReplace,
    this.onReplaceAll,
    this.canReplace = false,
    this.canReplaceAll = false,
    this.hintText,
    this.replaceHintText,
    this.statusMessage,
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
  final JsonTreeSearchOptions options;

  /// Invalid-pattern message, or `null`.
  final String? error;

  /// Total number of matches.
  final int totalMatches;

  /// Index of the active match, or `-1`.
  final int currentMatchIndex;

  /// Called whenever the query text changes.
  final ValueChanged<String> onQueryChanged;

  /// Called when a mode toggle changes.
  final ValueChanged<JsonTreeSearchOptions> onOptionsChanged;

  /// Moves to the previous match.
  final VoidCallback onPreviousMatch;

  /// Moves to the next match.
  final VoidCallback onNextMatch;

  /// Closes the panel (close button, or `Escape` on an empty query).
  final VoidCallback onClose;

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
    if (mounted) setState(() {});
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
      widget.onClose();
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
      widget.onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings = _resolvedStrings;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < widget.narrowLayoutBreakpoint;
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

        Widget toggle({
          required String tooltip,
          required bool selected,
          required VoidCallback onPressed,
          required Widget child,
        }) {
          return _FindToggle(
            tooltip: tooltip,
            selected: selected,
            accent: accent,
            foreground: foreground,
            size: chrome.toggleExtent,
            onPressed: onPressed,
            child: child,
          );
        }

        final toggleStyle = TextStyle(
          fontSize: chrome.toggleFontSize,
          fontFamily: 'monospace',
        );
        final toggles = <Widget>[
          toggle(
            tooltip: strings.caseSensitive,
            selected: widget.options.caseSensitive,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(
                caseSensitive: !widget.options.caseSensitive,
              ),
            ),
            child: Text('Aa', style: toggleStyle),
          ),
          toggle(
            tooltip: strings.wholeWord,
            selected: widget.options.wholeWord,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(wholeWord: !widget.options.wholeWord),
            ),
            child: Text(
              'ab',
              style: toggleStyle.copyWith(decoration: TextDecoration.underline),
            ),
          ),
          toggle(
            tooltip: strings.regex,
            selected: widget.options.regex,
            onPressed: () => widget.onOptionsChanged(
              widget.options.copyWith(regex: !widget.options.regex),
            ),
            child: Text('.*', style: toggleStyle),
          ),
        ];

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
        ) => IconButton(
          icon: Icon(
            icon,
            size: chrome.iconSize,
            color: onPressed == null
                ? foreground.withValues(alpha: 0.35)
                : foreground,
          ),
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          style: const ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          constraints: BoxConstraints.tightFor(
            width: chrome.buttonExtent,
            height: chrome.buttonExtent,
          ),
          onPressed: onPressed,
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
                      key: const ValueKey('jsonFindField'),
                      controller: _text,
                      focusNode: _focus,
                      cursorColor: accent,
                      onChanged: widget.onQueryChanged,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: widget.hintText ?? strings.searchHint,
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
                      textInputAction: TextInputAction.search,
                    ),
                  ),
                ),
                if (_text.text.isNotEmpty)
                  IconButton(
                    icon: Icon(
                      style.icons.clearSearch,
                      size: clearIconSize,
                      color: foreground.withValues(alpha: 0.78),
                    ),
                    tooltip: strings.clearSearch,
                    padding: EdgeInsets.zero,
                    style: const ButtonStyle(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    constraints: BoxConstraints.tightFor(
                      width: chrome.clearButtonExtent,
                      height: chrome.clearButtonExtent,
                    ),
                    onPressed: _clear,
                  ),
                if (!isNarrow) ...[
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

        Widget replaceRow() {
          final replaceBox = DecoratedBox(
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
                        key: const ValueKey('jsonFindReplaceField'),
                        controller: _replace,
                        focusNode: _replaceFocus,
                        cursorColor: accent,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText:
                              widget.replaceHintText ??
                              strings.edit.replaceHint,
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
                ],
              ),
            ),
          );
          final replaceButton = TextButton.icon(
            onPressed: widget.canReplace ? _performReplace : null,
            icon: Icon(style.icons.replace, size: 14),
            label: Text(strings.edit.replace),
          );
          final replaceAllButton = TextButton.icon(
            onPressed: widget.canReplaceAll ? _performReplaceAll : null,
            icon: Icon(style.icons.replaceAll, size: 14),
            label: Text(strings.edit.replaceAll),
          );
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                replaceBox,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [replaceButton, replaceAllButton],
                ),
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: chrome.buttonExtent),
              Expanded(child: replaceBox),
              const SizedBox(width: 4),
              replaceButton,
              replaceAllButton,
            ],
          );
        }

        final status = widget.statusMessage ?? _replaceStatus;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: stripBackground,
            border: Border(
              bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
            ),
          ),
          child: Padding(
            padding: chrome.barPadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isNarrow) ...[
                  Row(
                    children: [
                      if (widget.enableReplace)
                        IconButton(
                          icon: Icon(
                            _isReplaceExpanded
                                ? style.icons.expanded
                                : style.icons.collapsed,
                            size: chrome.iconSize,
                            color: foreground.withValues(alpha: 0.8),
                          ),
                          tooltip: strings.edit.toggleReplace,
                          padding: EdgeInsets.zero,
                          style: const ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          constraints: BoxConstraints.tightFor(
                            width: chrome.buttonExtent,
                            height: chrome.buttonExtent,
                          ),
                          onPressed: () =>
                              _setReplaceExpanded(!_isReplaceExpanded),
                        ),
                      Expanded(child: inputBox),
                      IconButton(
                        icon: Icon(
                          style.icons.closeSearch,
                          size: chrome.iconSize,
                          color: foreground.withValues(alpha: 0.8),
                        ),
                        tooltip: strings.closeSearch,
                        padding: EdgeInsets.zero,
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        constraints: BoxConstraints.tightFor(
                          width: chrome.buttonExtent,
                          height: chrome.buttonExtent,
                        ),
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < toggles.length; i++) ...[
                            if (i > 0) const SizedBox(width: 3),
                            toggles[i],
                          ],
                        ],
                      ),
                      if (hasQuery) counter,
                      Row(mainAxisSize: MainAxisSize.min, children: nav),
                      ...widget.trailing,
                    ],
                  ),
                ] else
                  Row(
                    children: [
                      if (widget.enableReplace)
                        IconButton(
                          icon: Icon(
                            _isReplaceExpanded
                                ? style.icons.expanded
                                : style.icons.collapsed,
                            size: chrome.iconSize,
                            color: foreground.withValues(alpha: 0.8),
                          ),
                          tooltip: strings.edit.toggleReplace,
                          padding: EdgeInsets.zero,
                          style: const ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          constraints: BoxConstraints.tightFor(
                            width: chrome.buttonExtent,
                            height: chrome.buttonExtent,
                          ),
                          onPressed: () =>
                              _setReplaceExpanded(!_isReplaceExpanded),
                        ),
                      Expanded(child: inputBox),
                      if (hasQuery) ...[
                        const SizedBox(width: 10),
                        counter,
                        const SizedBox(width: 4),
                        ...nav,
                      ],
                      if (widget.trailing.isNotEmpty) ...[
                        const SizedBox(width: 2),
                        Flexible(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: widget.trailing,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 2),
                      IconButton(
                        icon: Icon(
                          style.icons.closeSearch,
                          size: chrome.iconSize,
                          color: foreground.withValues(alpha: 0.8),
                        ),
                        tooltip: strings.closeSearch,
                        padding: EdgeInsets.zero,
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        constraints: BoxConstraints.tightFor(
                          width: chrome.buttonExtent,
                          height: chrome.buttonExtent,
                        ),
                        onPressed: widget.onClose,
                      ),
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
                          : chrome.buttonExtent,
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
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        '${strings.searchError}: ${widget.error}',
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
  }
}

class _FindToggle extends StatelessWidget {
  const _FindToggle({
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
