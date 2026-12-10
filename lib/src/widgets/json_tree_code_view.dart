import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_edit.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Documents larger than this many nodes render code mode as plain text:
/// per-token spans would cost more than they save.
const int _kMaxHighlightedNodes = 50000;

/// Builds pretty-printed, syntax-highlighted lines for [document].
///
/// One span list per output line, so the view can virtualize lines with a
/// `ListView.builder` instead of laying out one giant paragraph (which
/// does not complete in reasonable time at tens of thousands of spans).
/// Mirrors `JsonDocument.encode(indent: '  ')` layout with per-token
/// styles from [style]. Iterative over the flat node list.
@internal
List<List<InlineSpan>> buildHighlightedJsonLines(
  JsonDocument document,
  JsonTreeStyle style,
) {
  final root = document.root;
  if (root == null) return const [];
  if (document.length > _kMaxHighlightedNodes) {
    return [
      for (final line in document.encode(indent: '  ').split('\n'))
        [TextSpan(text: line, style: style.measurementTextStyle)],
    ];
  }
  final lines = <List<InlineSpan>>[];
  var current = <InlineSpan>[];
  final stack = <_CodeFrame>[];
  void add(String text, TextStyle textStyle) {
    final parts = text.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        lines.add(current);
        current = <InlineSpan>[];
      }
      if (parts[i].isNotEmpty) {
        current.add(TextSpan(text: parts[i], style: textStyle));
      }
    }
  }

  void writeValue(JsonNode node) {
    switch (node.kind) {
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        if (node.childCount == 0) {
          add(
            '${node.openBracket}${node.closeBracket}',
            style.bracketTextStyle,
          );
          return;
        }
        add(node.openBracket, style.bracketTextStyle);
        stack.add(_CodeFrame(node, document.childrenOf(node).toList()));
      case JsonNodeKind.string:
        add(jsonEncode(node.value), style.stringTextStyle);
      case JsonNodeKind.number:
        add('${node.value}', style.numberTextStyle);
      case JsonNodeKind.boolean:
        add('${node.value}', style.booleanTextStyle);
      case JsonNodeKind.nullValue:
        add('null', style.nullTextStyle);
      case JsonNodeKind.circularReference:
        add('"[Circular Reference]"', style.circularReferenceTextStyle);
      case JsonNodeKind.closingBracket:
        break;
    }
  }

  writeValue(root);
  while (stack.isNotEmpty) {
    final frame = stack.last;
    if (frame.index < frame.children.length) {
      final child = frame.children[frame.index++];
      if (frame.index > 1) add(',', style.bracketTextStyle);
      add('\n${'  ' * child.depth}', style.bracketTextStyle);
      final key = child.key;
      if (key != null) {
        add(jsonEncode(key), style.keyTextStyle);
        add(': ', style.bracketTextStyle);
      }
      writeValue(child);
    } else {
      stack.removeLast();
      add(
        '\n${'  ' * frame.node.depth}${frame.node.closeBracket}',
        style.bracketTextStyle,
      );
    }
  }
  lines.add(current);
  return lines;
}

class _CodeFrame {
  _CodeFrame(this.node, this.children);

  final JsonNode node;
  final List<JsonNode> children;
  int index = 0;
}

/// Code mode presentation of a [JsonTreeController]'s document.
///
/// Shows pretty-printed, syntax-highlighted JSON. With editing enabled,
/// **Edit text** swaps in a plain text field; Format/Minify reformat the
/// draft, and Apply parses it back through the controller as one undoable
/// edit (invalid JSON is reported inline and changes nothing).
class JsonTreeCodeView extends StatefulWidget {
  /// Creates a code view bound to [controller].
  const JsonTreeCodeView({
    super.key,
    required this.controller,
    this.style,
    this.strings,
    this.readOnly = false,
  });

  /// The controller whose document is shown and edited.
  final JsonTreeController controller;

  /// Visual style override; resolved from the theme when omitted.
  final JsonTreeStyle? style;

  /// Localized labels override.
  final JsonTreeStrings? strings;

  /// Whether text editing is disabled (viewing and copying still work).
  final bool readOnly;

  @override
  State<JsonTreeCodeView> createState() => _JsonTreeCodeViewState();
}

