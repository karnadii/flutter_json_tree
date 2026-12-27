import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../core/json_csv.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_menu_button.dart';
import 'chrome/json_preview_dialog.dart';
import 'json_code.dart';

/// Lets the user turn CSV into the items of an array, with a preview.
///
/// Starts with [csv], for example the content of a file, or with an empty
/// field to paste into. Returns the items, or `null` when the user cancels:
///
/// ```dart
/// final rows = await showJsonCsvImportDialog(context, csv: text);
/// if (rows != null) controller.setRoot(rows);
/// ```
///
/// [format] holds the first choices. Use `JsonCsv.decode` to read CSV without
/// asking.
Future<List<Object?>?> showJsonCsvImportDialog(
  BuildContext context, {
  String csv = '',
  JsonCsv format = const JsonCsv(),
  JsonEditorStyle? style,
  JsonEditorStrings? strings,
}) => showDialog<List<Object?>>(
  context: context,
  builder: (_) => _ImportDialog(
    csv: csv,
    format: format,
    style: JsonEditorTheme.resolve(context, style: style),
    strings: strings ?? _stringsOf(context),
  ),
);

/// Lets the user write [node] of [document], or the whole document, as CSV,
/// with a preview.
///
/// Returns the text, or `null` when the user cancels. The button says Copy,
/// but copying, or saving under another [confirmLabel], is up to you:
///
/// ```dart
/// final csv = await showJsonCsvExportDialog(
///   context,
///   document: controller.document,
///   confirmLabel: 'Save',
/// );
/// if (csv != null) await file.writeAsString(csv);
/// ```
///
/// [format] holds the first choices. Use `JsonCsv.encode` to write CSV
/// without asking.
Future<String?> showJsonCsvExportDialog(
  BuildContext context, {
  required JsonDocument document,
  JsonNode? node,
  JsonCsv format = const JsonCsv(),
  String? confirmLabel,
  JsonEditorStyle? style,
  JsonEditorStrings? strings,
}) => showDialog<String>(
  context: context,
  builder: (_) => _ExportDialog(
    document: document,
    node: node,
    format: format,
    confirmLabel: confirmLabel,
    style: JsonEditorTheme.resolve(context, style: style),
    strings: strings ?? _stringsOf(context),
  ),
);

JsonEditorStrings _stringsOf(BuildContext context) =>
    Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
    JsonEditorStrings.defaults;

/// Items the previews show; the rest is only counted.
const _previewItems = 100;

const _delimiters = [',', ';', '\t', '|'];

String _delimiterName(String delimiter, JsonEditorStrings strings) =>
    switch (delimiter) {
      ',' => strings.csvComma,
      ';' => strings.csvSemicolon,
      '\t' => strings.csvTab,
      '|' => strings.csvVerticalBar,
      _ => delimiter,
    };

class _DelimiterMenu extends StatelessWidget {
  const _DelimiterMenu({
    required this.value,
    required this.onChanged,
    required this.style,
    required this.strings,
    this.automatic,
  });

  final String? value;
  final ValueChanged<String?> onChanged;

  /// Label of the choice `null`, if there is one.
  final String? automatic;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  Widget build(BuildContext context) {
    final label = value == null ? automatic! : _delimiterName(value!, strings);
    return JsonEditorMenuButton(
      key: const ValueKey('jsonCsvDelimiter'),
      label: label,
      tooltip: '${strings.csvDelimiter}: $label',
      variant: JsonEditorButtonVariant.outline,
      labelMode: JsonEditorButtonLabelMode.always,
      fill: true,
      style: style,
      items: [
        if (automatic case final automatic?)
          JsonEditorMenuItem(
            label: automatic,
            selected: value == null,
            onInvoke: () => onChanged(null),
          ),
        for (final delimiter in {..._delimiters, ?value})
          JsonEditorMenuItem(
            label: _delimiterName(delimiter, strings),
            selected: delimiter == value,
            onInvoke: () => onChanged(delimiter),
          ),
      ],
    );
  }
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog({
    required this.csv,
    required this.format,
    required this.style,
    required this.strings,
  });

  final String csv;
  final JsonCsv format;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  /// A longer text is shown by its start only: a field with all of it would
  /// be slow, and nobody edits it here.
  static const _maxEditable = 100000;

