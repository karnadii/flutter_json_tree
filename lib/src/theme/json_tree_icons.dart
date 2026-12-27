import 'package:material_ui/material_ui.dart';

/// Configurable icon set used across `JsonTree`, its search bar, footer,
/// selection checkboxes, and context menus.
@immutable
final class JsonEditorIcons {
  /// Creates an icon set with Material defaults.
  const JsonEditorIcons({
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
    this.replace = Icons.find_replace_rounded,
    this.replaceAll = Icons.published_with_changes_rounded,
    this.breadcrumbSeparator = Icons.chevron_right_rounded,
    this.showFullValue = Icons.open_in_full,
    this.edit = Icons.edit_outlined,
    this.insert = Icons.add_rounded,
    this.insertBefore = Icons.vertical_align_top_rounded,
    this.insertAfter = Icons.vertical_align_bottom_rounded,
    this.insertInside = Icons.subdirectory_arrow_right_rounded,
    this.changeType = Icons.swap_horiz_rounded,
    this.cut = Icons.content_cut_rounded,
    this.paste = Icons.content_paste_rounded,
    this.duplicate = Icons.control_point_duplicate_rounded,
    this.remove = Icons.delete_outline_rounded,
    this.undo = Icons.undo_rounded,
    this.redo = Icons.redo_rounded,
    this.more = Icons.more_vert_rounded,
    this.typeString = Icons.abc_rounded,
    this.typeNumber = Icons.tag_rounded,
    this.typeBoolean = Icons.toggle_on_outlined,
    this.typeNull = Icons.block_rounded,
    this.typeObject = Icons.data_object_rounded,
    this.typeArray = Icons.data_array_rounded,
    this.colorPicker = Icons.color_lens_rounded,
    this.dateTimePicker = Icons.event_rounded,
    this.durationPicker = Icons.timer_outlined,
    this.referencePicker = Icons.link_rounded,
    this.goToReference = Icons.arrow_outward_rounded,
    this.sort = Icons.sort_by_alpha_rounded,
    this.transform = Icons.tune_rounded,
    this.csv = Icons.grid_on_rounded,
    this.previewReplace = Icons.checklist_rounded,
    this.dragHandle = Icons.drag_indicator_rounded,
    this.extractSubtree = Icons.subdirectory_arrow_left_rounded,
    this.error = Icons.error_rounded,
    this.warning = Icons.warning_amber_rounded,
    this.info = Icons.info_outline_rounded,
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

  /// Replace-current-match icon in the built-in search bar.
  final IconData replace;

  /// Replace-all-matches icon in the built-in search bar.
  final IconData replaceAll;

  /// Separator icon between breadcrumb segments in the footer.
  final IconData breadcrumbSeparator;

  /// Icon for opening the full value of a primitive node.
  final IconData showFullValue;

  /// Icon for editing a node.
  final IconData edit;

  /// Icon for inserting a node.
  final IconData insert;

  /// Icon for inserting a sibling before a node.
  final IconData insertBefore;

  /// Icon for inserting a sibling after a node.
  final IconData insertAfter;

  /// Icon for inserting a child into a collection.
  final IconData insertInside;

  /// Icon for changing a node's type.
  final IconData changeType;

  /// Icon for cutting a node.
  final IconData cut;

  /// Icon for pasting a node.
  final IconData paste;

  /// Icon for duplicating a node.
  final IconData duplicate;

  /// Icon for removing a node.
  final IconData remove;

  /// Icon for undoing an edit.
  final IconData undo;

  /// Icon for redoing an edit.
  final IconData redo;

  /// Icon opening the remaining actions menu.
  final IconData more;

  /// Icon representing a JSON string type.
  final IconData typeString;

  /// Icon representing a JSON number type.
  final IconData typeNumber;

  /// Icon representing a JSON boolean type.
  final IconData typeBoolean;

  /// Icon representing JSON `null`.
  final IconData typeNull;

  /// Icon representing a JSON object type.
  final IconData typeObject;

  /// Icon representing a JSON array type.
  final IconData typeArray;

  /// Icon for opening the hex color picker.
  final IconData colorPicker;

  /// Icon for opening the date and time picker.
  final IconData dateTimePicker;

  /// Icon of a duration, which opens the duration picker.
  final IconData durationPicker;

  /// Icon of a reference to another node, which opens the reference picker.
  final IconData referencePicker;

  /// Shows the node that a reference names.
  final IconData goToReference;

  /// Icon for sorting a collection's children.
  final IconData sort;

  /// Icon for filtering, sorting, and reshaping a collection.
  final IconData transform;

  /// Icon for importing and exporting CSV.
  final IconData csv;

  /// Shows what a find-and-replace will change.
  final IconData previewReplace;

  /// Handle to drag a row by.
  final IconData dragHandle;

  /// Icon for extracting a subtree as a new document.
  final IconData extractSubtree;

  /// Icon marking a row with a schema validation error.
  final IconData error;

  /// Icon marking a row with a schema validation warning.
  final IconData warning;

  /// Icon marking an informational notice.
  final IconData info;

  /// The default Material icon set.
  static const JsonEditorIcons defaults = JsonEditorIcons();

  /// Returns a copy with selected icons replaced.
  JsonEditorIcons copyWith({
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
    IconData? replace,
    IconData? replaceAll,
    IconData? breadcrumbSeparator,
    IconData? showFullValue,
    IconData? edit,
    IconData? insert,
    IconData? insertBefore,
    IconData? insertAfter,
    IconData? insertInside,
    IconData? changeType,
    IconData? cut,
    IconData? paste,
    IconData? duplicate,
    IconData? remove,
    IconData? undo,
    IconData? redo,
    IconData? more,
    IconData? typeString,
    IconData? typeNumber,
    IconData? typeBoolean,
    IconData? typeNull,
    IconData? typeObject,
    IconData? typeArray,
    IconData? colorPicker,
    IconData? dateTimePicker,
    IconData? durationPicker,
    IconData? referencePicker,
    IconData? goToReference,
    IconData? sort,
    IconData? transform,
    IconData? csv,
    IconData? previewReplace,
    IconData? dragHandle,
    IconData? extractSubtree,
    IconData? error,
    IconData? warning,
    IconData? info,
  }) {
    return JsonEditorIcons(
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
      replace: replace ?? this.replace,
      replaceAll: replaceAll ?? this.replaceAll,
      breadcrumbSeparator: breadcrumbSeparator ?? this.breadcrumbSeparator,
      showFullValue: showFullValue ?? this.showFullValue,
      edit: edit ?? this.edit,
      insert: insert ?? this.insert,
      insertBefore: insertBefore ?? this.insertBefore,
      insertAfter: insertAfter ?? this.insertAfter,
      insertInside: insertInside ?? this.insertInside,
      changeType: changeType ?? this.changeType,
      cut: cut ?? this.cut,
      paste: paste ?? this.paste,
      duplicate: duplicate ?? this.duplicate,
      remove: remove ?? this.remove,
      undo: undo ?? this.undo,
      redo: redo ?? this.redo,
      more: more ?? this.more,
      typeString: typeString ?? this.typeString,
      typeNumber: typeNumber ?? this.typeNumber,
      typeBoolean: typeBoolean ?? this.typeBoolean,
      typeNull: typeNull ?? this.typeNull,
      typeObject: typeObject ?? this.typeObject,
      typeArray: typeArray ?? this.typeArray,
      colorPicker: colorPicker ?? this.colorPicker,
      dateTimePicker: dateTimePicker ?? this.dateTimePicker,
      durationPicker: durationPicker ?? this.durationPicker,
      referencePicker: referencePicker ?? this.referencePicker,
      goToReference: goToReference ?? this.goToReference,
      sort: sort ?? this.sort,
      transform: transform ?? this.transform,
      csv: csv ?? this.csv,
      previewReplace: previewReplace ?? this.previewReplace,
      dragHandle: dragHandle ?? this.dragHandle,
      extractSubtree: extractSubtree ?? this.extractSubtree,
      error: error ?? this.error,
      warning: warning ?? this.warning,
      info: info ?? this.info,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorIcons &&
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
          replace == other.replace &&
          replaceAll == other.replaceAll &&
          breadcrumbSeparator == other.breadcrumbSeparator &&
          showFullValue == other.showFullValue &&
          edit == other.edit &&
          insert == other.insert &&
          insertBefore == other.insertBefore &&
          insertAfter == other.insertAfter &&
          insertInside == other.insertInside &&
          changeType == other.changeType &&
          cut == other.cut &&
          paste == other.paste &&
          duplicate == other.duplicate &&
          remove == other.remove &&
          undo == other.undo &&
          redo == other.redo &&
          more == other.more &&
          typeString == other.typeString &&
          typeNumber == other.typeNumber &&
          typeBoolean == other.typeBoolean &&
          typeNull == other.typeNull &&
          typeObject == other.typeObject &&
          typeArray == other.typeArray &&
          colorPicker == other.colorPicker &&
          dateTimePicker == other.dateTimePicker &&
          durationPicker == other.durationPicker &&
          referencePicker == other.referencePicker &&
          goToReference == other.goToReference &&
          sort == other.sort &&
          transform == other.transform &&
          csv == other.csv &&
          previewReplace == other.previewReplace &&
          dragHandle == other.dragHandle &&
          extractSubtree == other.extractSubtree &&
          error == other.error &&
          warning == other.warning &&
          info == other.info;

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
    replace,
    replaceAll,
    breadcrumbSeparator,
    showFullValue,
    edit,
    insert,
    insertBefore,
    insertAfter,
    insertInside,
    changeType,
    cut,
    paste,
    duplicate,
    remove,
    undo,
    redo,
    more,
    typeString,
    typeNumber,
    typeBoolean,
    typeNull,
    typeObject,
    typeArray,
    colorPicker,
    dateTimePicker,
    durationPicker,
    referencePicker,
    goToReference,
    sort,
    transform,
    csv,
    previewReplace,
    dragHandle,
    extractSubtree,
    error,
    warning,
    info,
  ]);
}
