import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_editing_target.dart';
import '../core/json_node.dart';
import '../core/json_number.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_edit_strings.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_icons.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'chrome/json_editor_notice.dart';
import 'chrome/json_value_picker.dart';
import 'json_tree_slot_builders.dart';
import 'json_value_chooser.dart';
import 'json_value_typing.dart';

/// Maximum number of characters a value may have before the inline editor
/// switches to the modal editor.
@internal
const int kMaxInlineEditChars = 256;

/// The six JSON kinds the node editor can produce.
const List<JsonNodeKind> _editableKinds = [
  JsonNodeKind.string,
  JsonNodeKind.number,
  JsonNodeKind.boolean,
  JsonNodeKind.nullValue,
  JsonNodeKind.object,
  JsonNodeKind.array,
];

/// A required-property suggestion for the modal editor: tapping its chip
/// fills the key field and seeds type/value from the property schema.
@internal
typedef JsonTreeRequiredHint = ({String key, JsonNodeKind kind, Object? value});

/// Shows the modal node editor as a dialog or bottom sheet.
///
/// [submit] applies the draft and returns a localized error message when the
/// edit is rejected. When it returns `null` the editor closes itself.
@internal
Future<void> showJsonTreeNodeEditor({
  required BuildContext context,
  required JsonNode? node,
  required bool isNewNode,
  required JsonTreeEditDraft initial,
  required String? Function(JsonTreeEditDraft draft) validate,
  required String? Function(JsonTreeEditDraft draft) submit,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required bool bottomSheet,
  JsonTreeValueEditorBuilder? valueEditorBuilder,
  bool showKeyField = false,
  bool keyEditable = true,
  bool typeEditable = true,
  bool valueEditable = true,
  JsonTreeEditField? autofocusField,
  List<Object?>? enumValues,
  List<JsonTreeRequiredHint>? requiredHints,
  JsonValueChooser? Function(String text)? chooserFor,
}) async {
  Widget buildEditor(BuildContext routeContext) {
    final details = JsonTreeValueEditorDetails(
      node: node,
      isNewNode: isNewNode,
      initial: initial,
      validate: validate,
      submit: (draft) {
        final error = submit(draft);
        if (error == null && routeContext.mounted) {
          Navigator.of(routeContext).pop();
        }
        return error;
      },
      cancel: () => Navigator.of(routeContext).maybePop(),
      style: style,
      strings: strings,
    );
    return JsonTreeNodeEditor(
      key: const ValueKey('jsonTreeNodeEditor'),
      details: details,
      valueEditorBuilder: valueEditorBuilder,
      showKeyField: showKeyField,
      keyEditable: keyEditable,
      typeEditable: typeEditable,
      valueEditable: valueEditable,
      autofocusField: autofocusField,
      enumValues: enumValues,
      requiredHints: requiredHints,
      chooserFor: chooserFor,
    );
  }

  final scheme = Theme.of(context).colorScheme;
  final background = style.palette.background ?? scheme.surface;

  if (bottomSheet) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(style.metrics.borderRadius + 6),
        ),
      ),
      builder: (sheetContext) => Padding(
        key: const ValueKey('jsonTreeNodeEditorSheet'),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: buildEditor(sheetContext),
          ),
        ),
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => JsonEditorDialog(
      dialogKey: const ValueKey('jsonTreeNodeEditorDialog'),
      style: style,
      strings: strings,
      maxWidth: 520,
      minWidth: 280,
      maxHeightFactor: 0.8,
      body: buildEditor(dialogContext),
    ),
  );
}

/// Modal form that edits a node's key, type, and value.
///
/// The form is rendered inside a dialog or bottom sheet by
/// [showJsonTreeNodeEditor] and can be wrapped or replaced through a
/// [JsonTreeValueEditorBuilder].
@internal
class JsonTreeNodeEditor extends StatefulWidget {
  /// Creates a node editor for [details].
  const JsonTreeNodeEditor({
    super.key,
    required this.details,
    this.valueEditorBuilder,
    this.showKeyField = false,
    this.keyEditable = true,
    this.typeEditable = true,
    this.valueEditable = true,
    this.autofocusField,
    this.enumValues,
    this.requiredHints,
    this.chooserFor,
  });

