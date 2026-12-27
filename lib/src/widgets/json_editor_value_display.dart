import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';

/// Builds a custom display for a row's value.
///
/// Called for primitive values (string, number, boolean, and `null`) and for
/// collapsed collections, which render a summary such as `{ 3 properties }`.
/// It is not called for expanded collections, closing brackets, or circular
/// references. Return `null` to keep the default rendering.
typedef JsonEditorValueBuilder = JsonEditorValueDisplay? Function(
  BuildContext context,
  JsonEditorValueDetails details,
);

/// Context passed to [JsonEditorValueBuilder] for a single value.
@immutable
final class JsonEditorValueDetails {
  /// Creates value metadata for a custom value builder.
  @internal
  const JsonEditorValueDetails({
    required this.node,
    required this.isExpanded,
    required this.defaultText,
    required this.style,
    required this.strings,
    required this.fontSize,
    required this.rowHeight,
  });

  /// The node whose value is displayed.
  final JsonNode node;

  /// Whether the node is an expanded collection.
  final bool isExpanded;

  /// The value text that would render without a builder.
  ///
  /// Strings include their quotes, and collapsed collections include their
  /// bracket summary.
  final String defaultText;

  /// The resolved tree style.
  final JsonEditorStyle style;

  /// The resolved localized strings.
  final JsonEditorStrings strings;

  /// The font size of the row, before the text scaling that the user set.
  ///
  /// Text and widgets in the spans of a [JsonEditorValueDisplay] grow with
  /// that scaling on their own.
  final double fontSize;

  /// The fixed row extent.
  ///
  /// Widgets placed in [JsonEditorValueDisplay.leading] or
  /// [JsonEditorValueDisplay.trailing] spans must fit within this height
  /// after text scaling.
  final double rowHeight;
}

/// Replacement value content returned by a [JsonEditorValueBuilder].
///
/// ```dart
/// JsonTree(
///   data: data,
///   valueBuilder: (context, details) {
///     final value = details.node.value;
///     if (value is String && value.startsWith('#') && value.length == 7) {
///       return JsonEditorValueDisplay(
///         // A color swatch before the value text.
///         leading: WidgetSpan(
///           alignment: PlaceholderAlignment.middle,
///           child: Container(
///             width: 12,
///             height: 12,
///             color: Color(int.parse(value.substring(1), radix: 16)),
///           ),
///         ),
///       );
///     }
///     if (value is bool) {
///       return JsonEditorValueDisplay(
///         // A checkbox icon instead of the raw boolean text.
///         leading: WidgetSpan(
///           alignment: PlaceholderAlignment.middle,
///           child: Icon(
///             value ? Icons.check_box : Icons.check_box_outline_blank,
///             size: details.fontSize,
///           ),
///         ),
///       );
///     }
///     if (value is num) {
///       // A unit suffix after the number.
///       return const JsonEditorValueDisplay(trailing: TextSpan(text: ' ms'));
///     }
///     return null;
///   },
/// )
/// ```
@immutable
final class JsonEditorValueDisplay {
  /// Creates a value display override.
  const JsonEditorValueDisplay({
    this.text,
    this.style,
    this.leading,
    this.trailing,
  });

  /// Replacement text for the value, or `null` to keep the default text.
  ///
  /// Search highlighting applies to this displayed text. When the node is a
  /// validated URL string, the link recognizer still applies. In
  /// `JsonTreeValueOverflow.scroll` mode the row width is estimated from the
  /// default text, so much longer replacement text may still ellipsize.
  final String? text;

  /// Style merged over the token style resolved for this value.
  final TextStyle? style;

  /// Span rendered immediately before the value.
  final InlineSpan? leading;

  /// Span rendered immediately after the value.
  final InlineSpan? trailing;
}
