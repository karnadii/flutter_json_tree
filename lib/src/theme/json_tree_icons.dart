import 'package:material_ui/material_ui.dart';

/// Configurable icon set used across `JsonTree`, its search bar, footer,
/// selection checkboxes, and context menus.
@immutable
class JsonTreeIcons {
  /// Creates an icon set with Material defaults.
  const JsonTreeIcons({
    this.expanded = Icons.expand_more,
    this.collapsed = Icons.chevron_right,
    this.copyValue = Icons.copy_rounded,
    this.copyPath = Icons.link_rounded,
    this.copied = Icons.check_rounded,
    this.copySelected = Icons.copy_all_rounded,
    this.selectAll = Icons.select_all_rounded,
    this.expandSubtree = Icons.unfold_more_rounded,
    this.collapseSubtree = Icons.unfold_less_rounded,
    this.expandAll = Icons.unfold_more,
    this.collapseAll = Icons.unfold_less,
    this.collapseToDepth = Icons.vertical_align_center,
    this.expandPath = Icons.subdirectory_arrow_right_rounded,
    this.checkboxChecked = Icons.check_box,
    this.checkboxUnchecked = Icons.check_box_outline_blank,
    this.checkboxIndeterminate = Icons.indeterminate_check_box,
    this.search = Icons.search,
    this.clearSearch = Icons.clear,
    this.clearSelection = Icons.clear,
    this.closeSearch = Icons.close_rounded,
    this.filter = Icons.filter_alt_outlined,
    this.previousMatch = Icons.keyboard_arrow_up,
    this.nextMatch = Icons.keyboard_arrow_down,
    this.breadcrumbSeparator = Icons.chevron_right_rounded,
    this.showFullValue = Icons.open_in_full,
  });

  /// Icon shown for an expanded collection.
  final IconData expanded;

  /// Icon shown for a collapsed collection.
  final IconData collapsed;

  /// Icon for copying a single value or subtree JSON.
  final IconData copyValue;

  /// Icon for copying a node's JSONPath.
  final IconData copyPath;

  /// Confirmation icon shown briefly after copying.
  final IconData copied;

  /// Icon for copying selected nodes.
  final IconData copySelected;

  /// Icon for selecting all visible rows.
  final IconData selectAll;

  /// Icon for expanding a collection subtree.
  final IconData expandSubtree;

  /// Icon for collapsing a collection subtree.
  final IconData collapseSubtree;

  /// Icon for expanding every collection.
  final IconData expandAll;

  /// Icon for collapsing every collection.
  final IconData collapseAll;

  /// Icon for collapsing collections to the focused depth.
  final IconData collapseToDepth;

  /// Icon for revealing and expanding the path to a node.
  final IconData expandPath;

  /// Icon for a selected row checkbox.
  final IconData checkboxChecked;

  /// Icon for an unselected row checkbox.
  final IconData checkboxUnchecked;

  /// Icon for a partially selected collection checkbox.
  final IconData checkboxIndeterminate;

  /// Leading icon in the built-in search bar.
  final IconData search;

  /// Clear button icon in the built-in search bar.
  final IconData clearSearch;

  /// Clear-selection icon in the selection bar and footer.
  final IconData clearSelection;

  /// Close button icon in the built-in search bar.
  final IconData closeSearch;

  /// Toggle icon for the filter-to-matches search mode.
  final IconData filter;

  /// Previous-match button icon in the built-in search bar.
  final IconData previousMatch;

  /// Next-match button icon in the built-in search bar.
  final IconData nextMatch;

  /// Separator icon between breadcrumb segments in the footer.
  final IconData breadcrumbSeparator;

  /// Icon for opening the full value of a primitive node.
  final IconData showFullValue;

  /// The default Material icon set.
  static const JsonTreeIcons defaults = JsonTreeIcons();

