import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_document_controller.dart';
import '../core/json_duration.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_duration_picker.dart';
import 'json_editor_date_time_picker.dart';
import 'json_editor_options.dart';
import 'json_editor_value_display.dart';
import 'json_reference_picker.dart';
import 'json_tree_color_picker.dart';

/// Kinds of [JsonValueChooser].
@internal
enum JsonValueChooserKind {
  /// A hex color.
  color('Color'),

  /// An ISO-style date, time, or both.
  dateTime('DateTime'),

  /// A length of time.
  duration('Duration'),

  /// The path of another node.
  reference('Reference');

  const JsonValueChooserKind(this.id);

  /// Part of the widget keys of its buttons.
  final String id;
}

/// A window in which the user chooses a value instead of typing it.
@internal
final class JsonValueChooser {
  const JsonValueChooser._(
    this.kind,
    this._pick, {
    this.color,
    this.hint,
    this.follow,
  });

  /// The chooser for [value], or `null` when it has none.
  ///
  /// [node] has the value, or had it before it was edited. The two resolvers
  /// come from the options of the pane.
  static JsonValueChooser? of(
    Object? value, {
    JsonNode? node,
    JsonDocumentController? document,
    JsonDurationFormatResolver? durationFormat,
    JsonReferenceFormatResolver? referenceFormat,
  }) {
    if (value is String) {
      if (node != null &&
          document != null &&
          node.kind == JsonNodeKind.string) {
        final format = jsonReferenceFormatOf(node, value, referenceFormat);
        if (format != null) {
          return JsonValueChooser._(
            JsonValueChooserKind.reference,
            (context, style, strings) => showJsonReferencePicker(
              context,
              document: document,
              initial: value,
              format: format,
              style: style,
              strings: strings,
            ),
            follow: () =>
                resolveJsonReference(document.document, value, format),
          );
        }
      }
      // The values below are short.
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
    // Text says itself that it is a duration, a number does not.
    final format = value is String
        ? JsonDurationFormat.iso8601
        : value != null && node?.kind == JsonNodeKind.number
        ? durationFormat?.call(node!)
        : null;
    final parts = format == null ? null : readJsonDuration(value, format);
    if (parts == null) return null;
    return JsonValueChooser._(
      JsonValueChooserKind.duration,
      (context, style, strings) => showJsonDurationPicker(
        context,
        initial: parts,
        format: format!,
        style: style,
        strings: strings,
      ),
      hint: parts.label,
    );
  }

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

  /// Finds the node that a reference names, for a reference.
  final JsonNode? Function()? follow;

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
    JsonValueChooserKind.reference => style.icons.referencePicker,
  };

  /// Label of its buttons and menu items.
  String label(JsonEditorStrings strings) => switch (kind) {
    JsonValueChooserKind.color => strings.edit.pickColor,
    JsonValueChooserKind.dateTime => strings.edit.pickDateTime,
    JsonValueChooserKind.duration => strings.edit.pickDuration,
    JsonValueChooserKind.reference => strings.edit.pickReference,
  };
}

/// The color swatch or icon in front of the value of [node], or `null` when
/// it has no [chooser].
///
/// Tapping it calls [onPick]. Without it, tapping a reference calls
/// [onFollow].
@internal
JsonEditorValueDisplay? buildJsonValueChooserDisplay({
  required JsonNode node,
  required JsonValueChooser? chooser,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required double fontSize,
  required double rowHeight,
  required bool showColors,
  required bool showDateTimes,
  required void Function(JsonNode node, JsonValueChooser chooser)? onPick,
  required void Function(JsonValueChooser chooser) onFollow,
}) {
  if (chooser == null) return null;
  final pick = onPick != null
      ? () => onPick(node, chooser)
      : chooser.follow != null
      ? () => onFollow(chooser)
      : null;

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
  if (!showDateTimes && chooser.kind != JsonValueChooserKind.reference) {
    return null;
  }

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
    if (onPick != null)
      chooser.label(strings)
    else if (chooser.follow != null)
      strings.goToReference,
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
