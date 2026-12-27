import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_document_controller.dart';
import '../controller/json_tree_session.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/json_path_format.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'json_editor_options.dart';
import 'json_tree.dart';
import 'json_tree_search_bar.dart';

/// How the string [node] refers to another node, or `null` when it does not.
///
/// [resolver] decides when the app has one. Without it, a JSON Pointer such as
/// `#/users/0` is a reference, and so is an empty `$ref`.
@internal
JsonPathFormat? jsonReferenceFormatOf(
  JsonNode node,
  String text,
  JsonReferenceFormatResolver? resolver,
) {
  if (resolver != null) return resolver(node);
  return text.startsWith('#/') ||
          node.key == r'$ref' && (text.isEmpty || text == '#')
      ? JsonPathFormat.jsonPointerFragment
      : null;
}

/// The node of [document] that [reference] names, or `null`.
///
/// JavaScript and jq paths are not read.
@internal
JsonNode? resolveJsonReference(
  JsonDocument document,
  String reference,
  JsonPathFormat format,
) {
  switch (format) {
    case JsonPathFormat.jsonPointer || JsonPathFormat.jsonPointerFragment:
      return document.nodeAtPointer(reference);
    case JsonPathFormat.jsonPath:
      try {
        return document.queryJsonPath(reference).firstOrNull;
      } on FormatException {
        return null;
      }
    case JsonPathFormat.javaScript || JsonPathFormat.jq:
      return null;
  }
}

/// Lets the user find a node in a small Tree, and returns its path in
/// [format], or `null` when the user cancels or keeps [initial].
@internal
Future<String?> showJsonReferencePicker(
  BuildContext context, {
  required JsonDocumentController document,
  required String initial,
  required JsonPathFormat format,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
}) => showDialog<String>(
  context: context,
  builder: (_) => _JsonReferenceDialog(
    document: document,
    initial: initial,
    format: format,
    style: style,
    strings: strings,
  ),
);

class _JsonReferenceDialog extends StatefulWidget {
  const _JsonReferenceDialog({
    required this.document,
    required this.initial,
    required this.format,
    required this.style,
    required this.strings,
  });

  final JsonDocumentController document;
  final String initial;
  final JsonPathFormat format;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonReferenceDialog> createState() => _JsonReferenceDialogState();
}

class _JsonReferenceDialogState extends State<_JsonReferenceDialog> {
  late final JsonTreeSession _session = JsonTreeSession(
    document: widget.document,
  )..collapseAll();

  /// The chosen node.
  final ValueNotifier<JsonNode?> _node = ValueNotifier(null);

  /// The match that was last made the choice.
  int _seenMatch = -1;

  @override
  void initState() {
    super.initState();
    final target = widget.initial.isEmpty
        ? null
        : resolveJsonReference(
            widget.document.document,
            widget.initial,
            widget.format,
          );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (target != null) _session.revealNode(target);
      _session.addListener(_onSessionChanged);
    });
    if (target == null && widget.document.document.root != null) {
      _session.setExpanded(widget.document.document.root!, true);
    }
  }

  @override
  void dispose() {
    _session.dispose();
    _node.dispose();
    super.dispose();
  }

  /// Makes the current match of the search the choice.
  void _onSessionChanged() {
    final current = _session.currentSearchMatchIndex;
    final matches = _session.visibleMatchIndices;
    if (current < 0 || current >= matches.length) {
      _seenMatch = -1;
      return;
    }
    final node = _session.visibleNodes[matches[current]];
    if (node.id.index == _seenMatch) return;
    _seenMatch = node.id.index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _session.revealNode(node, focus: false);
    });
  }

  String? _reference(JsonNode? node) => node == null
      ? null
      : widget.document.document.formatPath(node, format: widget.format);

  void _submit() {
    final reference = _reference(_node.value);
    if (reference == null) return;
    Navigator.of(context).pop(reference == widget.initial ? null : reference);
  }

  static const double _minBodyHeight = 280;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final edit = widget.strings.edit;
    final size = MediaQuery.sizeOf(context);
    return Theme(
      data: jsonEditorMaterialTheme(context, style),
      child: CallbackShortcuts(
        bindings: {
          for (final apple in [false, true])
            SingleActivator(
              LogicalKeyboardKey.enter,
              control: !apple,
              meta: apple,
            ): _submit,
        },
        child: ValueListenableBuilder(
          valueListenable: _node,
          builder: (context, node, tree) => JsonEditorDialog(
            dialogKey: const ValueKey('jsonReferencePicker'),
            title: edit.pickReference,
            icon: style.icons.referencePicker,
            maxWidth: 620,
            style: style,
            strings: widget.strings,
            onClose: () => Navigator.of(context).pop(),
            // A low window scrolls, so the tree below the search field keeps
            // room for a few rows.
            body: SingleChildScrollView(
              primary: false,
              child: SizedBox(
                height: math.max(
                  _minBodyHeight,
                  math.min(size.height * 0.85, 640) - 150,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _result(node),
                    const SizedBox(height: 12),
                    Expanded(child: tree!),
                  ],
                ),
              ),
            ),
            actions: [
              JsonEditorDialogAction(
                label: edit.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              JsonEditorDialogAction(
                key: const ValueKey('jsonReferencePickerApply'),
                label: edit.apply,
                variant: JsonEditorButtonVariant.primary,
                onPressed: node == null ? null : _submit,
              ),
            ],
          ),
          child: _tree(),
        ),
      ),
    );
  }

  Widget _result(JsonNode? node) {
    final style = widget.style;
    final metrics = style.metrics;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final chrome = JsonEditorChromeMetrics.from(metrics);
    final reference = _reference(node);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: foreground.withValues(alpha: 0.25)),
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          reference == null
              ? widget.strings.edit.pickReferenceHint
              // The document itself is an empty pointer.
              : reference.isEmpty
              ? '""'
              : drawableText(reference),
          key: const ValueKey('jsonReferencePickerResult'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textDirection: reference == null ? null : TextDirection.ltr,
          style: reference == null
              ? TextStyle(
                  fontSize: chrome.fontSize,
                  color: foreground.withValues(alpha: 0.72),
                )
              : TextStyle(
                  fontFamily: metrics.fontFamily,
                  fontFamilyFallback: metrics.fontFamilyFallback,
                  fontSize: metrics.fontSize,
                  color: style.palette.string,
                ),
        ),
      ),
    );
  }

  Widget _tree() {
    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: foreground.withValues(alpha: 0.25)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: JsonTree.controlled(
          document: widget.document,
          session: _session,
          style: widget.style,
          strings: widget.strings,
          showToolbar: false,
          initiallySearchVisible: true,
          options: JsonTreeOptions(
            enableSelection: false,
            enableContextMenu: false,
            showRowActions: false,
            referenceFormat: (_) => null,
          ),
          // Always there, since no toolbar could bring it back.
          searchBarBuilder: (context, details, _) => JsonTreeSearchBar(
            session: details.session,
            focusNode: details.focusNode,
            style: details.style,
            strings: details.strings,
            showOptions: MediaQuery.sizeOf(context).width >= 480,
          ),
          statusBarBuilder: (context, details, _) {
            final node = details.focusedNode;
            if (!identical(node, _node.value)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _node.value = node;
              });
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}