  /// Returns a copy with selected icons replaced.
  JsonTreeIcons copyWith({
    IconData? expanded,
    IconData? collapsed,
    IconData? copyValue,
    IconData? copyPath,
    IconData? copied,
    IconData? copySelected,
    IconData? selectAll,
    IconData? expandSubtree,
    IconData? collapseSubtree,
    IconData? expandAll,
    IconData? collapseAll,
    IconData? collapseToDepth,
    IconData? expandPath,
    IconData? checkboxChecked,
    IconData? checkboxUnchecked,
    IconData? checkboxIndeterminate,
    IconData? search,
    IconData? clearSearch,
    IconData? clearSelection,
    IconData? closeSearch,
    IconData? filter,
    IconData? previousMatch,
    IconData? nextMatch,
    IconData? breadcrumbSeparator,
    IconData? showFullValue,
  }) {
    return JsonTreeIcons(
      expanded: expanded ?? this.expanded,
      collapsed: collapsed ?? this.collapsed,
      copyValue: copyValue ?? this.copyValue,
      copyPath: copyPath ?? this.copyPath,
      copied: copied ?? this.copied,
      copySelected: copySelected ?? this.copySelected,
      selectAll: selectAll ?? this.selectAll,
      expandSubtree: expandSubtree ?? this.expandSubtree,
      collapseSubtree: collapseSubtree ?? this.collapseSubtree,
      expandAll: expandAll ?? this.expandAll,
      collapseAll: collapseAll ?? this.collapseAll,
      collapseToDepth: collapseToDepth ?? this.collapseToDepth,
      expandPath: expandPath ?? this.expandPath,
      checkboxChecked: checkboxChecked ?? this.checkboxChecked,
      checkboxUnchecked: checkboxUnchecked ?? this.checkboxUnchecked,
      checkboxIndeterminate:
          checkboxIndeterminate ?? this.checkboxIndeterminate,
      search: search ?? this.search,
      clearSearch: clearSearch ?? this.clearSearch,
      clearSelection: clearSelection ?? this.clearSelection,
      closeSearch: closeSearch ?? this.closeSearch,
      filter: filter ?? this.filter,
      previousMatch: previousMatch ?? this.previousMatch,
      nextMatch: nextMatch ?? this.nextMatch,
      breadcrumbSeparator: breadcrumbSeparator ?? this.breadcrumbSeparator,
      showFullValue: showFullValue ?? this.showFullValue,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeIcons &&
          expanded == other.expanded &&
          collapsed == other.collapsed &&
          copyValue == other.copyValue &&
          copyPath == other.copyPath &&
          copied == other.copied &&
          copySelected == other.copySelected &&
          selectAll == other.selectAll &&
          expandSubtree == other.expandSubtree &&
          collapseSubtree == other.collapseSubtree &&
          expandAll == other.expandAll &&
          collapseAll == other.collapseAll &&
          collapseToDepth == other.collapseToDepth &&
          expandPath == other.expandPath &&
          checkboxChecked == other.checkboxChecked &&
          checkboxUnchecked == other.checkboxUnchecked &&
          checkboxIndeterminate == other.checkboxIndeterminate &&
          search == other.search &&
          clearSearch == other.clearSearch &&
          clearSelection == other.clearSelection &&
          closeSearch == other.closeSearch &&
          filter == other.filter &&
          previousMatch == other.previousMatch &&
          nextMatch == other.nextMatch &&
          breadcrumbSeparator == other.breadcrumbSeparator &&
          showFullValue == other.showFullValue;

  @override
  int get hashCode => Object.hashAll([
    expanded,
    collapsed,
    copyValue,
    copyPath,
    copied,
    copySelected,
    selectAll,
    expandSubtree,
    collapseSubtree,
    expandAll,
    collapseAll,
    collapseToDepth,
    expandPath,
    checkboxChecked,
    checkboxUnchecked,
    checkboxIndeterminate,
    search,
    clearSearch,
    clearSelection,
    closeSearch,
    filter,
    previousMatch,
    nextMatch,
    breadcrumbSeparator,
    showFullValue,
  ]);
}
