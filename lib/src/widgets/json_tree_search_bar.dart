import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// A compact, code-editor style search bar with match navigation, inline mode
/// toggles, filter-to-matches mode, and optional close action.
///
/// Adapts automatically between wide single-row layouts and narrow mobile
/// widths. Keyboard shortcuts: `Enter` / `Shift+Enter` or `F3` / `Shift+F3`
/// move between matches; `Escape` clears the active query or invokes [onClose]
/// when empty.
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

  @override
  State<JsonTreeSearchBar> createState() => _JsonTreeSearchBarState();
}

class _JsonTreeSearchBarState extends State<JsonTreeSearchBar> {
  late TextEditingController _text;
  late FocusNode _focus;
  late bool _ownsText;
  late bool _ownsFocus;
  bool _hasFocus = false;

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
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _focus.removeListener(_onFocusChanged);
    if (_ownsText) _text.dispose();
    if (_ownsFocus) _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted && _hasFocus != _focus.hasFocus) {
      setState(() => _hasFocus = _focus.hasFocus);
    }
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

class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.iconSize,
    required this.size,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final double iconSize;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: iconSize, color: color),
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
