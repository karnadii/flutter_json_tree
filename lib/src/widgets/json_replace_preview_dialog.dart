import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_pane_session.dart';
import '../controller/json_replace_preview.dart';
import '../core/json_diff.dart';
import '../core/json_replaced_part.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'json_mark_style.dart';

/// Shows every change of a find-and-replace, and replaces the ones the user
/// keeps.
///
/// [preview] makes the list, and makes it again when the document changes
/// while the window is open:
///
/// ```dart
/// await showJsonReplacePreviewDialog(
///   context,
///   session: session,
///   preview: () => session.previewReplaceAll('EUR'),
/// );
/// ```
///
/// Returns the result of the replacement, or `null` when the user cancels.
/// The find bar of every editable pane opens it.
Future<JsonPaneResult?> showJsonReplacePreviewDialog(
  BuildContext context, {
  required JsonPaneSession session,
  required JsonReplacePreview Function() preview,
  JsonEditorStyle? style,
  JsonEditorStrings? strings,
}) {
  final resolved = JsonEditorTheme.resolve(context, style: style);
  final labels =
      strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;
  return showDialog<JsonPaneResult>(
    context: context,
    builder: (_) => _JsonReplacePreviewDialog(
      session: session,
      preview: preview,
      style: resolved,
      strings: labels,
    ),
  );
}

class _JsonReplacePreviewDialog extends StatefulWidget {
  const _JsonReplacePreviewDialog({
    required this.session,
    required this.preview,
    required this.style,
    required this.strings,
  });

  final JsonPaneSession session;
  final JsonReplacePreview Function() preview;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonReplacePreviewDialog> createState() =>
      _JsonReplacePreviewDialogState();
}

class _JsonReplacePreviewDialogState extends State<_JsonReplacePreviewDialog> {
  late JsonReplacePreview _preview;

  /// The changes the user does not want.
  final Set<JsonReplaceChange> _excluded = Set.identity();

