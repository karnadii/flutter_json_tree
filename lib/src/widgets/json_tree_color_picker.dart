import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';

/// A parsed `#RGB`, `#RGBA`, `#RRGGBB`, or `#RRGGBBAA` hex color string.
@internal
class JsonTreeHexColor {
  /// Creates a parsed hex color.
  const JsonTreeHexColor({required this.color, required this.digits});

  /// The color value. Alpha is opaque for the 3- and 6-digit forms.
  final Color color;

  /// Digit count of the source form: 3, 4, 6, or 8 (excluding `#`).
  final int digits;

  /// Whether the source form carries an alpha channel (4 or 8 digits).
  bool get hasAlpha => digits == 4 || digits == 8;
}

/// Parses [value] as a `#RGB`, `#RGBA`, `#RRGGBB`, or `#RRGGBBAA` hex color.
///
/// Surrounding whitespace is ignored and hex digits are case-insensitive.
/// Anything else — a missing `#`, other lengths, non-hex characters —
/// returns `null`.
@internal
JsonTreeHexColor? parseJsonTreeHexColor(String value) {
  final trimmed = value.trim();
  if (!trimmed.startsWith('#')) return null;
  final digits = trimmed.substring(1);
  if (!const [3, 4, 6, 8].contains(digits.length)) return null;
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(digits)) return null;
  int channel(String hex) => int.parse(hex, radix: 16);
  int doubled(String hex) => channel(hex) * 17;
  final (r, g, b, a) = switch (digits.length) {
    3 => (
      doubled(digits[0]),
      doubled(digits[1]),
      doubled(digits[2]),
      255,
    ),
    4 => (
      doubled(digits[0]),
      doubled(digits[1]),
      doubled(digits[2]),
      doubled(digits[3]),
    ),
    6 => (
      channel(digits.substring(0, 2)),
      channel(digits.substring(2, 4)),
      channel(digits.substring(4, 6)),
      255,
    ),
    _ => (
      channel(digits.substring(0, 2)),
      channel(digits.substring(2, 4)),
      channel(digits.substring(4, 6)),
      channel(digits.substring(6, 8)),
    ),
  };
  return JsonTreeHexColor(
    color: Color.fromARGB(a, r, g, b),
    digits: digits.length,
  );
}

