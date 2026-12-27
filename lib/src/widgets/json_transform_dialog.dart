import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/json_transform.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_menu_button.dart';
import 'json_code.dart';
import 'json_value_typing.dart';

/// Lets the user filter, sort, and reshape the array or object [node] of
/// [document], with a preview of the result.
///
/// Returns the transform, or `null` when the user cancels. Nothing is
/// changed yet; pass the result to `JsonDocumentController.transform`:
///
/// ```dart
/// final transform = await showJsonTransformDialog(
///   context,
///   document: controller.document,
///   node: users,
/// );
/// if (transform != null) controller.transform(users.id, transform);
/// ```
///
/// Tree and Table open it from their toolbar and menus when they are
/// editable.
Future<JsonTransform?> showJsonTransformDialog(
  BuildContext context, {
  required JsonDocument document,
  required JsonNode node,
  JsonEditorStyle? style,
  JsonEditorStrings? strings,
}) {
  final resolved = JsonEditorTheme.resolve(context, style: style);
  final labels =
      strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;
  return showDialog<JsonTransform>(
    context: context,
    builder: (_) => _JsonTransformDialog(
      document: document,
      node: node,
      style: resolved,
      strings: labels,
    ),
  );
}

enum _Operator {
  equal('=', '=='),
  notEqual('≠', '!='),
  less('<', '<'),
  lessOrEqual('≤', '<='),
  greater('>', '>'),
  greaterOrEqual('≥', '>='),
  contains('', ''),
  exists('', ''),
  missing('', '');

  const _Operator(this.sign, this.code);

  final String sign;
  final String code;

  bool get needsValue => this != exists && this != missing;

  String label(JsonEditorStrings strings) => switch (this) {
    contains => strings.edit.operatorContains,
    exists => strings.edit.operatorExists,
    missing => strings.edit.operatorMissing,
    _ => sign,
  };
}

/// One row of the filter.
class _Condition {
  _Condition(this.field);

  JsonItemField field;
  _Operator operator = _Operator.equal;
  final TextEditingController value = TextEditingController();
  final FocusNode focus = FocusNode();

  void dispose() {
    value.dispose();
    focus.dispose();
  }

  /// The condition as a JSONPath filter, or `null` while the value is
  /// missing.
  String? get filter {
    final path = jsonItemPath(field.path);
    switch (operator) {
      case _Operator.exists:
        return path;
      case _Operator.missing:
        return '!$path';
      case _:
    }
    final text = value.text.trim();
    if (text.isEmpty) return null;
    if (operator == _Operator.contains) {
      return 'search($path, ${jsonEncode(RegExp.escape(text))})';
    }
    return '$path ${operator.code} ${_literal(text)}';
  }

  /// [text] as a value of the kind the field has: `10` is a number for a
  /// number field and text for a text field. Quotes always make it text.
  String _literal(String text) {
    if (text.length > 1 && text.startsWith('"') && text.endsWith('"')) {
      try {
        return jsonEncode(jsonDecode(text));
      } on FormatException {
        return jsonEncode(text);
      }
    }
    final kind = switch (text) {
      'true' || 'false' => JsonNodeKind.boolean,
      'null' => JsonNodeKind.nullValue,
      _ when parseJsonNumber(text) != null => JsonNodeKind.number,
      _ => null,
    };
    return kind != null &&
            (field.kinds.contains(kind) ||
                kind == JsonNodeKind.nullValue ||
                !field.kinds.contains(JsonNodeKind.string))
        ? text
        : jsonEncode(text);
  }
}

class _JsonTransformDialog extends StatefulWidget {
  const _JsonTransformDialog({
    required this.document,
    required this.node,
    required this.style,
    required this.strings,
  });

  final JsonDocument document;
  final JsonNode node;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonTransformDialog> createState() => _JsonTransformDialogState();
}

class _JsonTransformDialogState extends State<_JsonTransformDialog> {
  /// Items the preview shows; the rest is only counted.
  static const _previewItems = 100;

  final _preview = JsonDocumentController(maxHistoryEntries: 0);
  final _text = TextEditingController();
  final _conditions = <_Condition>[];
  late final List<JsonItemField> _fields = jsonItemFields(
    widget.document,
    widget.node,
  );