  /// Public callbacks and metadata passed to the value editor builder.
  final JsonTreeValueEditorDetails details;

  /// Optional customization of the editor body.
  final JsonTreeValueEditorBuilder? valueEditorBuilder;

  /// Whether the object property key field is shown.
  final bool showKeyField;

  /// Whether the key field accepts input.
  final bool keyEditable;

  /// Whether the type selector is shown and accepts input.
  final bool typeEditable;

  /// Whether the value input accepts input.
  final bool valueEditable;

  /// Field to focus when the editor opens.
  final JsonTreeEditField? autofocusField;

  /// Schema `enum` values for the edited value, offered as choice chips.
  final List<Object?>? enumValues;

  /// Missing required-property suggestions for new nodes.
  final List<JsonTreeRequiredHint>? requiredHints;

  /// The picker for the text of an existing node, while its type is the same.
  final JsonValueChooser? Function(String text)? chooserFor;

  @override
  State<JsonTreeNodeEditor> createState() => _JsonTreeNodeEditorState();
}

class _JsonTreeNodeEditorState extends State<JsonTreeNodeEditor> {
  late final TextEditingController _keyController;
  late final TextEditingController _valueController;
  late JsonNodeKind _kind;
  late bool _boolean;
  String? _keyError;
  String? _valueError;
  String? _error;

  JsonEditorEditStrings get _edit => widget.details.strings.edit;

  JsonEditorStyle get _style => widget.details.style;

  @override
  void initState() {
    super.initState();
    final initial = widget.details.initial;
    _kind = initial.kind;
    _keyController = TextEditingController(
      text: drawableText(initial.key ?? ''),
    );
    _valueController = TextEditingController(
      text: drawableText(_textFor(initial.kind, initial.exactValue)),
    );
    _boolean = initial.value is bool ? initial.value! as bool : false;
  }

