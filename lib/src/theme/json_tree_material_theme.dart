import 'package:material_ui/material_ui.dart';

import 'color_contrast.dart';
import 'json_tree_style.dart';

/// Material controls used inside a tree share its resolved palette.
ThemeData jsonEditorMaterialTheme(BuildContext context, JsonEditorStyle style) {
  final base = Theme.of(context);
  final palette = style.palette;
  final surface = palette.background ?? base.colorScheme.surface;
  final foreground = palette.foreground ?? palette.bracket;
  final accent = palette.focusRing;
  final onAccent =
      contrastRatio(Colors.white, accent) >= contrastRatio(Colors.black, accent)
      ? Colors.white
      : Colors.black;
  final scheme = base.colorScheme.copyWith(
    brightness: ThemeData.estimateBrightnessForColor(surface),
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
    error: palette.error ?? base.colorScheme.error,
  );
  return base.copyWith(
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
    popupMenuTheme: PopupMenuThemeData(color: surface),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: palette.selectionFill,
      selectionHandleColor: accent,
    ),
  );
}