  int _total = 0;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _load();
    widget.session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (_preview.isCurrent) return;
    // The session can tell while the pane below is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_preview.isCurrent) setState(_load);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _load() {
    _preview = widget.preview();
    _excluded.clear();
    _total = 0;
    for (final change in _preview.changes) {
      if (change.canApply) _total += change.parts.length;
    }
    _selected = _total;
  }

  void _toggle(JsonReplaceChange change) => setState(() {
    if (_excluded.remove(change)) {
      _selected += change.parts.length;
    } else {
      _excluded.add(change);
      _selected -= change.parts.length;
    }
  });

  void _toggleAll() => setState(() {
    if (_selected == _total) {
      _excluded.addAll(_preview.changes.where((change) => change.canApply));
      _selected = 0;
    } else {
      _excluded.clear();
      _selected = _total;
    }
  });

  void _confirm() {
    if (_selected == 0) return;
    if (!_preview.isCurrent) {
      setState(_load);
      return;
    }
    final preview = _preview;
    final excluded = _excluded;
    widget.session.removeListener(_onSessionChanged);
    Navigator.of(context)
        .pop(preview.apply(where: (change) => !excluded.contains(change)));
  }

  String _problem(JsonReplaceProblem problem) {
    final edit = widget.strings.edit;
    return switch (problem) {
      JsonReplaceProblem.invalidValue => edit.replaceInvalidValue,
      JsonReplaceProblem.duplicateKey => edit.errorDuplicateKey,
      JsonReplaceProblem.emptyKey => edit.errorMissingKey,
      JsonReplaceProblem.notAllowed => edit.permissionRestricted,
      JsonReplaceProblem.collection => edit.replaceCollection,
    };
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final strings = widget.strings;
    final edit = strings.edit;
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
            ): _confirm,
        },
        child: Builder(
          builder: (context) => JsonEditorDialog(
            title: edit.previewReplace,
            icon: style.icons.previewReplace,
            maxWidth: 680,
            style: style,
            strings: strings,
            semanticLabel: edit.previewReplace,
            onClose: () => Navigator.of(context).pop(),
            actions: [
              JsonEditorDialogAction(
                label: edit.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              JsonEditorDialogAction(
                key: const ValueKey('jsonReplacePreviewConfirm'),
                label: edit.replaceCount(_selected),
                variant: JsonEditorButtonVariant.primary,
                autofocus: true,
                onPressed: _selected == 0 ? null : _confirm,
              ),
            ],
            body: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.max(
                  160,
                  math.min(size.height * 0.85, 640) - 150,
                ),
              ),
              child: _body(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final style = widget.style;
    final edit = widget.strings.edit;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final textStyle = TextStyle(
      fontSize: chrome.fontSize,
      color: foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final changes = _preview.changes;
    if (changes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          edit.replaceNothing,
          textAlign: TextAlign.center,
          style: textStyle,
        ),
      );
    }
    final canToggle = _total > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: canToggle ? _toggleAll : null,
          canRequestFocus: false,
          excludeFromSemantics: true,
          child: Row(
            children: [
              Checkbox(
                key: const ValueKey('jsonReplacePreviewAll'),
                semanticLabel: edit.replaceSelectAll,
                value: !canToggle || _selected == 0
                    ? false
                    : _selected == _total
                    ? true
                    : null,
                tristate: true,
                onChanged: canToggle ? (_) => _toggleAll() : null,
              ),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    edit.replaceSelection(selected: _selected, count: _total),
                    key: const ValueKey('jsonReplacePreviewCount'),
                    style: textStyle.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: foreground.withValues(alpha: 0.14)),
        Flexible(
          child: ListView.builder(
            // Measuring every row is only worth it for a few.
            shrinkWrap: changes.length <= 12,
            itemCount: changes.length,
            itemBuilder: (context, index) {
              final change = changes[index];
              return _ChangeRow(
                key: ValueKey('jsonReplacePreviewRow-$index'),
                change: change,
                isSelected: change.canApply && !_excluded.contains(change),
                problem: switch (change.problem) {
                  final problem? => _problem(problem),
                  null => null,
                },
                onToggle: change.canApply ? () => _toggle(change) : null,
                style: style,
                strings: widget.strings,
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One change: where it is, and its text with the old parts crossed out.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({
    super.key,
    required this.change,
    required this.isSelected,
    required this.problem,
    required this.onToggle,
    required this.style,
    required this.strings,
  });

  final JsonReplaceChange change;
  final bool isSelected;
  final String? problem;
  final VoidCallback? onToggle;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  /// Longest unchanged text shown on either side of a change.
  static const int _context = 48;

  /// Longest old or new text shown.
  static const int _part = 200;

  /// Most changes shown in one long text.
  static const int _maxParts = 8;

  static String _visible(String text) =>
      text.replaceAll(RegExp(r'\r\n?|\n'), '⏎').replaceAll('\t', '⇥');

  static String _cut(String text) =>
      text.length <= _part ? text : '${text.characters.take(_part - 1)}…';

  /// The unchanged text between two changes, without its middle when it is
  /// long.
  static String _between(String text, {bool first = false, bool last = false}) {
    if (text.length <= (first || last ? _context : _context * 2)) return text;
    final head = first ? '' : '${text.characters.take(_context)}';
    // Taken from a slice, so a long text is not walked from its start.
    var from = math.max(0, text.length - _context * 2);
    if (from > 0 && text.codeUnitAt(from) & 0xFC00 == 0xDC00) from++;
    final tail = last
        ? ''
        : '${text.substring(from).characters.takeLast(_context)}';
    return '$head…$tail';
  }

  @override
  Widget build(BuildContext context) {
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final background = style.palette.background;
    final surface = background != null && background.a > 0
        ? Color.alphaBlend(background, scheme.surface)
        : scheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final marks = JsonMarkStyle.of(context, style);
    final muted = TextStyle(
      fontSize: chrome.fontSize - 1,
      color: foreground.withValues(alpha: 0.72),
    );
    final code = style.bracketTextStyle.copyWith(
      color: foreground,
      fontSize: chrome.fontSize,
      height: 1.45,
    );
    TextStyle marked(JsonDiffKind kind) {
      final color = marks.color(kind);
      final fill = Color.alphaBlend(color.withValues(alpha: 0.14), surface);
      final text = readableColor(color, on: fill, toward: foreground);
      return TextStyle(
        color: text,
        backgroundColor: fill,
        decoration: kind == JsonDiffKind.removed
            ? TextDecoration.lineThrough
            : null,
        decorationColor: text,
      );
    }

    final removed = marked(JsonDiffKind.removed);
    final added = marked(JsonDiffKind.added);
    final before = change.before;
    final spans = <TextSpan>[];
    var last = 0;
    for (final (index, part) in change.parts.take(_maxParts).indexed) {
      final JsonReplacedPart(:start, :end, :text) = part;
      spans
        ..add(
          TextSpan(
            text: _visible(
              _between(before.substring(last, start), first: index == 0),
            ),
          ),
        )
        ..add(
          TextSpan(
            text: _visible(_cut(before.substring(start, end))),
            style: removed,
          ),
        )
        ..add(TextSpan(text: _visible(_cut(text)), style: added));
      last = end;
    }
    final hidden = change.parts.length - _maxParts;
    spans.add(
      TextSpan(
        text: hidden > 0
            ? '… +$hidden'
            : _visible(_between(before.substring(last), last: true)),
      ),
    );

    final place = change.line != null
        ? strings.edit.replaceLine(change.line!)
        : change.path ?? '';
    return MergeSemantics(
      child: InkWell(
        onTap: onToggle,
        canRequestFocus: false,
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: isSelected,
                onChanged: onToggle == null ? null : (_) => onToggle!(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(top: 4, end: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: place,
                          children: [
                            if (change.isKey)
                              TextSpan(
                                text: '  ${strings.edit.replacedKey}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(children: spans),
                        style: code,
                        // Colors and lines are not read out.
                        semanticsLabel:
                            '${_between(before, last: true)} → '
                            '${_between(change.after, last: true)}',
                      ),
                      if (problem != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            problem!,
                            style: muted.copyWith(
                              color: readableColor(
                                scheme.error,
                                on: surface,
                                toward: foreground,
                              ),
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
      ),
    );
  }
}
