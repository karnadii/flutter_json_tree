import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/json_node.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_material_theme.dart';
import '../../theme/json_tree_style.dart';
import 'json_editor_menu.dart';

/// Lists longer than this get a search field.
const int kJsonValuePickerMenuLimit = 8;

/// The `enum` values of an already-resolved [schema] that fit a value of
/// [kind]: only strings and numbers are offered in a list.
@internal
List<Object> jsonSchemaChoices(Object? schema, JsonNodeKind kind) {
  final values = schema is Map ? schema['enum'] : null;
  if (values is! List) return const [];
  return [
    for (final value in values)
      if ((kind == JsonNodeKind.string && value is String) ||
          (kind == JsonNodeKind.number && value is num))
        value as Object,
  ];
}

/// Text shown for an allowed value.
String jsonPickerValueText(Object? value) => value is String ? value : '$value';

/// Lets the person pick one of [values] next to [anchor], in global
/// coordinates.
///
/// A short list is a menu. A longer one is a panel with a search field, whose
/// rows are built as they scroll into view. Returns `null` when nothing was
/// picked; `null` itself is not offered as a value.
@internal
Future<Object?> showJsonValuePicker(
  BuildContext context, {
  required Rect anchor,
  required List<Object?> values,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  Object? current,
}) async {
  if (values.length <= kJsonValuePickerMenuLimit) {
    Object? picked;
    await showJsonEditorPositionedMenu(
      context,
      position: anchor.bottomLeft,
      style: style,
      items: [
        for (final value in values)
          JsonEditorMenuItem(
            label: jsonPickerValueText(value),
            selected: value == current,
            onInvoke: () => picked = value,
          ),
      ],
    );
    return picked;
  }
  return Navigator.of(context, rootNavigator: true).push(
    _ValuePickerRoute(
      anchor: anchor,
      values: values,
      current: current,
      style: style,
      strings: strings,
      themes: InheritedTheme.capture(
        from: context,
        to: Navigator.of(context, rootNavigator: true).context,
      ),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}

class _ValuePickerRoute extends PopupRoute<Object> {
  _ValuePickerRoute({
    required this.anchor,
    required this.values,
    required this.current,
    required this.style,
    required this.strings,
    required this.themes,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<Object?> values;
  final Object? current;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;
  final CapturedThemes themes;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 90);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    return themes.wrap(
      CustomSingleChildLayout(
        delegate: _PickerLayout(
          anchor: anchor,
          insets: media.padding + media.viewInsets,
        ),
        child: FadeTransition(
          opacity: animation,
          child: _ValuePicker(
            values: values,
            current: current,
            style: style,
            strings: strings,
          ),
        ),
      ),
    );
  }
}

/// Below the anchor when the panel fits there, else where most room is.
class _PickerLayout extends SingleChildLayoutDelegate {
  _PickerLayout({required this.anchor, required this.insets});

  static const double _margin = 8;

  final Rect anchor;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final free = constraints.deflate(insets + const EdgeInsets.all(_margin));
    return BoxConstraints(
      maxWidth: math.min(320, free.maxWidth),
      maxHeight: math.min(360, free.maxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final top = insets.top + _margin;
    final bottom = size.height - insets.bottom - _margin;
    final below = anchor.bottom + 4;
    final above = anchor.top - 4 - child.height;
    final y = below + child.height <= bottom
        ? below
        : above >= top
        ? above
        : bottom - child.height;
    return Offset(
      anchor.left.clamp(
        _margin,
        math.max(_margin, size.width - child.width - _margin),
      ),
      math.max(top, y),
    );
  }

  @override
  bool shouldRelayout(_PickerLayout old) =>
      old.anchor != anchor || old.insets != insets;
}

class _ValuePicker extends StatefulWidget {
  const _ValuePicker({
    required this.values,
    required this.current,
    required this.style,
    required this.strings,
  });

  final List<Object?> values;
  final Object? current;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_ValuePicker> createState() => _ValuePickerState();
}

class _ValuePickerState extends State<_ValuePicker> {
  final TextEditingController _query = TextEditingController();
  late List<Object?> _shown = widget.values;
  late int _active = math.max(0, _shown.indexOf(widget.current));
  late final double _rowHeight;
  ScrollController? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scroll != null) return;
    _rowHeight = JsonEditorChromeMetrics.from(widget.style.metrics)
        .menuItemHeight;
    // The current value starts in view, with a little of what is above it.
    _scroll = ScrollController(
      initialScrollOffset: math.max(0, (_active - 2) * _rowHeight),
    );
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  void _filter(String query) {
    final needle = query.trim().toLowerCase();
    setState(() {
      _shown = needle.isEmpty
          ? widget.values
          : [
              for (final value in widget.values)
                if (jsonPickerValueText(value).toLowerCase().contains(needle))
                  value,
            ];
      _active = 0;
    });
    if (_scroll!.hasClients) _scroll!.jumpTo(0);
  }

  void _pick(Object? value) => Navigator.of(context).pop(value);

  void _move(int step) {
    if (_shown.isEmpty) return;
    setState(() => _active = (_active + step).clamp(0, _shown.length - 1));
    final position = _scroll!.position;
    final top = _active * _rowHeight;
    final offset = math.min(
      top,
      math.max(position.pixels, top + _rowHeight - position.viewportDimension),
    );
    _scroll!.jumpTo(offset.clamp(0, position.maxScrollExtent));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
      case LogicalKeyboardKey.pageDown:
        _move(8);
      case LogicalKeyboardKey.pageUp:
        _move(-8);
      case LogicalKeyboardKey.escape:
        Navigator.of(context).pop();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final strings = widget.strings;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final theme = jsonEditorMaterialTheme(context, style);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final accent = style.palette.focusRing;
    // The keyboard would cover half of the list before anyone saw it.
    final touch = switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    final valueStyle = TextStyle(
      fontFamily: style.metrics.fontFamily,
      fontFamilyFallback: style.metrics.fontFamilyFallback,
      fontSize: chrome.fontSize,
      color: foreground,
    );

    Widget row(BuildContext context, int index) {
      final value = _shown[index];
      final selected = value == widget.current;
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          canRequestFocus: false,
          onTap: () => _pick(value),
          child: ColoredBox(
            color: index == _active
                ? accent.withValues(alpha: 0.12)
                : Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      jsonPickerValueText(value),
                      style: valueStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (selected)
                    Icon(
                      style.icons.copied,
                      size: chrome.menuIconSize,
                      color: accent,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: strings.edit.allowedValues,
      child: Theme(
        data: theme,
        child: Material(
          key: const ValueKey('jsonValuePicker'),
          elevation: 3,
          color: theme.colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              style.metrics.borderRadius.clamp(0.0, 8.0),
            ),
            side: BorderSide(color: foreground.withValues(alpha: 0.14)),
          ),
          child: Focus(
            onKeyEvent: _onKey,
            canRequestFocus: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextField(
                    key: const ValueKey('jsonValuePickerField'),
                    controller: _query,
                    autofocus: !touch,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: valueStyle,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: strings.edit.findValueHint,
                      prefixIcon: Icon(
                        style.icons.search,
                        size: chrome.iconSize,
                      ),
                      prefixIconConstraints: const BoxConstraints(minWidth: 32),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: _filter,
                    onSubmitted: (_) {
                      if (_shown.isNotEmpty) _pick(_shown[_active]);
                    },
                  ),
                ),
                if (_shown.isEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      child: Text(
                        strings.noMatches,
                        style: TextStyle(
                          color: foreground.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: Scrollbar(
                      controller: _scroll,
                      child: ListView.builder(
                        controller: _scroll,
                        shrinkWrap: _shown.length <= 12,
                        padding: const EdgeInsets.only(bottom: 4),
                        itemExtent: _rowHeight,
                        itemCount: _shown.length,
                        itemBuilder: row,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
