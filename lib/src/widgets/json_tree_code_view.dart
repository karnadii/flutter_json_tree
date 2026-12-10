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

/// Builds pretty-printed, syntax-highlighted spans for [document].
///
/// Mirrors `JsonDocument.encode(indent: '  ')` layout with per-token
/// styles from [style]. Iterative over the flat node list.
@internal
List<InlineSpan> buildHighlightedJsonSpans(
  JsonDocument document,
  JsonTreeStyle style,
) {
  final root = document.root;
  if (root == null) return const [];
  if (document.length > _kMaxHighlightedNodes) {
    return [
      TextSpan(
        text: document.encode(indent: '  '),
        style: style.measurementTextStyle,
      ),
    ];
  }
  final spans = <InlineSpan>[];
  final stack = <_CodeFrame>[];
  void add(String text, TextStyle textStyle) {
    if (text.isNotEmpty) spans.add(TextSpan(text: text, style: textStyle));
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
  return spans;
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
  bool _editing = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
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
        final spans = _editing
            ? null
            : buildHighlightedJsonSpans(document, style);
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
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SelectableText.rich(
                          key: const ValueKey('jsonTreeCodeViewText'),
                          TextSpan(children: spans, style: baseTextStyle),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
