import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'json_editor_value_display.dart';

/// The date and clock components of a supported ISO-style JSON string.
@internal
class JsonEditorDateTime {
  const JsonEditorDateTime._(this.date, this.separator, this.time, this.suffix);

  static final _pattern = RegExp(
    r'^(?:(\d{4})-(\d{2})-(\d{2})([Tt ])?)?'
    r'(?:(\d{2}):(\d{2})(:[0-5]\d(?:\.\d+)?)?'
    r'([Zz]|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?$',
  );

  /// Recognizes valid date, time, and combined strings without normalizing offsets.
  static JsonEditorDateTime? tryParse(String value) {
    final match = _pattern.firstMatch(value);
    if (match == null || match.end != value.length) return null;
    final year = match[1];
    final separator = match[4];
    final hour = match[5];
    if (year == null && hour == null ||
        year != null && (separator == null) != (hour == null)) {
      return null;
    }

    DateTime? date;
    if (year != null) {
      final y = int.parse(year);
      final month = int.parse(match[2]!);
      final day = int.parse(match[3]!);
      date = DateTime.utc(y, month, day);
      if (y == 0 || date.year != y || date.month != month || date.day != day) {
        return null;
      }
    }

    TimeOfDay? time;
    if (hour != null) {
      final h = int.parse(hour);
      final minute = int.parse(match[6]!);
      if (h > 23 || minute > 59) return null;
      time = TimeOfDay(hour: h, minute: minute);
    }
    return JsonEditorDateTime._(
      date,
      separator ?? '',
      time,
      '${match[7] ?? ''}${match[8] ?? ''}',
    );
  }

  final DateTime? date;
  final String separator;
  final TimeOfDay? time;
  final String suffix;

  String format(DateTime? date, TimeOfDay? time) {
    String pad(int value) => value.toString().padLeft(2, '0');
    final dateText = date == null
        ? ''
        : '${date.year.toString().padLeft(4, '0')}-'
              '${pad(date.month)}-${pad(date.day)}';
    final timeText = time == null
        ? ''
        : '${pad(time.hour)}:${pad(time.minute)}$suffix';
    return '$dateText$separator$timeText';
  }
}

/// Builds a compact inline calendar icon [JsonEditorValueDisplay] when [node]
/// is a supported date, time, or date-time string, or `null` otherwise.
///
/// When [onPick] is non-null, tapping the icon opens the date and time picker.
@internal
JsonEditorValueDisplay? buildJsonEditorDateTimeIcon({
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required double fontSize,
  required double rowHeight,
  void Function(JsonNode node, JsonEditorDateTime dateTime)? onPick,
}) {
  if (node.kind != JsonNodeKind.string) return null;
  final raw = node.value as String?;
  // Cheap prefilter before the regular expression: every supported shape is
  // short and starts with a digit.
  if (raw == null || raw.length < 5 || raw.length > 40) return null;
  final first = raw.codeUnitAt(0);
  if (first < 0x30 || first > 0x39) return null;
  final dateTime = JsonEditorDateTime.tryParse(raw);
  if (dateTime == null) return null;

  final iconSize = (fontSize * 1.1)
      .clamp(11.0, math.max(11.0, rowHeight - 4))
      .toDouble();
  final foreground = style.palette.foreground ?? style.palette.bracket;
  Widget icon = Icon(
    style.icons.dateTimePicker,
    size: iconSize,
    color: onPick == null
        ? foreground.withValues(alpha: 0.5)
        : foreground.withValues(alpha: 0.7),
  );

  final key = ValueKey('jsonDateTimeIcon-${node.id.index}');
  if (onPick != null) {
    icon = Tooltip(
      message: strings.edit.pickDateTime,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(node, dateTime),
          child: icon,
        ),
      ),
    );
  } else {
    icon = KeyedSubtree(key: key, child: icon);
  }

  return JsonEditorValueDisplay(
    leading: WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: icon,
      ),
    ),
  );
}

/// Shows the date/time editor and returns its formatted string on Apply.
@internal
Future<String?> showJsonEditorDateTimePicker(
  BuildContext context, {
  required JsonEditorDateTime initial,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _JsonEditorDateTimeDialog(
      initial: initial,
      style: style,
      strings: strings,
    ),
  );
}

class _JsonEditorDateTimeDialog extends StatefulWidget {
  const _JsonEditorDateTimeDialog({
    required this.initial,
    required this.style,
    required this.strings,
  });

  final JsonEditorDateTime initial;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonEditorDateTimeDialog> createState() =>
      _JsonEditorDateTimeDialogState();
}

class _JsonEditorDateTimeDialogState extends State<_JsonEditorDateTimeDialog> {
  late DateTime? _date;
  late final TextEditingController _hour;
  late final TextEditingController _minute;

  JsonEditorStyle get _style => widget.style;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final date = initial.date;
    _date = date == null ? null : DateTime(date.year, date.month, date.day);
    final time = initial.time;
    _hour = TextEditingController(text: _pad(time?.hour ?? 0));
    _minute = TextEditingController(text: _pad(time?.minute ?? 0));
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  static String _pad(int value) => value.toString().padLeft(2, '0');

  bool get _hasTime => widget.initial.time != null;

  int? get _hourValue => _readTimePart(_hour, 23);

  int? get _minuteValue => _readTimePart(_minute, 59);

  static int? _readTimePart(TextEditingController controller, int max) {
    final value = int.tryParse(controller.text);
    return value != null && value >= 0 && value <= max ? value : null;
  }

  bool get _timeValid =>
      !_hasTime || (_hourValue != null && _minuteValue != null);