  @override
  void dispose() {
    _keyController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  String _textFor(JsonNodeKind kind, Object? value) => switch (kind) {
    JsonNodeKind.string => value is String ? value : '',
    JsonNodeKind.number => value == null ? '' : '$value',
    _ => '',
  };

  /// What [controller] says, or [initial] when that is what it still shows.
  static String _typed(TextEditingController controller, Object? initial) =>
      initial is String && controller.text == drawableText(initial)
      ? initial
      : controller.text;

  JsonTreeEditDraft _draft() => JsonTreeEditDraft(
    key: widget.showKeyField
        ? _typed(_keyController, widget.details.initial.key)
        : null,
    kind: _kind,
    value: switch (_kind) {
      JsonNodeKind.string => _typed(
        _valueController,
        widget.details.initial.exactValue,
      ),
      JsonNodeKind.number => parseJsonNumber(_valueController.text),
      JsonNodeKind.boolean => _boolean,
      _ => null,
    },
  );

  void _onKeyChanged(String _) {
    if (_keyError == null) return;
    setState(() => _keyError = null);
  }

  void _onNumberChanged(String text) {
    // Also shows or hides the picker for the new number.
    setState(
      () => _valueError = parseJsonNumber(text) == null
          ? _edit.invalidNumber
          : null,
    );
  }

  void _onValueChanged(String _) {
    // Picker buttons track whether the current text parses.
    setState(() => _valueError = null);
  }

  /// Enum candidates compatible with the currently selected kind.
  List<Object?> _enumCandidates() {
    final values = widget.enumValues;
    if (values == null || values.isEmpty || _kind == JsonNodeKind.boolean) {
      return const [];
    }
    return [
      for (final value in values)
        if ((_kind == JsonNodeKind.string && value is String) ||
            (_kind == JsonNodeKind.number && value is num))
          value,
    ];
  }

  void _applyEnumValue(Object? value) {
    setState(() {
      _valueController.text = value is String ? value : '$value';
      _valueError = null;
    });
  }

  void _applyRequiredHint(JsonTreeRequiredHint hint) {
    _selectKind(hint.kind);
    setState(() {
      _keyController.text = hint.key;
      _keyError = null;
      _valueError = null;
      switch (hint.kind) {
        case JsonNodeKind.string:
          _valueController.text = hint.value is String
              ? hint.value as String
              : '';
        case JsonNodeKind.number:
          _valueController.text = hint.value is num ? '${hint.value}' : '0';
        case JsonNodeKind.boolean:
          _boolean = hint.value == true;
        default:
          _valueController.text = '';
      }
    });
  }

  /// The picker for the text of the value field, or `null`.
  JsonValueChooser? get _chooser {
    if (!widget.valueEditable) return null;
    final text = _valueController.text;
    return _kind == widget.details.node?.kind
        ? widget.chooserFor?.call(text)
        : JsonValueChooser.of(text);
  }

  Future<void> _pick(JsonValueChooser chooser) async {
    final value = _valueController.text;
    final kind = _kind;
    final picked = await chooser.pick(
      context,
      style: _style,
      strings: widget.details.strings,
    );
    if (!mounted ||
        !widget.valueEditable ||
        _kind != kind ||
        _valueController.text != value ||
        picked == null) {
      return;
    }
    _valueController.text = '$picked';
    _onValueChanged(_valueController.text);
  }

  void _selectKind(JsonNodeKind kind) {
    if (kind == _kind) return;
    final previous = _kind;
    final text = switch (kind) {
      JsonNodeKind.string => switch (previous) {
        JsonNodeKind.number => _valueController.text,
        JsonNodeKind.boolean => '$_boolean',
        _ => '',
      },
      JsonNodeKind.number => switch (previous) {
        JsonNodeKind.string
            when parseJsonNumber(_valueController.text) != null =>
          _valueController.text,
        JsonNodeKind.boolean => _boolean ? '1' : '0',
        _ => '0',
      },
      _ => '',
    };
    final boolean = switch (kind) {
      JsonNodeKind.boolean => switch (previous) {
        JsonNodeKind.number =>
          plainScalar(parseJsonNumber(_valueController.text)) != 0,
        JsonNodeKind.string => _valueController.text == 'true',
        _ => _boolean,
      },
      _ => _boolean,
    };
    setState(() {
      _kind = kind;
      _boolean = boolean;
      _valueController.text = text;
      _keyError = null;
      _valueError = null;
      _error = null;
    });
  }

  void _showError(JsonTreeEditDraft draft, String message) {
    if (!mounted) return;
    setState(() {
      if (widget.showKeyField && draft.key != widget.details.initial.key) {
        _keyError = message;
      } else {
        _error = message;
      }
    });
  }

  void _save() {
    final draft = _draft();
    if (_kind == JsonNodeKind.number &&
        parseJsonNumber(_valueController.text) == null) {
      setState(() => _valueError = _edit.invalidNumber);
      return;
    }
    setState(() {
      _keyError = null;
      _valueError = null;
      _error = null;
    });
    final validation = widget.details.validate(draft);
    if (validation != null) {
      _showError(draft, validation);
      return;
    }
    final error = widget.details.submit(draft);
    if (error != null) _showError(draft, error);
  }

  IconData _kindIcon(JsonEditorIcons icons, JsonNodeKind kind) =>
      switch (kind) {
        JsonNodeKind.string => icons.typeString,
        JsonNodeKind.number => icons.typeNumber,
        JsonNodeKind.boolean => icons.typeBoolean,
        JsonNodeKind.nullValue => icons.typeNull,
        JsonNodeKind.object => icons.typeObject,
        JsonNodeKind.array => icons.typeArray,
        JsonNodeKind.circularReference => icons.typeObject,
        JsonNodeKind.closingBracket => icons.typeNull,
      };

  @override
  Widget build(BuildContext context) {
    final defaultEditor = _buildForm(context);
    final builder = widget.valueEditorBuilder;
    if (builder == null) return defaultEditor;
    return builder(context, widget.details, defaultEditor);
  }

  Widget _buildForm(BuildContext context) {
    final strings = widget.details.strings;
    final edit = strings.edit;
    final style = _style;
    final metrics = style.metrics;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.7);
    final textStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      color: foreground,
    );
    final autofocusKey =
        widget.autofocusField == JsonTreeEditField.key && widget.showKeyField;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape): widget.details.cancel,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(style.icons.edit, size: 18, color: foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.details.isNewNode
                      ? edit.newNodeTitle
                      : edit.editNodeTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: style.metrics.fontSize + 0.5,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
              JsonEditorIconButton(
                icon: style.icons.closeSearch,
                tooltip: strings.close,
                onPressed: widget.details.cancel,
                style: style,
              ),
            ],
          ),
          Divider(height: 16, color: foreground.withValues(alpha: 0.14)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.only(end: 4, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showKeyField) ...[
                    TextField(
                      key: const ValueKey('jsonTreeNodeEditorKeyField'),
                      controller: _keyController,
                      enabled: widget.keyEditable,
                      autofocus: autofocusKey,
                      style: textStyle,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: edit.keyLabel,
                        errorText: _keyError,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: _onKeyChanged,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.showKeyField && widget.details.isNewNode)
                    _buildRequiredHints(textStyle),
                  if (widget.typeEditable) ...[
                    DropdownMenu<JsonNodeKind>(
                      key: const ValueKey('jsonTreeNodeEditorTypeSelector'),
                      initialSelection: _kind,
                      label: Text(edit.typeLabel),
                      leadingIcon: Icon(_kindIcon(style.icons, _kind)),
                      expandedInsets: EdgeInsets.zero,
                      requestFocusOnTap: false,
                      enableFilter: false,
                      menuHeight: 320,
                      textStyle: textStyle,
                      inputDecorationTheme: const InputDecorationTheme(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      dropdownMenuEntries: [
                        for (final kind in _editableKinds)
                          DropdownMenuEntry(
                            value: kind,
                            label: edit.typeName(kind),
                            leadingIcon: Icon(_kindIcon(style.icons, kind)),
                          ),
                      ],
                      onSelected: (kind) {
                        if (kind != null) _selectKind(kind);
                      },
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    Row(
                      children: [
                        Icon(
                          _kindIcon(style.icons, _kind),
                          size: 18,
                          color: muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${edit.typeLabel}: ${edit.typeName(_kind)}',
                          style: textStyle.copyWith(color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildValueInput(context, textStyle),
                  _buildEnumChips(textStyle),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _buildErrorBanner(context, _error!),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              JsonEditorButton(
                key: const ValueKey('jsonTreeNodeEditorCancel'),
                label: edit.cancel,
                variant: JsonEditorButtonVariant.outline,
                labelMode: JsonEditorButtonLabelMode.always,
                onPressed: widget.details.cancel,
                style: style,
              ),
              JsonEditorButton(
                key: const ValueKey('jsonTreeNodeEditorSave'),
                label: edit.save,
                labelMode: JsonEditorButtonLabelMode.always,
                variant: JsonEditorButtonVariant.primary,
                onPressed: _save,
                style: style,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRequiredHints(TextStyle textStyle) {
    final hints = widget.requiredHints;
    if (hints == null || hints.isEmpty || !widget.keyEditable) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        key: const ValueKey('jsonTreeNodeEditorRequiredHints'),
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final hint in hints)
            ActionChip(
              label: Text('+${hint.key}', style: textStyle),
              visualDensity: VisualDensity.compact,
              onPressed: () => _applyRequiredHint(hint),
            ),
        ],
      ),
    );
  }

  Widget _buildEnumChips(TextStyle textStyle) {
    if (!widget.valueEditable) return const SizedBox.shrink();
    final candidates = _enumCandidates();
    if (candidates.isEmpty) return const SizedBox.shrink();
    final muted = textStyle.color!.withValues(alpha: 0.7);
    if (candidates.length > kJsonValuePickerMenuLimit) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Builder(
            builder: (context) => JsonEditorButton(
              key: const ValueKey('jsonTreeNodeEditorEnumButton'),
              label: _edit.allowedValues,
              trailingIcon: widget.details.style.icons.expanded,
              variant: JsonEditorButtonVariant.outline,
              labelMode: JsonEditorButtonLabelMode.always,
              style: widget.details.style,
              onPressed: () => unawaited(_pickEnumValue(context, candidates)),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _edit.allowedValues,
            style: textStyle.copyWith(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            key: const ValueKey('jsonTreeNodeEditorEnumChips'),
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final candidate in candidates)
                ChoiceChip(
                  label: Text(candidate is String ? candidate : '$candidate'),
                  selected: _isEnumSelected(candidate),
                  onSelected: (_) => _applyEnumValue(candidate),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickEnumValue(
    BuildContext context,
    List<Object?> candidates,
  ) async {
    final box = context.findRenderObject()! as RenderBox;
    final picked = await showJsonValuePicker(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      values: candidates,
      current: candidates.where(_isEnumSelected).firstOrNull,
      style: widget.details.style,
      strings: widget.details.strings,
    );
    if (picked != null && mounted) _applyEnumValue(picked);
  }

  bool _isEnumSelected(Object? candidate) {
    if (_kind == JsonNodeKind.string) {
      return _valueController.text == candidate;
    }
    if (_kind == JsonNodeKind.number) {
      return plainScalar(parseJsonNumber(_valueController.text)) == candidate;
    }
    return false;
  }

  /// [field] with a button for its picker, when its value has one.
  ///
  /// The field keeps its place in the tree, and with it the focus, when the
  /// button comes and goes.
  Widget _withChooser(Widget field) {
    final chooser = _chooser;
    final foreground = _style.palette.foreground ?? _style.palette.bracket;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: field),
        if (chooser != null) ...[
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: IconButton(
              key: ValueKey('jsonTreeNodeEditor${chooser.kind.id}Button'),
              tooltip: chooser.label(widget.details.strings),
              onPressed: () => _pick(chooser),
              icon: chooser.color == null
                  ? Icon(chooser.icon(_style), size: 20)
                  : Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: chooser.color!.color,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: foreground.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildValueInput(BuildContext context, TextStyle textStyle) {
    final edit = _edit;
    final muted = textStyle.color!.withValues(alpha: 0.7);
    final autofocusValue =
        !widget.showKeyField || widget.autofocusField != JsonTreeEditField.key;
    switch (_kind) {
      case JsonNodeKind.string:
        return _withChooser(
          TextField(
            key: const ValueKey('jsonTreeNodeEditorValueField'),
            controller: _valueController,
            enabled: widget.valueEditable,
            autofocus: autofocusValue,
            style: textStyle,
            minLines: 1,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              labelText: edit.valueLabel,
              hintText: edit.valuePlaceholderHint,
              errorText: _valueError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: _onValueChanged,
          ),
        );
      case JsonNodeKind.number:
        return _withChooser(
          TextField(
            key: const ValueKey('jsonTreeNodeEditorValueField'),
            controller: _valueController,
            enabled: widget.valueEditable,
            autofocus: autofocusValue,
            style: textStyle,
            textInputAction: TextInputAction.done,
            keyboardType: const TextInputType.numberWithOptions(
              signed: true,
              decimal: true,
            ),
            decoration: InputDecoration(
              labelText: edit.valueLabel,
              errorText: _valueError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: _onNumberChanged,
            onSubmitted: (_) => _save(),
          ),
        );
      case JsonNodeKind.boolean:
        return SwitchListTile(
          key: const ValueKey('jsonTreeNodeEditorValueField'),
          contentPadding: EdgeInsets.zero,
          secondary: Icon(
            widget.details.style.icons.typeBoolean,
            size: 20,
            color: muted,
          ),
          title: Text(edit.valueLabel, style: textStyle),
          value: _boolean,
          onChanged: widget.valueEditable
              ? (value) => setState(() => _boolean = value)
              : null,
        );
      case JsonNodeKind.nullValue:
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        final node = widget.details.node;
        final existingCollection =
            !widget.details.isNewNode &&
            node != null &&
            node.kind == _kind &&
            node.childCount > 0;
        final childCount = node?.childCount ?? 0;
        final childLabel = widget.details.strings.childrenLabel(
          isObject: _kind == JsonNodeKind.object,
          count: childCount,
        );
        final summary = switch (_kind) {
          JsonNodeKind.object =>
            existingCollection ? '{ $childCount $childLabel }' : '{}',
          JsonNodeKind.array =>
            existingCollection ? '[ $childCount $childLabel ]' : '[]',
          _ => 'null',
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(summary, style: textStyle.copyWith(color: muted)),
        );
      case JsonNodeKind.circularReference:
      case JsonNodeKind.closingBracket:
        return const SizedBox.shrink();
    }
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    return JsonEditorNotice(
      key: const ValueKey('jsonTreeNodeEditorError'),
      message: message,
      severity: JsonEditorNoticeSeverity.error,
      style: _style,
    );
  }
}
