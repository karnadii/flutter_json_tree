import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_duration.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_duration_picker.dart';
import 'json_editor_date_time_picker.dart';
import 'json_editor_value_display.dart';
import 'json_tree_color_picker.dart';
import 'json_value_typing.dart';

/// Kinds of [JsonValueChooser].
@internal
enum JsonValueChooserKind {
  /// A hex color.
  color('Color'),

  /// An ISO-style date, time, or both.
  dateTime('DateTime'),

  /// A length of time.
  duration('Duration');

  const JsonValueChooserKind(this.id);

  /// Part of the widget keys of its buttons.
  final String id;
}

/// A window in which the user chooses a value instead of typing it.
@internal
final class JsonValueChooser {
  const JsonValueChooser._(this.kind, this._pick, {this.color, this.hint});

  /// The chooser for [value], or `null` when it has none.
  ///
  /// [durationFormat] says how a number stores a duration.
  static JsonValueChooser? of(
    Object? value, {
    JsonDurationFormat? durationFormat,
  }) {
    if (value is String) {
      // Every value with a chooser is short, and its first character tells
      // which one it can be.
      if (value.length < 3 || value.length > 120) return null;
      if (parseJsonTreeHexColor(value) case final hex?) {
        return JsonValueChooser._(
          JsonValueChooserKind.color,
          (context, style, strings) => _pickColor(context, hex, style, strings),
          color: hex,
        );
      }
      if (JsonEditorDateTime.tryParse(value) case final dateTime?) {
        return JsonValueChooser._(
          JsonValueChooserKind.dateTime,
          (context, style, strings) => showJsonEditorDateTimePicker(
            context,
            initial: dateTime,
            style: style,
            strings: strings,
          ),
        );
      }
    }
    final parts = readJsonDuration(value, durationFormat);
    if (parts == null) return null;
    return JsonValueChooser._(
      JsonValueChooserKind.duration,
      (context, style, strings) => showJsonDurationPicker(
        context,
        initial: parts,
        format: value is String ? JsonDurationFormat.iso8601 : durationFormat!,
        style: style,
        strings: strings,
      ),
      hint: parts.label,
    );
  }

  /// The chooser for [draft], the text of a value while it is edited.
  static JsonValueChooser? ofDraft(
    String draft, {
    JsonDurationFormat? durationFormat,
  }) =>
      of(draft) ??
      (durationFormat == null
          ? null
          : of(parseJsonNumber(draft), durationFormat: durationFormat));

  static Future<Object?> _pickColor(
    BuildContext context,
    JsonTreeHexColor hex,
    JsonEditorStyle style,
    JsonEditorStrings strings,
  ) async {
    final picked = await showJsonTreeColorPicker(
      context,
      initialColor: hex.color,
      hasAlpha: hex.hasAlpha,
      style: style,
      strings: strings,
    );
    return picked == null
        ? null
        : formatJsonTreeHexColor(picked, digits: hex.digits);
  }

  /// What it chooses.
  final JsonValueChooserKind kind;

  /// The current color, for a color.
  final JsonTreeHexColor? color;

  /// The value in words, when it is hard to read.
  final String? hint;

  final Future<Object?> Function(
    BuildContext context,
    JsonEditorStyle style,
    JsonEditorStrings strings,
  )
  _pick;

  /// Opens the window; returns the new value, or `null` for no change.
  Future<Object?> pick(
    BuildContext context, {
    required JsonEditorStyle style,
    required JsonEditorStrings strings,
  }) => _pick(context, style, strings);

  /// Icon of its buttons.
  IconData icon(JsonEditorStyle style) => switch (kind) {
    JsonValueChooserKind.color => style.icons.colorPicker,
    JsonValueChooserKind.dateTime => style.icons.dateTimePicker,
    JsonValueChooserKind.duration => style.icons.durationPicker,
  };

  /// Label of its buttons and menu items.
  String label(JsonEditorStrings strings) => switch (kind) {
    JsonValueChooserKind.color => strings.edit.pickColor,
    JsonValueChooserKind.dateTime => strings.edit.pickDateTime,
    JsonValueChooserKind.duration => strings.edit.pickDuration,
  };
}

/// The color swatch, or the icon of a date or duration, in front of the value
/// of [node], or `null` when it has none.
///
/// Tapping it calls [onPick].
@internal
JsonEditorValueDisplay? buildJsonValueChooserDisplay({
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required double fontSize,
  required double rowHeight,
  required bool showColors,
  required bool showDateTimes,
  required JsonDurationFormat? Function(JsonNode node)? durationFormat,
  void Function(JsonNode node, JsonValueChooser chooser)? onPick,
}) {
  final isNumber = node.kind == JsonNodeKind.number;
  if (!isNumber && node.kind != JsonNodeKind.string) return null;
  if (isNumber && (durationFormat == null || !showDateTimes)) return null;
  final chooser = JsonValueChooser.of(
    node.value,
    durationFormat: isNumber ? durationFormat!(node) : null,
  );
  if (chooser == null) return null;
  final pick = onPick == null ? null : () => onPick(node, chooser);

  if (chooser.color case final color?) {
    return showColors
        ? buildJsonTreeHexColorSwatch(
            nodeId: node.id,
            hex: color,
            style: style,
            strings: strings,
            fontSize: fontSize,
            rowHeight: rowHeight,
            onPickColor: pick,
          )
        : null;
  }
  if (!showDateTimes) return null;

  final foreground = style.palette.foreground ?? style.palette.bracket;
  final key = ValueKey('json${chooser.kind.id}Icon-${node.id.index}');
  Widget icon = Icon(
    chooser.icon(style),
    size: (fontSize * 1.1)
        .clamp(11.0, math.max(11.0, rowHeight - 4))
        .toDouble(),
    color: foreground.withValues(alpha: pick == null ? 0.5 : 0.7),
  );
  if (pick == null) {
    icon = KeyedSubtree(key: key, child: icon);
  } else {
    icon = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: pick,
        child: icon,
      ),
    );
  }
  final tooltip = [
    ?chooser.hint,
    if (pick != null) chooser.label(strings),
  ].join('  ·  ');
  if (tooltip.isNotEmpty) icon = Tooltip(message: tooltip, child: icon);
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
