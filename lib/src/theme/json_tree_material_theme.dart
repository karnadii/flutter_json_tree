import 'package:material_ui/material_ui.dart';

import 'chrome_metrics.dart';
import 'color_contrast.dart';
import 'json_tree_style.dart';

final Expando<({JsonEditorStyle style, ThemeData theme})> _materialThemeCache =
    Expando<({JsonEditorStyle style, ThemeData theme})>();

/// Material controls used inside a tree share its resolved palette.
ThemeData jsonEditorMaterialTheme(BuildContext context, JsonEditorStyle style) {
  final base = Theme.of(context);
  final cached = _materialThemeCache[base];
  if (cached != null && cached.style == style) {
    return cached.theme;
  }
  final palette = style.palette;
  final chrome = JsonEditorChromeMetrics.from(style.metrics);
  final surface = palette.background ?? base.colorScheme.surface;
  final brightness = ThemeData.estimateBrightnessForColor(surface);
  final isDark = brightness == Brightness.dark;
  final foreground = palette.foreground ?? palette.bracket;
  final accent = palette.focusRing;
  final onAccent =
      contrastRatio(Colors.white, accent) >= contrastRatio(Colors.black, accent)
      ? Colors.white
      : Colors.black;
  final tooltipBg = isDark
      ? Color.alphaBlend(Colors.white.withValues(alpha: 0.14), surface)
      : Color.alphaBlend(foreground.withValues(alpha: 0.92), surface);
  final tooltipFg =
      contrastRatio(Colors.white, tooltipBg) >=
          contrastRatio(Colors.black, tooltipBg)
      ? Colors.white
      : Colors.black;
  final scheme = base.colorScheme.copyWith(
    brightness: brightness,
    surface: surface,
    onSurface: foreground,
    onSurfaceVariant: palette.actionIcon ?? foreground,
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: palette.selectionFill.a == 1
        ? palette.selectionFill
        : Color.alphaBlend(palette.selectionFill, surface),
    onPrimaryContainer: foreground,
    outline: palette.selectionBorder ?? foreground.withValues(alpha: 0.5),
    outlineVariant: foreground.withValues(alpha: 0.14),
    surfaceTint: Colors.transparent,
    error: palette.error ?? base.colorScheme.error,
  );
  final resolved = base.copyWith(
    colorScheme: scheme,
    canvasColor: surface,
    scaffoldBackgroundColor: surface,
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: foreground),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: foreground),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tooltipBg,
        borderRadius: BorderRadius.circular(chrome.buttonRadius),
        border: isDark
            ? Border.all(color: Colors.white.withValues(alpha: 0.12))
            : null,
      ),
      textStyle: TextStyle(
        color: tooltipFg,
        fontSize: chrome.secondaryFontSize,
        fontWeight: FontWeight.w500,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      waitDuration: const Duration(milliseconds: 500),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: palette.selectionFill,
      selectionHandleColor: accent,
    ),
  );
  _materialThemeCache[base] = (style: style, theme: resolved);
  return resolved;
}
