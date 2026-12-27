import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_duration.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'chrome/json_stepper_field.dart';

/// The duration in [value] as [format] stores it, or `null` when there is
/// none.
///
/// Text needs no [format], because `PT1H30M` says that it is a duration.
@internal
JsonDurationParts? readJsonDuration(Object? value, JsonDurationFormat? format) {
  if (value is String) return JsonDurationParts.tryParse(value);
  if (format == null || format == JsonDurationFormat.iso8601) return null;
  return switch (format.decode(value)) {
    final duration? => JsonDurationParts.fromDuration(duration),
    null => null,
  };
}

/// Lets the user change a duration unit by unit.
///
/// Returns the new value in [format], or `null` when the user cancels or
/// changes nothing.
@internal
Future<Object?> showJsonDurationPicker(
  BuildContext context, {
  required JsonDurationParts initial,
  required JsonDurationFormat format,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
}) => showDialog<Object>(
  context: context,
  builder: (_) => _JsonDurationDialog(
    initial: initial,
    format: format,
    style: style,
    strings: strings,
  ),
);

class _JsonDurationDialog extends StatefulWidget {
  const _JsonDurationDialog({
    required this.initial,
    required this.format,
    required this.style,
    required this.strings,
  });

  final JsonDurationParts initial;
  final JsonDurationFormat format;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonDurationDialog> createState() => _JsonDurationDialogState();
}

enum _Unit { years, months, days, hours, minutes, seconds }

class _JsonDurationDialogState extends State<_JsonDurationDialog> {
  late final Map<_Unit, TextEditingController> _fields;

  bool get _isText => widget.format == JsonDurationFormat.iso8601;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _fields = {
      // Only text can hold these, as they have no fixed length.
      if (_isText) ...{
        _Unit.years: TextEditingController(text: '${initial.years}'),
        _Unit.months: TextEditingController(text: '${initial.months}'),
      },
      _Unit.days: TextEditingController(text: '${initial.days}'),
      _Unit.hours: TextEditingController(text: '${initial.hours}'),
      _Unit.minutes: TextEditingController(text: '${initial.minutes}'),
      _Unit.seconds: TextEditingController(text: initial.seconds),
    };
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  int _read(_Unit unit) => int.tryParse(_fields[unit]?.text ?? '') ?? 0;

  JsonDurationParts get _parts => JsonDurationParts(
    isNegative: widget.initial.isNegative,
    years: _read(_Unit.years),
    months: _read(_Unit.months),
    days: _read(_Unit.days),
    hours: _read(_Unit.hours),
    minutes: _read(_Unit.minutes),
    seconds: JsonDurationParts.cleanSeconds(_fields[_Unit.seconds]!.text),
  );

  /// The value for [parts], or `null` when it is too long for a number.
  Object? _encode(JsonDurationParts parts) {
    if (_isText) return parts.toIso8601();
    final duration = parts.toDuration();
    return duration == null ? null : widget.format.encode(duration);
  }

  void _step(_Unit unit, int delta) {
    final field = _fields[unit]!;
    final [whole, ...fraction] = field.text.replaceFirst(',', '.').split('.');
    final next = (int.tryParse(whole) ?? 0) + delta;
    if (next < 0 || next > 999999999) return;
    final text = [next, ...fraction].join('.');
    setState(
      () => field.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
  }

  void _submit() {
    final parts = _parts;
    final result = _encode(parts);
    if (result == null) return;
    // Keeps the value as it was written, such as `P1W`, when nothing changed.
    final changed = parts.toIso8601() != widget.initial.toIso8601();
    Navigator.of(context).pop(changed ? result : null);
  }

  String _unitLabel(_Unit unit) {
    final edit = widget.strings.edit;
    return switch (unit) {
      _Unit.years => edit.yearsLabel,
      _Unit.months => edit.monthsLabel,
      _Unit.days => edit.daysLabel,
      _Unit.hours => edit.hoursLabel,
      _Unit.minutes => edit.minutesLabel,
      _Unit.seconds => edit.secondsLabel,
    };
  }

  String get _formatLabel {
    final edit = widget.strings.edit;
    return switch (widget.format) {
      JsonDurationFormat.iso8601 => 'ISO 8601',
      JsonDurationFormat.days => edit.daysLabel,
      JsonDurationFormat.hours => edit.hoursLabel,
      JsonDurationFormat.minutes => edit.minutesLabel,
      JsonDurationFormat.seconds => edit.secondsLabel,
      JsonDurationFormat.milliseconds => edit.millisecondsLabel,
      JsonDurationFormat.microseconds => edit.microsecondsLabel,
    };
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final edit = widget.strings.edit;
    final metrics = style.metrics;
    final palette = style.palette;
    final chrome = JsonEditorChromeMetrics.from(metrics);
    final foreground = palette.foreground ?? palette.bracket;
    final code = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      color: foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final caption = TextStyle(
      fontSize: chrome.secondaryFontSize,
      color: foreground.withValues(alpha: 0.72),
    );
    final parts = _parts;
    final result = _encode(parts);

    Widget field(_Unit unit) => JsonStepperField(
      fieldKey: ValueKey('jsonDurationPicker-${unit.name}'),
      controller: _fields[unit]!,
      label: _unitLabel(unit),
      increaseLabel: edit.increase(_unitLabel(unit)),
      decreaseLabel: edit.decrease(_unitLabel(unit)),
      keyboardType: unit == _Unit.seconds
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(
            unit == _Unit.seconds ? r'^\d{0,9}(?:[.,]\d{0,30})?' : r'^\d{0,9}',
          ),
        ),
      ],
      textStyle: code,
      style: style,
      onStep: (delta) => _step(unit, delta),
      onChanged: () => setState(() {}),
      onSubmitted: _submit,
    );

    final units = _fields.keys.toList();
    return JsonEditorDialog(
      dialogKey: const ValueKey('jsonDurationPicker'),
      style: style,
      strings: widget.strings,
      title: edit.pickDuration,
      icon: style.icons.durationPicker,
      onClose: () => Navigator.of(context).pop(),
      maxWidth: 400,
      minWidth: 280,
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(end: 4, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: foreground.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result == null ? edit.durationTooLong : '$result',
                    key: const ValueKey('jsonDurationPickerResult'),
                    textDirection: TextDirection.ltr,
                    style: code.copyWith(
                      color: result == null
                          ? palette.error ?? Theme.of(context).colorScheme.error
                          : _isText
                          ? palette.string
                          : palette.number,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${edit.storedAs(_formatLabel)}  ·  ${parts.label}',
                    style: caption,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                // As many fields in a row as their labels leave room for.
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final width = constraints.maxWidth / scale;
                final columns = width < 200
                    ? 1
                    : _isText && width >= 330
                    ? 3
                    : 2;
                return Column(
                  children: [
                    for (var row = 0; row < units.length; row += columns) ...[
                      if (row > 0) const SizedBox(height: 14),
                      Row(
                        children: [
                          for (
                            var i = row;
                            i < math.min(row + columns, units.length);
                            i++
                          ) ...[
                            if (i > row) const SizedBox(width: 8),
                            Expanded(child: field(units[i])),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        JsonEditorDialogAction(
          label: edit.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        JsonEditorDialogAction(
          key: const ValueKey('jsonDurationPickerApply'),
          label: edit.apply,
          variant: JsonEditorButtonVariant.primary,
          onPressed: result == null ? null : _submit,
        ),
      ],
    );
  }
}