/// Formats [color] as an uppercase hex string in the form with [digits]
/// digits (3, 4, 6, or 8).
///
/// Short forms are kept only when every channel nibble is doubled
/// (`#FF0000` at 3 digits becomes `#F00`; `#FF0100` expands back to 6).
/// [digits] values of 4 and 8 include the alpha channel.
@internal
String formatJsonTreeHexColor(Color color, {required int digits}) {
  final r = (color.r * 255).round();
  final g = (color.g * 255).round();
  final b = (color.b * 255).round();
  final a = (color.a * 255).round();
  String pair(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  String nibble(int v) => (v ~/ 17).toRadixString(16).toUpperCase();
  bool compressible(int v) => v % 17 == 0;
  bool allCompressible(List<int> channels) => channels.every(compressible);

  return switch (digits) {
    3 when allCompressible([r, g, b]) => '#${nibble(r)}${nibble(g)}${nibble(b)}',
    4 when allCompressible([r, g, b, a]) =>
      '#${nibble(r)}${nibble(g)}${nibble(b)}${nibble(a)}',
    4 || 8 => '#${pair(r)}${pair(g)}${pair(b)}${pair(a)}',
    _ => '#${pair(r)}${pair(g)}${pair(b)}',
  };
}

/// Preset swatches offered in the picker: a compact basic palette.
const List<Color> _presetColors = [
  Color(0xFF000000),
  Color(0xFFFFFFFF),
  Color(0xFF9E9E9E),
  Color(0xFFF44336),
  Color(0xFFE91E63),
  Color(0xFF9C27B0),
  Color(0xFF673AB7),
  Color(0xFF3F51B5),
  Color(0xFF2196F3),
  Color(0xFF03A9F4),
  Color(0xFF00BCD4),
  Color(0xFF009688),
  Color(0xFF4CAF50),
  Color(0xFF8BC34A),
  Color(0xFFCDDC39),
  Color(0xFFFFEB3B),
  Color(0xFFFFC107),
  Color(0xFFFF9800),
  Color(0xFFFF5722),
  Color(0xFF795548),
];

/// Shows the hex color picker dialog and returns the picked color, or
/// `null` when cancelled.
///
/// [hasAlpha] adds an alpha slider and keeps 8-digit output; without it the
/// picked color is treated as opaque.
@internal
Future<Color?> showJsonTreeColorPicker(
  BuildContext context, {
  required Color initialColor,
  required bool hasAlpha,
  required JsonTreeStyle style,
  required JsonTreeStrings strings,
}) {
  final scheme = Theme.of(context).colorScheme;
  final background = style.palette.background ?? scheme.surface;
  final foreground = style.palette.foreground ?? style.palette.bracket;
  return showDialog<Color>(
    context: context,
    builder: (dialogContext) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(dialogContext).maybePop(),
      },
      child: Dialog(
        key: const ValueKey('jsonTreeColorPickerDialog'),
        backgroundColor: background,
        elevation: 6,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.metrics.borderRadius),
          side: BorderSide(color: foreground.withValues(alpha: 0.16)),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 400,
            minWidth: 280,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.85,
          ),
          child: _JsonTreeColorPickerDialog(
            initialColor: initialColor,
            hasAlpha: hasAlpha,
            style: style,
            strings: strings,
          ),
        ),
      ),
    ),
  );
}

class _JsonTreeColorPickerDialog extends StatefulWidget {
  const _JsonTreeColorPickerDialog({
    required this.initialColor,
    required this.hasAlpha,
    required this.style,
    required this.strings,
  });

  final Color initialColor;
  final bool hasAlpha;
  final JsonTreeStyle style;
  final JsonTreeStrings strings;

  @override
  State<_JsonTreeColorPickerDialog> createState() =>
      _JsonTreeColorPickerDialogState();
}