  String? get _result {
    if (!_timeValid) return null;
    final hour = _hourValue;
    final minute = _minuteValue;
    return widget.initial.format(
      _date,
      _hasTime ? TimeOfDay(hour: hour!, minute: minute!) : null,
    );
  }

  void _submit() {
    final result = _result;
    if (result != null) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.strings.edit;
    final style = _style;
    final metrics = style.metrics;
    final palette = style.palette;
    final foreground = palette.foreground ?? palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);
    final result = _result;
    final textStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      color: foreground,
    );
    final captionStyle = TextStyle(
      fontSize: (metrics.fontSize * 0.85).clamp(10.0, 13.0),
      fontWeight: FontWeight.w600,
      color: muted,
    );

    return JsonEditorDialog(
      dialogKey: const ValueKey('jsonEditorDateTimePicker'),
      style: style,
      strings: widget.strings,
      title: edit.pickDateTime,
      icon: style.icons.dateTimePicker,
      onClose: () => Navigator.of(context).maybePop(),
      onEscape: () => Navigator.of(context).maybePop(),
      maxWidth: 400,
      minWidth: 280,
      maxHeightFactor: 0.9,
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(end: 4, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildPreview(result ?? '', foreground, textStyle),
            if (_date != null) ...[
              const SizedBox(height: 12),
              Text(edit.dateLabel, style: captionStyle),
              const SizedBox(height: 4),
              _buildCalendar(foreground),
            ],
            if (_hasTime) ...[
              const SizedBox(height: 12),
              Text(edit.timeLabel, style: captionStyle),
              const SizedBox(height: 8),
              _buildTimeFields(textStyle),
              if (!_timeValid) ...[
                const SizedBox(height: 6),
                Text(
                  edit.invalidTime,
                  key: const ValueKey('jsonEditorDateTimePickerError'),
                  style: captionStyle.copyWith(
                    color: palette.error ?? Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        JsonEditorDialogAction(
          label: edit.cancel,
          key: const ValueKey('jsonEditorDateTimePickerCancel'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        JsonEditorDialogAction(
          key: const ValueKey('jsonEditorDateTimePickerApply'),
          label: edit.apply,
          variant: JsonEditorButtonVariant.primary,
          onPressed: result == null ? null : _submit,
        ),
      ],
    );
  }

  Widget _buildPreview(String value, Color foreground, TextStyle textStyle) {
    return Container(
      key: const ValueKey('jsonEditorDateTimePickerPreview'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: foreground.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(
            _style.icons.dateTimePicker,
            size: 16,
            color: foreground.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              value,
              textDirection: TextDirection.ltr,
              style: textStyle.copyWith(
                color: _style.palette.string,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendar(Color foreground) {
    final theme = Theme.of(context);
    final accent = _style.palette.focusRing;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: foreground.withValues(alpha: 0.2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            primary: accent,
            onPrimary: onAccent,
            onSurface: foreground,
            onSurfaceVariant: foreground.withValues(alpha: 0.6),
          ),
        ),
        child: CalendarDatePicker(
          key: const ValueKey('jsonEditorDateTimePickerCalendar'),
          initialDate: _date,
          firstDate: DateTime(1),
          lastDate: DateTime(9999, 12, 31),
          onDateChanged: (picked) => setState(() => _date = picked),
        ),
      ),
    );
  }

  Widget _buildTimeFields(TextStyle textStyle) {
    final edit = widget.strings.edit;
    Widget field({
      required Key key,
      required TextEditingController controller,
      required String label,
      required String increaseLabel,
      required String decreaseLabel,
      required int max,
    }) {
      void step(int delta) {
        final current = _readTimePart(controller, max) ?? (delta > 0 ? max : 0);
        setState(() => controller.text = _pad((current + delta) % (max + 1)));
      }

      const stepperWidth = 28.0;
      const stepperInset = 2.0;
      return Expanded(
        child: Stack(
          children: [
            TextField(
              key: key,
              controller: controller,
              style: textStyle,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              decoration: InputDecoration(
                labelText: label,
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  12,
                  12,
                  stepperWidth + stepperInset + 4,
                  12,
                ),
                border: const OutlineInputBorder(),
                enabledBorder: _readTimePart(controller, max) == null
                    ? OutlineInputBorder(
                        borderSide: BorderSide(
                          color:
                              _style.palette.error ??
                              Theme.of(context).colorScheme.error,
                        ),
                      )
                    : null,
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            PositionedDirectional(
              end: stepperInset,
              top: stepperInset,
              bottom: stepperInset,
              width: stepperWidth,
              child: TextFieldTapRegion(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: JsonEditorIconButton(
                        icon: Icons.keyboard_arrow_up_rounded,
                        tooltip: increaseLabel,
                        size: JsonEditorButtonSize.xxs,
                        style: _style,
                        onPressed: () => step(1),
                      ),
                    ),
                    Expanded(
                      child: JsonEditorIconButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        tooltip: decreaseLabel,
                        size: JsonEditorButtonSize.xxs,
                        style: _style,
                        onPressed: () => step(-1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        field(
          key: const ValueKey('jsonEditorDateTimePickerHour'),
          controller: _hour,
          label: edit.hourLabel,
          increaseLabel: edit.increaseHour,
          decreaseLabel: edit.decreaseHour,
          max: 23,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(':', style: textStyle.copyWith(fontSize: 18)),
        ),
        field(
          key: const ValueKey('jsonEditorDateTimePickerMinute'),
          controller: _minute,
          label: edit.minuteLabel,
          increaseLabel: edit.increaseMinute,
          decreaseLabel: edit.decreaseMinute,
          max: 59,
        ),
      ],
    );
  }
}