  /// Fields to keep. A field in an object that is kept is kept with it.
  late final Set<JsonItemField> _kept = {..._topFields};

  bool _asText = false;
  JsonItemField? _sortBy;
  bool _descending = false;
  bool _valuesOnly = false;
  JsonTransformResult? _result;
  String? _error;
  Timer? _debounce;

  JsonEditorStrings get _strings => widget.strings;
  JsonEditorStyle get _style => widget.style;

  Iterable<JsonItemField> get _topFields =>
      _fields.where((field) => field.path.length == 1);

  /// Fields a condition or the sorting can use.
  List<JsonItemField> get _comparable {
    final scalars = [
      for (final field in _fields)
        if (!field.isCollection) field,
    ];
    return scalars.isEmpty ? _fields : scalars;
  }

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final condition in _conditions) {
      condition.dispose();
    }
    _text.dispose();
    _preview.dispose();
    super.dispose();
  }

  bool get _keepsAll => _kept.containsAll(_topFields);

  JsonTransform get _transform {
    final filter = _asText
        ? _text.text.trim()
        : [for (final condition in _conditions) ?condition.filter].join(' && ');
    final fields = _keepsAll
        ? null
        : [
            for (final field in _fields)
              if (_kept.contains(field)) field.path,
          ];
    return JsonTransform(
      filter: filter.isEmpty ? null : filter,
      sortBy: _sortBy?.path,
      descending: _descending,
      fields: fields,
      valuesOnly: _valuesOnly && fields?.length == 1,
    );
  }

  /// Shows the result of what is chosen now.
  void _run() {
    try {
      final result = _transform.applyTo(
        widget.document,
        widget.node,
        maxItems: _previewItems,
      );
      _preview.loadValue(result.value);
      _result = result;
      _error = null;
    } on FormatException catch (error) {
      _error = error.message;
    }
  }

  void _changed() {
    _debounce?.cancel();
    if (widget.node.childCount <= 2000) {
      setState(_run);
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 200), () => setState(_run));
  }

  void _apply() {
    final transform = _transform;
    _debounce?.cancel();
    setState(_run);
    if (_error != null || transform.isEmpty) return;
    Navigator.of(context).pop(transform);
  }

  void _addCondition() {
    final used = {for (final condition in _conditions) condition.field};
    final condition = _Condition(
      _comparable.firstWhere(
        (field) => !used.contains(field),
        orElse: () => _comparable.first,
      ),
    );
    setState(() => _conditions.add(condition));
    condition.focus.requestFocus();
  }

  void _toggleText() {
    if (!_asText) _text.text = _transform.filter ?? '';
    _asText = !_asText;
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final edit = _strings.edit;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760;
    final height = math.max(
      200.0,
      math.min(size.height * 0.85 - 150, wide ? 520.0 : 2000.0),
    );
    return Theme(
      data: jsonEditorMaterialTheme(context, _style),
      child: Builder(
        builder: (context) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, control: true):
                _apply,
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): _apply,
          },
          child: JsonEditorDialog(
            title: edit.transform,
            icon: _style.icons.transform,
            maxWidth: 920,
            style: _style,
            strings: _strings,
            semanticLabel: edit.transform,
            onClose: () => Navigator.of(context).pop(),
            actions: [
              JsonEditorDialogAction(
                label: edit.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              JsonEditorDialogAction(
                key: const ValueKey('jsonTransformApply'),
                label: edit.apply,
                variant: JsonEditorButtonVariant.primary,
                onPressed: _error != null || _transform.isEmpty ? null : _apply,
              ),
            ],
            body: wide
                ? SizedBox(
                    height: height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 400,
                          child: SingleChildScrollView(
                            padding: const EdgeInsetsDirectional.only(end: 16),
                            child: _builder(context),
                          ),
                        ),
                        Expanded(child: _previewPane(context)),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _builder(context),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: math.min(280, height * 0.5),
                          child: _previewPane(context),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  TextStyle get _textStyle => TextStyle(
    fontSize: JsonEditorChromeMetrics.from(_style.metrics).fontSize,
    color: _style.palette.foreground ?? _style.palette.bracket,
  );

  Widget _heading(String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Semantics(
          header: true,
          child: Text(
            text,
            style: _textStyle.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: trailing,
          ),
        ),
      ],
    ),
  );

  Widget _builder(BuildContext context) {
    final edit = _strings.edit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          edit.transformFilter,
          trailing: JsonEditorButton(
            label: _asText ? edit.useConditions : edit.editAsJsonPath,
            labelMode: JsonEditorButtonLabelMode.always,
            ellipsize: true,
            onPressed: _toggleText,
            style: _style,
          ),
        ),
        if (_asText)
          TextField(
            key: const ValueKey('jsonTransformFilter'),
            controller: _text,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            minLines: 1,
            maxLines: 4,
            style: _style.stringTextStyle.copyWith(color: _textStyle.color),
            decoration: InputDecoration(
              hintText: '@.price < 10 && @.stock',
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _changed(),
          )
        else ...[
          for (final condition in _conditions) _conditionRow(condition),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: JsonEditorButton(
              label: edit.addCondition,
              icon: _style.icons.insert,
              variant: JsonEditorButtonVariant.outline,
              labelMode: JsonEditorButtonLabelMode.always,
              onPressed: _comparable.isEmpty ? null : _addCondition,
              style: _style,
            ),
          ),
        ],
        const SizedBox(height: 18),
        _heading(edit.sortBy),
        Row(
          children: [
            Expanded(
              child: _fieldMenu(
                key: const ValueKey('jsonTransformSortBy'),
                heading: edit.sortBy,
                value: _sortBy,
                none: edit.keepOrder,
                onSelected: (field) {
                  _sortBy = field;
                  _changed();
                },
              ),
            ),
            if (_sortBy != null) ...[
              const SizedBox(width: 6),
              JsonEditorButton(
                key: const ValueKey('jsonTransformDirection'),
                label: _descending ? edit.descending : edit.ascending,
                reserveLabels: [edit.ascending, edit.descending],
                icon: _descending
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                variant: JsonEditorButtonVariant.outline,
                labelMode: JsonEditorButtonLabelMode.always,
                onPressed: () {
                  _descending = !_descending;
                  _changed();
                },
                style: _style,
              ),
            ],
          ],
        ),
        if (_topFields.isNotEmpty) ...[
          const SizedBox(height: 18),
          _heading(edit.fields),
          _fieldList(),
        ],
      ],
    );
  }

  Widget _conditionRow(_Condition condition) {
    final edit = _strings.edit;
    return Padding(
      key: ObjectKey(condition),
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: _fieldMenu(
              heading: edit.transformFilter,
              value: condition.field,
              onSelected: (field) {
                condition.field = field!;
                _changed();
              },
            ),
          ),
          const SizedBox(width: 6),
          JsonEditorMenuButton(
            label: condition.operator.label(_strings),
            variant: JsonEditorButtonVariant.outline,
            labelMode: JsonEditorButtonLabelMode.always,
            style: _style,
            items: [
              for (final operator in _Operator.values)
                JsonEditorMenuItem(
                  label: operator.label(_strings),
                  selected: operator == condition.operator,
                  onInvoke: () {
                    condition.operator = operator;
                    _changed();
                  },
                ),
            ],
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 6,
            child: condition.operator.needsValue
                ? TextField(
                    controller: condition.value,
                    focusNode: condition.focus,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: _textStyle,
                    decoration: InputDecoration(
                      hintText: edit.valueLabel,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      isDense: true,
                    ),
                    onChanged: (_) => _changed(),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 2),
          JsonEditorIconButton(
            icon: _style.icons.closeSearch,
            tooltip: edit.removeCondition,
            onPressed: () {
              _conditions.remove(condition);
              _changed();
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => condition.dispose(),
              );
            },
            style: _style,
          ),
        ],
      ),
    );
  }

  String _labelOf(JsonItemField field) =>
      field.path.isEmpty ? _strings.edit.wholeItem : field.label;

  Widget _fieldMenu({
    Key? key,
    required String heading,
    required JsonItemField? value,
    required ValueChanged<JsonItemField?> onSelected,
    String? none,
  }) {
    final label = value == null ? none! : _labelOf(value);
    return JsonEditorMenuButton(
      key: key,
      label: label,
      tooltip: '$heading: $label',
      variant: JsonEditorButtonVariant.outline,
      labelMode: JsonEditorButtonLabelMode.always,
      fill: true,
      style: _style,
      itemsBuilder: (_) => [
        if (none != null)
          JsonEditorMenuItem(
            label: none,
            selected: value == null,
            onInvoke: () => onSelected(null),
          ),
        for (final field in _comparable)
          JsonEditorMenuItem(
            label: _labelOf(field),
            selected: identical(field, value),
            onInvoke: () => onSelected(field),
          ),
      ],
    );
  }

  /// The kept field [field] is part of, if any.
  bool _isInsideKept(JsonItemField field) =>
      _kept.any((kept) => _isInside(field, kept));

  static bool _isInside(JsonItemField field, JsonItemField outer) {
    if (field.path.length <= outer.path.length) return false;
    for (final (i, segment) in outer.path.indexed) {
      if (field.path[i] != segment) return false;
    }
    return true;
  }

  Widget _fieldList() {
    final edit = _strings.edit;
    final shown = [
      for (final field in _fields)
        if (field.path.isNotEmpty) field,
    ];
    final all = _keepsAll;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _checkRow(
          key: const ValueKey('jsonTransformAllFields'),
          label: edit.allFields,
          value: all
              ? true
              : _kept.isEmpty
              ? false
              : null,
          onChanged: () {
            _kept.clear();
            if (!all) _kept.addAll(_topFields);
            _changed();
          },
        ),
        for (final field in shown)
          if (_isInsideKept(field))
            _checkRow(
              label: '${field.path.last}',
              depth: field.path.length,
              value: true,
            )
          else
            _checkRow(
              label: '${field.path.last}',
              depth: field.path.length,
              value: _kept.contains(field),
              onChanged: () {
                if (!_kept.remove(field)) {
                  // Its own fields come with it.
                  _kept
                    ..removeWhere((kept) => _isInside(kept, field))
                    ..add(field);
                }
                _changed();
              },
            ),
        if (!all && _kept.length == 1) ...[
          const Divider(height: 13),
          _checkRow(
            key: const ValueKey('jsonTransformValuesOnly'),
            label: edit.valuesOnly,
            value: _valuesOnly,
            onChanged: () {
              _valuesOnly = !_valuesOnly;
              _changed();
            },
          ),
        ],
      ],
    );
  }

  Widget _checkRow({
    Key? key,
    required String label,
    required bool? value,
    int depth = 0,
    VoidCallback? onChanged,
  }) => MergeSemantics(
    key: key,
    child: InkWell(
      onTap: onChanged,
      borderRadius: BorderRadius.circular(6),
      excludeFromSemantics: true,
      canRequestFocus: false,
      child: SizedBox(
        height: math.max(28, _style.metrics.actionExtent + 6),
        child: Row(
          children: [
            SizedBox(width: depth * 18),
            Checkbox(
              value: value,
              tristate: value == null,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: onChanged == null ? null : (_) => onChanged(),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: onChanged == null
                    ? _textStyle.copyWith(
                        color: _textStyle.color!.withValues(alpha: 0.6),
                      )
                    : _textStyle,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _previewPane(BuildContext context) {
    final edit = _strings.edit;
    final foreground = _textStyle.color!;
    final result = _result;
    final note = [
      if (result != null)
        edit.previewCount(count: result.count, total: result.total),
      if (result != null && result.count > _previewItems)
        edit.previewFirst(_previewItems),
    ].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          edit.preview,
          trailing: Semantics(
            liveRegion: true,
            child: Text(
              note,
              key: const ValueKey('jsonTransformCount'),
              textAlign: TextAlign.end,
              style: _textStyle.copyWith(
                color: foreground.withValues(alpha: 0.75),
              ),
            ),
          ),
        ),
        Expanded(
          child: AnimatedOpacity(
            opacity: _error == null ? 1 : 0.45,
            duration: const Duration(milliseconds: 120),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border.all(color: foreground.withValues(alpha: 0.15)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: JsonCode.controlled(
                  document: _preview,
                  showToolbar: false,
                  showSearchBar: false,
                  showStatusBar: false,
                  style: _style,
                  strings: _strings,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