class _JsonTreeColorPickerDialogState
    extends State<_JsonTreeColorPickerDialog> {
  late Color _color;
  late final TextEditingController _hexController;
  String? _hexError;

  JsonTreeStyle get _style => widget.style;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _hexController = TextEditingController(
      text: _digitsOf(_color, hasAlpha: widget.hasAlpha),
    );
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  /// Hex digits (without `#`) for [color] in the picker's output form.
  String _digitsOf(Color color, {required bool hasAlpha}) =>
      formatJsonTreeHexColor(color, digits: hasAlpha ? 8 : 6).substring(1);

  int _channel(double value) => (value * 255).round();

  void _setColor(Color color) {
    setState(() {
      _color = color;
      _hexError = null;
      _hexController.text = _digitsOf(color, hasAlpha: widget.hasAlpha);
    });
  }

  void _onHexChanged(String text) {
    final parsed = parseJsonTreeHexColor('#${text.trim()}');
    if (parsed == null) {
      final error = text.trim().isEmpty
          ? null
          : widget.strings.edit.invalidHexColor;
      if (error != _hexError) setState(() => _hexError = error);
      return;
    }
    final alpha = widget.hasAlpha
        ? (parsed.color.a * 255).round()
        : 255;
    setState(() {
      _color = Color.fromARGB(
        alpha,
        _channel(parsed.color.r),
        _channel(parsed.color.g),
        _channel(parsed.color.b),
      );
      _hexError = null;
    });
  }

  void _setChannel(int channel, double value) {
    final v = value.round();
    final r = channel == 0 ? v : _channel(_color.r);
    final g = channel == 1 ? v : _channel(_color.g);
    final b = channel == 2 ? v : _channel(_color.b);
    final a = channel == 3 ? v : _channel(_color.a);
    _setColor(Color.fromARGB(widget.hasAlpha ? a : 255, r, g, b));
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.strings.edit;
    final style = _style;
    final metrics = style.metrics;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);
    final textStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      color: foreground,
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(style.icons.colorPicker, size: 18, color: foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  edit.pickColor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: widget.strings.close,
                icon: Icon(Icons.close_rounded, size: 18, color: muted),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          Divider(height: 12, color: foreground.withValues(alpha: 0.15)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.only(end: 4, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSwatch(foreground),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('jsonTreeColorPickerHexField'),
                    controller: _hexController,
                    style: textStyle,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: edit.colorHexLabel,
                      prefixText: '# ',
                      errorText: _hexError,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: _onHexChanged,
                  ),
                  const SizedBox(height: 8),
                  _buildChannelSlider(
                    textStyle: textStyle,
                    label: 'R',
                    value: _channel(_color.r),
                    labelColor: const Color(0xFFF44336),
                    onChanged: (v) => _setChannel(0, v),
                  ),
                  _buildChannelSlider(
                    textStyle: textStyle,
                    label: 'G',
                    value: _channel(_color.g),
                    labelColor: const Color(0xFF4CAF50),
                    onChanged: (v) => _setChannel(1, v),
                  ),
                  _buildChannelSlider(
                    textStyle: textStyle,
                    label: 'B',
                    value: _channel(_color.b),
                    labelColor: const Color(0xFF2196F3),
                    onChanged: (v) => _setChannel(2, v),
                  ),
                  if (widget.hasAlpha)
                    _buildChannelSlider(
                      textStyle: textStyle,
                      label: 'A',
                      value: _channel(_color.a),
                      labelColor: muted,
                      onChanged: (v) => _setChannel(3, v),
                    ),
                  const SizedBox(height: 8),
                  _buildPresets(foreground),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const ValueKey('jsonTreeColorPickerCancel'),
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text(edit.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('jsonTreeColorPickerApply'),
                onPressed: () => Navigator.of(context).pop(_color),
                child: Text(edit.apply),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSwatch(Color foreground) {
    return Container(
      key: const ValueKey('jsonTreeColorPickerSwatch'),
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: foreground.withValues(alpha: 0.25)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: _CheckerboardPainter()),
            ColoredBox(
              color: _color,
              child: const SizedBox.expand(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelSlider({
    required TextStyle textStyle,
    required String label,
    required int value,
    required Color labelColor,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 16,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: textStyle.copyWith(
              color: labelColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            divisions: 255,
            activeColor: labelColor.withValues(alpha: label == 'A' ? 0.6 : 1),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            '$value',
            textAlign: TextAlign.end,
            style: textStyle.copyWith(color: textStyle.color),
          ),
        ),
      ],
    );
  }

  Widget _buildPresets(Color foreground) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < _presetColors.length; i++)
          Tooltip(
            message: formatJsonTreeHexColor(_presetColors[i], digits: 6),
            child: GestureDetector(
              key: ValueKey('jsonTreeColorPreset$i'),
              onTap: () {
                final preset = _presetColors[i];
                _setColor(
                  Color.fromARGB(
                    widget.hasAlpha ? _channel(_color.a) : 255,
                    _channel(preset.r),
                    _channel(preset.g),
                    _channel(preset.b),
                  ),
                );
              },
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _presetColors[i],
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: foreground.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Alternating light/dark squares shown behind translucent swatches.
class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 12.0;
    final light = Paint()..color = const Color(0xFFE0E0E0);
    final dark = Paint()..color = const Color(0xFFBDBDBD);
    final columns = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < columns; col++) {
        canvas.drawRect(
          Rect.fromLTWH(col * cell, row * cell, cell, cell),
          (row + col).isEven ? light : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerboardPainter oldDelegate) => false;
}