  final _preview = JsonDocumentController(maxHistoryEntries: 0);
  late final _isEditable = widget.csv.length <= _maxEditable;
  late final _text = TextEditingController(
    text: _isEditable ? widget.csv : '${textStart(widget.csv, 5000)}…',
  );
  late JsonCsv _format = widget.format;
  late String _found = JsonCsv.detectDelimiter(_csv);
  List<Object?> _items = const [];
  String? _error;
  Timer? _debounce;

  JsonEditorStrings get _strings => widget.strings;
  JsonEditorStyle get _style => widget.style;
  String get _csv => _isEditable ? _text.text : widget.csv;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _preview.dispose();
    super.dispose();
  }

  void _run() {
    _debounce?.cancel();
    final csv = _csv;
    _found = JsonCsv.detectDelimiter(csv);
    try {
      _items = _format.decode(csv);
      _error = null;
    } on FormatException catch (error) {
      final before = csv.substring(0, error.offset);
      final line = '\n'.allMatches(before).length + 1;
      final column = before.length - before.lastIndexOf('\n');
      _error =
          '${_strings.edit.errorCsvQuote} '
          '(${_strings.codeLineColumn(line: line, column: column)})';
      return;
    }
    _preview.loadValue(_items.take(_previewItems).toList());
  }

  void _changed() {
    if (_csv.length <= 20000) {
      setState(_run);
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => setState(_run));
  }

  void _setFormat(JsonCsv format) => setState(() {
    _format = format;
    _run();
  });

  void _import() {
    setState(_run);
    if (_error == null && _items.isNotEmpty) Navigator.of(context).pop(_items);
  }

  @override
  Widget build(BuildContext context) {
    final edit = _strings.edit;
    final text = JsonPreviewDialog.textStyle(_style);
    final count = _items.length;
    return JsonPreviewDialog(
      title: edit.importCsv,
      icon: _style.icons.csv,
      confirmLabel: edit.importAction,
      confirmKey: const ValueKey('jsonCsvImport'),
      onConfirm: _error != null || _items.isEmpty ? null : _import,
      style: _style,
      strings: _strings,
      note: _items.isEmpty
          ? ''
          : [
              '$count ${count == 1 ? _strings.item : _strings.items}',
              if (count > _previewItems) edit.previewFirst(_previewItems),
            ].join(', '),
      noteKey: const ValueKey('jsonCsvCount'),
      isOutdated: _error != null,
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('jsonCsvText'),
            controller: _text,
            readOnly: !_isEditable,
            autofocus: widget.csv.isEmpty,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
            minLines: 6,
            maxLines: 10,
            style: _style.stringTextStyle.copyWith(color: text.color),
            decoration: InputDecoration(
              hintText: edit.csvHint,
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.all(10),
              isDense: true,
            ),
            onChanged: (_) => _changed(),
          ),
          const SizedBox(height: 16),
          JsonDialogHeading(_strings.csvDelimiter, style: _style),
          _DelimiterMenu(
            value: _format.delimiter,
            automatic: edit.csvAutomatic(_delimiterName(_found, _strings)),
            onChanged: (delimiter) =>
                _setFormat(_format.copyWith(delimiter: () => delimiter)),
            style: _style,
            strings: _strings,
          ),
          const SizedBox(height: 12),
          JsonDialogCheckRow(
            key: const ValueKey('jsonCsvHeader'),
            label: _strings.csvHeader,
            value: _format.hasHeader,
            onChanged: () =>
                _setFormat(_format.copyWith(hasHeader: !_format.hasHeader)),
            style: _style,
          ),
          JsonDialogCheckRow(
            key: const ValueKey('jsonCsvNested'),
            label: edit.csvNestedNames,
            value: _format.hasHeader && _format.nestedKeys,
            onChanged: _format.hasHeader
                ? () => _setFormat(
                    _format.copyWith(nestedKeys: !_format.nestedKeys),
                  )
                : null,
            style: _style,
          ),
          JsonDialogCheckRow(
            key: const ValueKey('jsonCsvConvert'),
            label: edit.csvConvertValues,
            value: _format.convertValues,
            onChanged: () => _setFormat(
              _format.copyWith(convertValues: !_format.convertValues),
            ),
            style: _style,
          ),
        ],
      ),
      preview: _items.isEmpty
          ? const SizedBox.expand()
          : JsonCode.controlled(
              document: _preview,
              showToolbar: false,
              showSearchBar: false,
              showStatusBar: false,
              style: _style,
              strings: _strings,
            ),
    );
  }
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({
    required this.document,
    required this.node,
    required this.format,
    required this.confirmLabel,
    required this.style,
    required this.strings,
  });

  final JsonDocument document;
  final JsonNode? node;
  final JsonCsv format;
  final String? confirmLabel;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  static const _maxPreviewLength = 20000;

  late JsonCsv _format = widget.format.copyWith(
    delimiter: () => widget.format.delimiter ?? ',',
  );
  late String _csv = _encode();
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  JsonEditorStrings get _strings => widget.strings;
  JsonEditorStyle get _style => widget.style;

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  String _encode({bool preview = true}) => _format.encode(
    widget.document,
    node: widget.node,
    maxRows: preview ? _previewItems : null,
  );

  void _setFormat(JsonCsv format) => setState(() {
    _format = format;
    _csv = _encode();
  });

  @override
  Widget build(BuildContext context) {
    final text = JsonPreviewDialog.textStyle(_style);
    final node = widget.node ?? widget.document.root;
    final count = node == null
        ? 0
        : node.isArray
        ? node.childCount
        : 1;
    final shown = _csv.length > _maxPreviewLength
        ? '${textStart(_csv, _maxPreviewLength)}…'
        : _csv;
    return JsonPreviewDialog(
      title: _strings.exportCsv,
      icon: _style.icons.csv,
      confirmLabel: widget.confirmLabel ?? _strings.edit.copy,
      confirmKey: const ValueKey('jsonCsvExport'),
      onConfirm: _csv.isEmpty
          ? null
          : () => Navigator.of(context).pop(_encode(preview: false)),
      settingsWidth: 320,
      style: _style,
      strings: _strings,
      note: [
        '$count ${count == 1 ? _strings.item : _strings.items}',
        if (count > _previewItems) _strings.edit.previewFirst(_previewItems),
      ].join(', '),
      noteKey: const ValueKey('jsonCsvCount'),
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JsonDialogHeading(_strings.csvDelimiter, style: _style),
          _DelimiterMenu(
            value: _format.delimiter,
            onChanged: (delimiter) =>
                _setFormat(_format.copyWith(delimiter: () => delimiter)),
            style: _style,
            strings: _strings,
          ),
          const SizedBox(height: 12),
          JsonDialogCheckRow(
            key: const ValueKey('jsonCsvHeader'),
            label: _strings.csvHeader,
            value: _format.hasHeader,
            onChanged: () =>
                _setFormat(_format.copyWith(hasHeader: !_format.hasHeader)),
            style: _style,
          ),
          JsonDialogCheckRow(
            key: const ValueKey('jsonCsvNested'),
            label: _strings.csvNestedColumns,
            value: _format.nestedKeys,
            onChanged: () =>
                _setFormat(_format.copyWith(nestedKeys: !_format.nestedKeys)),
            style: _style,
          ),
        ],
      ),
      preview: LayoutBuilder(
        builder: (context, constraints) => Scrollbar(
          controller: _vertical,
          child: SingleChildScrollView(
            controller: _vertical,
            child: Scrollbar(
              controller: _horizontal,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    minHeight: constraints.maxHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      drawableText(shown),
                      key: const ValueKey('jsonCsvPreview'),
                      textDirection: TextDirection.ltr,
                      style: _style.stringTextStyle.copyWith(
                        color: text.color,
                        height: 1.5,
                      ),
                    ),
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

/// Opens the export window for [node] and copies what it returns.
///
/// Returns the copied text, or `null` when the user cancelled or copying
/// failed; [onFailed] tells the two apart.
Future<String?> exportJsonCsvToClipboard(
  BuildContext context, {
  required JsonDocument document,
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required VoidCallback onFailed,
}) async {
  final csv = await showJsonCsvExportDialog(
    context,
    document: document,
    node: node,
    style: style,
    strings: strings,
  );
  if (csv == null) return null;
  try {
    await Clipboard.setData(ClipboardData(text: csv));
  } catch (_) {
    onFailed();
    return null;
  }
  return csv;
}
