import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'json_tree_metrics.dart';

/// Derived layout measurements for chrome widgets (`JsonTreeSearchBar`,
/// `JsonTreeSelectionBar`, `JsonEditorToolbar`, `JsonTreeStatusBar`, and context
/// menus) and adaptive row controls scaled from [JsonEditorMetrics].
@immutable
class JsonEditorChromeMetrics {
  const JsonEditorChromeMetrics._({
    required this.fontSize,
    required this.secondaryFontSize,
    required this.barPadding,
    required this.buttonExtent,
    required this.buttonHorizontalPadding,
    required this.buttonRadius,
    required this.menuItemHeight,
    required this.toggleExtent,
    required this.clearButtonExtent,
    required this.iconSize,
    required this.toggleIconSize,
    required this.toggleFontSize,
    required this.searchInputVerticalPadding,
    required this.searchBoxInnerVerticalPadding,
    required this.breadcrumbItemPadding,
    required this.pillPadding,
    required this.separatorIconSize,
    required this.menuIconSize,
    required this.menuHorizontalPadding,
  });

  /// Computes chrome measurements derived from [metrics].
  factory JsonEditorChromeMetrics.from(JsonEditorMetrics metrics) {
    final fontSize = (metrics.fontSize - 1).clamp(11.5, 15.0).toDouble();
    final secondaryFontSize = (fontSize - 0.5).clamp(11.0, 14.0).toDouble();
    final verticalPadding = (metrics.verticalPadding * 0.75 + 1.5)
        .clamp(1.5, 8.0)
        .toDouble();
    final horizontalPadding = (metrics.horizontalPadding + 6.0)
        .clamp(6.0, 16.0)
        .toDouble();
    final buttonExtent = metrics.actionExtent <= 24
        ? (metrics.actionExtent + 6.0).clamp(28.0, 30.0).toDouble()
        : metrics.actionExtent.clamp(30.0, 40.0).toDouble();
    final buttonHorizontalPadding = (metrics.horizontalPadding + 8.0)
        .clamp(8.0, 14.0)
        .toDouble();
    final buttonRadius = (metrics.borderRadius * 0.6)
        .clamp(4.0, 8.0)
        .toDouble();
    final toggleExtent = metrics.actionExtent.clamp(20.0, 30.0).toDouble();
    final clearButtonExtent = (metrics.actionExtent * 0.9)
        .clamp(18.0, 28.0)
        .toDouble();
    final iconSize = (buttonExtent * 0.54).clamp(14.0, 18.0).toDouble();
    final toggleIconSize = (toggleExtent * 0.62).clamp(13.0, 18.0).toDouble();
    final toggleFontSize = (fontSize * 0.92).clamp(10.5, 13.5).toDouble();
    final searchInputVerticalPadding = (metrics.verticalPadding * 0.5 + 2.0)
        .clamp(2.0, 6.0)
        .toDouble();
    final searchBoxInnerVerticalPadding = (metrics.verticalPadding * 0.35 + 1.5)
        .clamp(1.5, 5.0)
        .toDouble();
    final breadcrumbItemPadding = EdgeInsets.symmetric(
      horizontal: (metrics.horizontalPadding + 1.0).clamp(3.0, 8.0).toDouble(),
      vertical: (metrics.verticalPadding * 0.5 + 1.0)
          .clamp(1.0, 5.0)
          .toDouble(),
    );
    final pillPadding = EdgeInsets.symmetric(
      horizontal: (metrics.horizontalPadding + 3.0).clamp(5.0, 10.0).toDouble(),
      vertical: (metrics.verticalPadding * 0.25 + 1.0)
          .clamp(1.0, 4.0)
          .toDouble(),
    );
    final separatorIconSize = (fontSize + 1.5).clamp(12.0, 18.0).toDouble();
    final menuIconSize = (metrics.menuItemHeight * 0.44)
        .clamp(14.0, 20.0)
        .toDouble();
    final menuHorizontalPadding = (metrics.horizontalPadding + 6.0)
        .clamp(8.0, 16.0)
        .toDouble();

    return JsonEditorChromeMetrics._(
      fontSize: fontSize,
      secondaryFontSize: secondaryFontSize,
      barPadding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      buttonExtent: buttonExtent,
      buttonHorizontalPadding: buttonHorizontalPadding,
      buttonRadius: buttonRadius,
      menuItemHeight: metrics.menuItemHeight,
      toggleExtent: toggleExtent,
      clearButtonExtent: clearButtonExtent,
      iconSize: iconSize,
      toggleIconSize: toggleIconSize,
      toggleFontSize: toggleFontSize,
      searchInputVerticalPadding: searchInputVerticalPadding,
      searchBoxInnerVerticalPadding: searchBoxInnerVerticalPadding,
      breadcrumbItemPadding: breadcrumbItemPadding,
      pillPadding: pillPadding,
      separatorIconSize: separatorIconSize,
      menuIconSize: menuIconSize,
      menuHorizontalPadding: menuHorizontalPadding,
    );
  }

  /// Resolves checkbox hit-box extent from [metrics].
  static double selectionExtentFor(JsonEditorMetrics metrics) =>
      math.max(metrics.actionExtent, 16.0);

  /// Resolves adaptive checkbox glyph size from [scaledFontSize] and
  /// [selectionExtent].
  static double checkboxIconSizeFor({
    required double scaledFontSize,
    required double selectionExtent,
  }) {
    return math.min(
      math.max(scaledFontSize * 1.2, selectionExtent * 0.6),
      selectionExtent * 0.85,
    );
  }

  /// Resolves adaptive row action icon size from [actionExtent].
  static double rowActionIconSizeFor(double actionExtent) =>
      (actionExtent * 0.65).clamp(12.0, 22.0).toDouble();

  /// Primary text size for bar labels, breadcrumbs, and menu entries.
  final double fontSize;

  /// Secondary text size for match status, selection pills, and error text.
  final double secondaryFontSize;

  /// Default outer padding for search, selection, and footer bars.
  final EdgeInsetsGeometry barPadding;

  /// Square hit-box extent for bar action buttons.
  final double buttonExtent;

  /// Horizontal padding inside labeled chrome buttons.
  final double buttonHorizontalPadding;

  /// Corner radius shared by chrome buttons, menus, and notices.
  final double buttonRadius;

  /// Row height for shared menu items.
  final double menuItemHeight;

  /// Square extent for search-bar mode toggle buttons.
  final double toggleExtent;

  /// Square hit-box extent for the search-bar clear button.
  final double clearButtonExtent;

  /// Icon size for primary bar action buttons.
  final double iconSize;

  /// Icon size for search-bar icon and filter toggle.
  final double toggleIconSize;

  /// Monospace font size for `Aa`, `ab`, and `.*` toggles.
  final double toggleFontSize;

  /// Vertical content padding inside the search input field.
  final double searchInputVerticalPadding;

  /// Vertical inner padding around the search input row.
  final double searchBoxInnerVerticalPadding;

  /// Padding around each breadcrumb segment in the footer.
  final EdgeInsetsGeometry breadcrumbItemPadding;

  /// Padding inside the footer's selected-count pill.
  final EdgeInsetsGeometry pillPadding;

  /// Size of the breadcrumb separator icon.
  final double separatorIconSize;

  /// Size of leading icons in context-menu entries.
  final double menuIconSize;

  /// Horizontal leading/trailing spacing in context-menu entries.
  final double menuHorizontalPadding;
}
