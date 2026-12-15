import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'json_editor_value_display.dart';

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
    3 => (doubled(digits[0]), doubled(digits[1]), doubled(digits[2]), 255),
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
    3 when allCompressible([r, g, b]) =>
      '#${nibble(r)}${nibble(g)}${nibble(b)}',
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

/// Builds a compact inline color swatch [JsonEditorValueDisplay] when [node]
/// is a valid hex color string, or `null` otherwise.
///
/// When [onPickColor] is non-null, tapping the swatch opens the color picker.
@internal
JsonEditorValueDisplay? buildJsonTreeHexColorSwatch({
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required double fontSize,
  required double rowHeight,
  void Function(JsonNode node, JsonTreeHexColor hex)? onPickColor,
}) {
  if (node.kind != JsonNodeKind.string) return null;
  final raw = node.value as String?;
  if (raw == null || raw.isEmpty || raw.length > 14) return null;
  final trimmed = raw.trim();
  if (!trimmed.startsWith('#')) return null;
  final hex = parseJsonTreeHexColor(trimmed);
  if (hex == null) return null;

  final swatchSize = (fontSize * 0.85)
      .clamp(10.0, math.max(10.0, rowHeight - 4))
      .toDouble();
  final borderColor = (style.palette.foreground ?? style.palette.bracket)
      .withValues(alpha: 0.4);
  Widget swatch = Container(
    width: swatchSize,
    height: swatchSize,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: borderColor),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: hex.hasAlpha
          ? Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: _CheckerboardPainter()),
                ColoredBox(color: hex.color),
              ],
            )
          : ColoredBox(color: hex.color),
    ),
  );

  if (onPickColor != null) {
    swatch = Tooltip(
      message: strings.edit.pickColor,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: ValueKey('jsonHexSwatch-${node.id.index}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPickColor(node, hex),
          child: swatch,
        ),
      ),
    );
  } else {
    swatch = KeyedSubtree(
      key: ValueKey('jsonHexSwatch-${node.id.index}'),
      child: swatch,
    );
  }

  return JsonEditorValueDisplay(
    leading: WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: swatch,
      ),
    ),
  );
}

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
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
}) {
  return showDialog<Color>(
    context: context,
    builder: (dialogContext) => _JsonTreeColorPickerDialog(
      initialColor: initialColor,
      hasAlpha: hasAlpha,
      style: style,
      strings: strings,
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
  final JsonEditorStyle style;
  final JsonEditorStrings strings;

  @override
  State<_JsonTreeColorPickerDialog> createState() =>
      _JsonTreeColorPickerDialogState();
}

class _JsonTreeColorPickerDialogState
    extends State<_JsonTreeColorPickerDialog> {
  late Color _color;
  late HSVColor _hsv;
  late double _alpha;
  late final TextEditingController _hexController;
  String? _hexError;

  JsonEditorStyle get _style => widget.style;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _alpha = widget.hasAlpha ? _color.a : 1.0;
    _hsv = HSVColor.fromColor(_color.withValues(alpha: 1.0));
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

  void _setHsvAndAlpha(HSVColor hsv, double alpha, {bool syncHex = true}) {
    final clampedAlpha = widget.hasAlpha ? alpha.clamp(0.0, 1.0) : 1.0;
    final nextColor = hsv.toColor().withValues(alpha: clampedAlpha);
    setState(() {
      _hsv = hsv;
      _alpha = clampedAlpha;
      _color = nextColor;
      _hexError = null;
      if (syncHex) {
        _hexController.text = _digitsOf(nextColor, hasAlpha: widget.hasAlpha);
      }
    });
  }

  void _setColor(Color color) {
    final alpha = widget.hasAlpha ? color.a : 1.0;
    final nextColor = color.withValues(alpha: alpha);
    final nextHsv = HSVColor.fromColor(nextColor.withValues(alpha: 1.0));
    setState(() {
      _color = nextColor;
      _alpha = alpha;
      // Preserve existing hue when picking pure white/gray/black.
      _hsv = nextHsv.saturation == 0
          ? _hsv.withSaturation(0).withValue(nextHsv.value)
          : nextHsv;
      _hexError = null;
      _hexController.text = _digitsOf(nextColor, hasAlpha: widget.hasAlpha);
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
    final alpha = widget.hasAlpha ? parsed.color.a : 1.0;
    final nextColor = parsed.color.withValues(alpha: alpha);
    final nextHsv = HSVColor.fromColor(nextColor.withValues(alpha: 1.0));
    setState(() {
      _color = nextColor;
      _alpha = alpha;
      _hsv = nextHsv.saturation == 0
          ? _hsv.withSaturation(0).withValue(nextHsv.value)
          : nextHsv;
      _hexError = null;
    });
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

    return JsonEditorDialog(
      dialogKey: const ValueKey('jsonTreeColorPickerDialog'),
      style: style,
      strings: widget.strings,
      title: edit.pickColor,
      icon: style.icons.colorPicker,
      onClose: () => Navigator.of(context).maybePop(),
      onEscape: () => Navigator.of(context).maybePop(),
      maxWidth: 400,
      minWidth: 280,
      maxHeightFactor: 0.85,
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(end: 4, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSpectrum(foreground),
            const SizedBox(height: 12),
            _buildHueBar(foreground),
            if (widget.hasAlpha) ...[
              const SizedBox(height: 10),
              _buildAlphaBar(foreground),
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSwatch(foreground),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const ValueKey('jsonTreeColorPickerHexField'),
                    controller: _hexController,
                    style: textStyle,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: edit.colorHexLabel,
                      prefixText: '#',
                      errorText: _hexError,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: _onHexChanged,
                    onSubmitted: (_) {
                      if (_hexError == null) {
                        Navigator.of(context).pop(_color);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              widget.hasAlpha
                  ? 'RGB(${_channel(_color.r)}, ${_channel(_color.g)}, '
                        '${_channel(_color.b)}) · ${(_alpha * 100).round()}%'
                  : 'RGB(${_channel(_color.r)}, ${_channel(_color.g)}, '
                        '${_channel(_color.b)})',
              style: textStyle.copyWith(
                fontSize: (metrics.fontSize * 0.85).clamp(10.0, 13.0),
                fontFeatures: const [FontFeature.tabularFigures()],
                color: muted,
              ),
            ),
            const SizedBox(height: 10),
            _buildPresets(foreground),
          ],
        ),
      ),
      actions: [
        JsonEditorDialogAction(
          label: edit.cancel,
          key: const ValueKey('jsonTreeColorPickerCancel'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        JsonEditorDialogAction(
          label: edit.apply,
          variant: JsonEditorButtonVariant.primary,
          key: const ValueKey('jsonTreeColorPickerApply'),
          onPressed: () => Navigator.of(context).pop(_color),
        ),
      ],
    );
  }

  Widget _buildSwatch(Color foreground) {
    return Container(
      key: const ValueKey('jsonTreeColorPickerSwatch'),
      width: 44,
      height: 44,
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
            ColoredBox(color: _color, child: const SizedBox.expand()),
          ],
        ),
      ),
    );
  }

  Widget _buildSpectrum(Color foreground) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const height = 168.0;
        void pick(Offset localPosition) {
          if (width <= 0) return;
          final s = (localPosition.dx / width).clamp(0.0, 1.0);
          final v = 1.0 - (localPosition.dy / height).clamp(0.0, 1.0);
          _setHsvAndAlpha(_hsv.withSaturation(s).withValue(v), _alpha);
        }

        return Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: foreground.withValues(alpha: 0.2)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: GestureDetector(
              key: const ValueKey('jsonTreeColorPickerSpectrum'),
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => pick(d.localPosition),
              onPanUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(
                painter: _HsvSpectrumPainter(
                  hue: _hsv.hue,
                  saturation: _hsv.saturation,
                  value: _hsv.value,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHueBar(Color foreground) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const height = 16.0;
        void pick(Offset localPosition) {
          if (width <= 0) return;
          final hue = (localPosition.dx / width).clamp(0.0, 1.0) * 360.0;
          _setHsvAndAlpha(_hsv.withHue(hue), _alpha);
        }

        return Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: foreground.withValues(alpha: 0.2)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: GestureDetector(
              key: const ValueKey('jsonTreeColorPickerHueBar'),
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => pick(d.localPosition),
              onPanUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(
                painter: _HueBarPainter(hue: _hsv.hue),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlphaBar(Color foreground) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const height = 16.0;
        void pick(Offset localPosition) {
          if (width <= 0) return;
          final alpha = (localPosition.dx / width).clamp(0.0, 1.0);
          _setHsvAndAlpha(_hsv, alpha);
        }

        return Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: foreground.withValues(alpha: 0.2)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: GestureDetector(
              key: const ValueKey('jsonTreeColorPickerAlphaBar'),
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => pick(d.localPosition),
              onPanUpdate: (d) => pick(d.localPosition),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _CheckerboardPainter()),
                  CustomPaint(
                    painter: _AlphaBarPainter(
                      opaqueColor: _hsv.toColor(),
                      alpha: _alpha,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPresets(Color foreground) {
    final accent = widget.style.palette.focusRing;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < _presetColors.length; i++)
          Builder(
            builder: (context) {
              final preset = _presetColors[i];
              final selected =
                  _channel(preset.r) == _channel(_color.r) &&
                  _channel(preset.g) == _channel(_color.g) &&
                  _channel(preset.b) == _channel(_color.b);
              final label = formatJsonTreeHexColor(preset, digits: 6);
              final checkColor =
                  ThemeData.estimateBrightnessForColor(preset) ==
                      Brightness.dark
                  ? Colors.white
                  : Colors.black;
              return Semantics(
                button: true,
                selected: selected,
                label: label,
                child: Tooltip(
                  message: label,
                  child: Material(
                    color: preset,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: BorderSide(
                        color: selected
                            ? accent
                            : foreground.withValues(alpha: 0.25),
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('jsonTreeColorPreset$i'),
                      onTap: () {
                        _setColor(
                          Color.fromARGB(
                            widget.hasAlpha ? _channel(_color.a) : 255,
                            _channel(preset.r),
                            _channel(preset.g),
                            _channel(preset.b),
                          ),
                        );
                      },
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: selected
                            ? Icon(
                                widget.style.icons.copied,
                                size: 15,
                                color: checkColor,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              );
            },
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

class _HsvSpectrumPainter extends CustomPainter {
  const _HsvSpectrumPainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  final double hue;
  final double saturation;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pureHue = HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [Colors.white, pureHue])
            .createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );

    final thumbCenter = Offset(
      saturation.clamp(0.0, 1.0) * size.width,
      (1.0 - value.clamp(0.0, 1.0)) * size.height,
    );
    _paintThumb(canvas, thumbCenter);
  }

  @override
  bool shouldRepaint(_HsvSpectrumPainter oldDelegate) =>
      hue != oldDelegate.hue ||
      saturation != oldDelegate.saturation ||
      value != oldDelegate.value;
}

class _HueBarPainter extends CustomPainter {
  const _HueBarPainter({required this.hue});

  final double hue;

  static const List<Color> _hueColors = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(colors: _hueColors).createShader(rect),
    );
    final x = ((hue / 360.0).clamp(0.0, 1.0)) * size.width;
    _paintThumb(canvas, Offset(x, size.height / 2), radius: 6.5);
  }

  @override
  bool shouldRepaint(_HueBarPainter oldDelegate) => hue != oldDelegate.hue;
}

class _AlphaBarPainter extends CustomPainter {
  const _AlphaBarPainter({required this.opaqueColor, required this.alpha});

  final Color opaqueColor;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [opaqueColor.withValues(alpha: 0.0), opaqueColor],
        ).createShader(rect),
    );
    final x = alpha.clamp(0.0, 1.0) * size.width;
    _paintThumb(canvas, Offset(x, size.height / 2), radius: 6.5);
  }

  @override
  bool shouldRepaint(_AlphaBarPainter oldDelegate) =>
      opaqueColor != oldDelegate.opaqueColor || alpha != oldDelegate.alpha;
}

void _paintThumb(Canvas canvas, Offset center, {double radius = 7.0}) {
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0,
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0,
  );
}