class _JsonTreeCodeViewState extends State<JsonTreeCodeView> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _horizontal = ScrollController();
  bool _editing = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  JsonTreeStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  String get _prettyText => widget.controller.encode(indent: '  ');

  void _enterEdit() {
    _text.text = _prettyText;
    setState(() {
      _editing = true;
      _error = null;
    });
  }

  void _reformat({required bool pretty}) {
    final strings = _resolveStrings(context);
    try {
      final decoded = jsonDecode(_text.text);
      _text.text = pretty
          ? const JsonEncoder.withIndent('  ').convert(decoded)
          : jsonEncode(decoded);
      setState(() => _error = null);
    } on FormatException catch (error) {
      setState(() => _error = '${strings.invalidJson}: ${error.message}');
    }
  }

  void _apply() {
    final strings = _resolveStrings(context);
    final Object? decoded;
    try {
      decoded = jsonDecode(_text.text);
    } on FormatException catch (error) {
      setState(() => _error = '${strings.invalidJson}: ${error.message}');
      return;
    }
    final controller = widget.controller;
    final root = controller.document.root;
    if (root == null) return;
    if (controller.encode() == jsonEncode(decoded)) {
      setState(() {
        _editing = false;
        _error = null;
      });
      return;
    }
    final result = controller.applyEdit(
      JsonSetValueEdit(targetId: root.id, value: decoded),
    );
    if (!result.applied) {
      setState(
        () => _error =
            result.validation.message ?? strings.edit.errorInvalidValue,
      );
      return;
    }
    setState(() {
      _editing = false;
      _error = null;
    });
  }

  Future<void> _copyPretty() async {
    await Clipboard.setData(ClipboardData(text: _prettyText));
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final errorColor = style.palette.error ?? scheme.error;
    final baseTextStyle = TextStyle(
      fontFamily: style.metrics.fontFamily,
      fontFamilyFallback: style.metrics.fontFamilyFallback,
      fontSize: style.metrics.fontSize,
      height: 1.45,
      color: foreground,
    );

    return ListenableBuilder(
      listenable: widget.controller.documentListenable,
      builder: (context, _) {
        final document = widget.controller.document;
        if (document.root == null) {
          return Center(
            child: Text(
              strings.emptyTitle,
              style: TextStyle(color: foreground.withValues(alpha: 0.7)),
            ),
          );
        }
        final lines = _editing
            ? null
            : buildHighlightedJsonLines(document, style);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  if (!_editing && !widget.readOnly)
                    FilledButton.tonal(
                      onPressed: _enterEdit,
                      child: Text(strings.editText),
                    ),
                  if (_editing) ...[
                    TextButton(
                      onPressed: () => _reformat(pretty: true),
                      child: Text(strings.formatJson),
                    ),
                    TextButton(
                      onPressed: () => _reformat(pretty: false),
                      child: Text(strings.minifyJson),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _editing = false;
                        _error = null;
                      }),
                      child: Text(strings.edit.cancel),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _apply,
                      child: Text(strings.edit.apply),
                    ),
                  ] else ...[
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _copyPretty,
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: Text(strings.copyJson),
                    ),
                  ],
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: Text(
                  _error!,
                  key: const ValueKey('jsonTreeCodeViewError'),
                  style: TextStyle(color: errorColor),
                ),
              ),
            Expanded(
              child: _editing
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: TextField(
                        key: const ValueKey('jsonTreeCodeViewField'),
                        controller: _text,
                        expands: true,
                        maxLines: null,
                        minLines: null,
                        style: baseTextStyle,
                        keyboardType: TextInputType.multiline,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.all(12),
                        ),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        // One horizontal scroll for all lines (per-line
                        // scroll views sharing a controller churn on every
                        // recycled row). Width is the widest line measured
                        // with the monospace advance, computed once here.
                        var maxChars = 0;
                        for (final line in lines!) {
                          var length = 0;
                          for (final span in line) {
                            if (span is TextSpan) {
                              length += span.text?.length ?? 0;
                            }
                          }
                          if (length > maxChars) maxChars = length;
                        }
                        final painter = TextPainter(
                          text: TextSpan(
                            text: 'M',
                            style: style.measurementTextStyle,
                          ),
                          textDirection: Directionality.of(context),
                        )..layout();
                        final advance = painter.width;
                        painter.dispose();
                        final width = maxChars * advance + 24;
                        final lineExtent = (style.metrics.fontSize * 1.45)
                            .ceilToDouble();
                        return SingleChildScrollView(
                          controller: _horizontal,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: width > constraints.maxWidth
                                ? width
                                : constraints.maxWidth,
                            child: ListView.builder(
                              key: const ValueKey('jsonTreeCodeViewList'),
                              // Bottom padding must stay a whole multiple
                              // of itemExtent or the fixed-extent sliver
                              // asserts on its scroll extent. The extent is
                              // ceiled to whole pixels so large counts stay
                              // exact in floating point.
                              padding: EdgeInsets.only(bottom: lineExtent),
                              // Only viewport lines lay out, however large
                              // the document is.
                              itemExtent: lineExtent,
                              itemCount: lines.length,
                              itemBuilder: (context, index) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text.rich(
                                    TextSpan(
                                      children: lines[index],
                                      style: baseTextStyle,
                                    ),
                                    maxLines: 1,
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
