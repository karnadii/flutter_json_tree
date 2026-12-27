import 'package:meta/meta.dart';

import '../core/json_edit_validation.dart';
import '../core/json_node.dart';

/// Localizable labels for the editing UI.
///
/// Pure Dart so the editing core can expose it from
/// `flutter_json_tree_core.dart` without pulling in Flutter. Nested on
/// `JsonEditorStrings` as its `edit` field.
@immutable
class JsonEditorEditStrings {
  /// Creates editing labels with English defaults.
  const JsonEditorEditStrings({
    this.edit = 'Edit',
    this.editKey = 'Edit key',
    this.editValue = 'Edit value',
    this.changeType = 'Change type',
    this.insert = 'Insert',
    this.insertBefore = 'Insert before',
    this.insertAfter = 'Insert after',
    this.insertInside = 'Insert inside',
    this.insertProperty = 'Insert property',
    this.insertItem = 'Insert item',
    this.duplicate = 'Duplicate',
    this.remove = 'Remove',
    this.cut = 'Cut',
    this.copy = 'Copy',
    this.paste = 'Paste',
    this.pasteInside = 'Paste inside',
    this.undo = 'Undo',
    this.redo = 'Redo',
    this.moreActions = 'More actions',
    this.removeMultipleTemplate = 'Remove {count}',
    this.duplicateMultipleTemplate = 'Duplicate {count}',
    this.cutMultipleTemplate = 'Cut {count}',
    this.typeString = 'String',
    this.typeNumber = 'Number',
    this.typeBoolean = 'Boolean',
    this.typeNull = 'Null',
    this.typeObject = 'Object',
    this.typeArray = 'Array',
    this.editNodeTitle = 'Edit node',
    this.newNodeTitle = 'New node',
    this.keyLabel = 'Key',
    this.typeLabel = 'Type',
    this.valueLabel = 'Value',
    this.valuePlaceholderHint = 'value, {} or []',
    this.save = 'Save',
    this.cancel = 'Cancel',
    this.unsavedChanges = 'Unsaved changes',
    this.invalidNumber = 'Enter a valid number',
    this.updatedAnnouncement = 'Updated',
    this.removedAnnouncement = 'Removed',
    this.pastedAnnouncement = 'Pasted',
    this.undoneAnnouncement = 'Undone',
    this.redoneAnnouncement = 'Redone',
    this.editValueOfTemplate = 'Edit value of {key}',
    this.editKeyOfTemplate = 'Edit key of {key}',
    this.errorNodeNotFound = 'The target node does not exist.',
    this.errorCannotRemoveRoot = 'The root node cannot be removed.',
    this.errorCannotMoveRoot = 'The root node cannot be moved.',
    this.errorCannotDuplicateRoot = 'The root node cannot be duplicated.',
    this.errorCannotMoveIntoSelf =
        'A node cannot be moved into itself or its own descendants.',
    this.errorInvalidParent = 'The destination is not an object or array.',
    this.errorInvalidTarget = 'The target node cannot be edited.',
    this.errorMissingKey = 'An object property needs a key.',
    this.errorDuplicateKey = 'A sibling already uses that key.',
    this.errorInvalidArrayIndex = 'The array index is out of range.',
    this.errorInvalidKind = 'The requested kind cannot be created by an edit.',
    this.errorInvalidValue =
        'The value is not JSON-compatible with the requested kind.',
    this.errorMaxDepthExceeded = 'The edit would exceed the maximum depth.',
    this.errorMaxNodesExceeded =
        'The edit would exceed the maximum node count.',
    this.errorRejectedByValidator = 'The edit was rejected.',
    this.permissionRestricted = 'Editing is restricted by permissions.',
    this.replaceHint = 'Replace',
    this.replace = 'Replace',
    this.replaceAll = 'Replace all',
    this.toggleReplace = 'Toggle replace',
    this.replaceScopeAll = 'All',
    this.replaceScopeKeys = 'Keys',
    this.replaceScopeValues = 'Values',
    this.replacedAnnouncementTemplate = 'Replaced {count}',
    this.replacedWithSkippedAnnouncementTemplate =
        'Replaced {replaced}, skipped {skipped}',
    this.pickColor = 'Pick color',
    this.pickDateTime = 'Pick date or time',
    this.dateLabel = 'Date',
    this.timeLabel = 'Time',
    this.hourLabel = 'Hour',
    this.minuteLabel = 'Minute',
    this.increaseHour = 'Increase hour',
    this.decreaseHour = 'Decrease hour',
    this.increaseMinute = 'Increase minute',
    this.decreaseMinute = 'Decrease minute',
    this.invalidTime = 'Enter a time from 00:00 to 23:59',
    this.apply = 'Apply',
    this.colorHexLabel = 'Hex',
    this.invalidHexColor = 'Enter a hex color like #RRGGBB',
    this.sort = 'Sort',
    this.sortKeysAscending = 'Keys ascending',
    this.sortKeysDescending = 'Keys descending',
    this.sortValuesAscending = 'Values ascending',
    this.sortValuesDescending = 'Values descending',
    this.extractSubtree = 'Extract as document',
    this.extractedAnnouncement = 'Extracted as new document',
    this.errorCannotExtractRoot = 'The root node cannot be extracted.',
    this.allowedValues = 'Allowed values',
    this.newObject = 'New object',
    this.newArray = 'New array',
    this.pasteJson = 'Paste JSON',
    this.errorClipboardNotJson = 'The clipboard has no valid JSON.',
    this.findValueHint = 'Find a value',
    this.transform = 'Transform',
    this.transformFilter = 'Filter',
    this.addCondition = 'Add condition',
    this.removeCondition = 'Remove condition',
    this.editAsJsonPath = 'Edit as JSONPath',
    this.useConditions = 'Use conditions',
    this.sortBy = 'Sort by',
    this.keepOrder = 'Keep the order',
    this.ascending = 'Ascending',
    this.descending = 'Descending',
    this.fields = 'Fields',
    this.allFields = 'All fields',
    this.valuesOnly = 'Only the values, without the field name',
    this.wholeItem = 'Item',
    this.operatorContains = 'contains',
    this.operatorExists = 'exists',
    this.operatorMissing = 'is missing',
    this.preview = 'Preview',
    this.previewCountTemplate = '{count} of {total} items',
    this.previewFirstTemplate = 'showing the first {count}',
    this.importCsv = 'Import CSV',
    this.importAction = 'Import',
    this.csvHint = 'Paste CSV or cells of a spreadsheet',
    this.csvAutomaticTemplate = 'Automatic ({delimiter})',
    this.csvNestedNames = 'Dots in names make nested objects',
    this.csvConvertValues = 'Recognize numbers, true, false, and empty cells',
    this.errorCsvQuote = 'A quote is not closed',
    this.moveUp = 'Move up',
    this.moveDown = 'Move down',
    this.dragToMove = 'Drag to move',
    this.previewReplace = 'Preview changes',
    this.replaceCountTemplate = 'Replace {count}',
    this.replaceSelectionTemplate = '{selected} of {count} replacements',
    this.replaceNothing = 'Nothing to replace',
    this.replaceSelectAll = 'Select all',
    this.replacedKey = 'key',
    this.replaceInvalidValue = 'Not a valid value here',
    this.replaceCollection = 'Objects and arrays stay as they are',
    this.replaceLineTemplate = 'Line {line}',
    this.pickDuration = 'Pick duration',
    this.yearsLabel = 'Years',
    this.monthsLabel = 'Months',
    this.daysLabel = 'Days',
    this.hoursLabel = 'Hours',
    this.minutesLabel = 'Minutes',
    this.secondsLabel = 'Seconds',
    this.millisecondsLabel = 'Milliseconds',
    this.microsecondsLabel = 'Microseconds',
    this.storedAsTemplate = 'Stored as: {format}',
    this.durationTooLong = 'Too long for a number',
    this.increaseTemplate = 'Increase {name}',
    this.decreaseTemplate = 'Decrease {name}',
    this.pickReference = 'Pick reference',
    this.pickReferenceHint = 'Search or tap to choose',
  });

  /// Menu label for editing a node.
  final String edit;

  /// Menu label for editing an object property key.
  final String editKey;

  /// Menu label for editing a node value.
  final String editValue;

  /// Menu label for changing a node's type.
  final String changeType;

  /// Menu label for inserting a sibling or child.
  final String insert;

  /// Menu label for inserting a sibling before a node.
  final String insertBefore;

  /// Menu label for inserting a sibling after a node.
  final String insertAfter;

  /// Menu label for inserting a child into a collection.
  final String insertInside;

  /// Menu label for inserting a property into an object.
  final String insertProperty;

  /// Menu label for inserting an item into an array.
  final String insertItem;

  /// Menu label for duplicating a node.
  final String duplicate;

  /// Menu label for removing a node.
  final String remove;

  /// Menu label for cutting a node.
  final String cut;

  /// Menu label for copying a node.
  final String copy;

  /// Menu label for pasting a sibling.
  final String paste;

  /// Menu label for pasting into a collection.
  final String pasteInside;

  /// Menu label for undoing an edit.
  final String undo;

  /// Menu label for redoing an edit.
  final String redo;

  /// Menu label opening the remaining actions.
  final String moreActions;

  /// Template for [removeMultiple], using the `{count}` placeholder.
  final String removeMultipleTemplate;

  /// Template for [duplicateMultiple], using the `{count}` placeholder.
  final String duplicateMultipleTemplate;

  /// Template for [cutMultiple], using the `{count}` placeholder.
  final String cutMultipleTemplate;

  /// Type name for a JSON string.
  final String typeString;

  /// Type name for a JSON number.
  final String typeNumber;

  /// Type name for a JSON boolean.
  final String typeBoolean;

  /// Type name for JSON `null`.
  final String typeNull;

  /// Type name for a JSON object.
  final String typeObject;

  /// Type name for a JSON array.
  final String typeArray;

  /// Title of the inline or modal editor for an existing node.
  final String editNodeTitle;

  /// Title of the inline or modal editor for a new node.
  final String newNodeTitle;

  /// Label of the key input.
  final String keyLabel;

  /// Label of the type selector.
  final String typeLabel;

  /// Label of the value input.
  final String valueLabel;

  /// Hint shown in the value input.
  final String valuePlaceholderHint;

  /// Label of the save action.
  final String save;

  /// Label of the cancel action.
  final String cancel;

  /// Warning shown while an editor holds uncommitted changes.
  final String unsavedChanges;

  /// Validation message for a malformed number input.
  final String invalidNumber;

  /// Announcement made after a node is updated.
  final String updatedAnnouncement;

  /// Announcement made after a node is removed.
  final String removedAnnouncement;

  /// Announcement made after a node is pasted.
  final String pastedAnnouncement;

  /// Announcement made after an edit is undone.
  final String undoneAnnouncement;

  /// Announcement made after an edit is redone.
  final String redoneAnnouncement;

  /// Template for [editValueOf], using the `{key}` placeholder.
  final String editValueOfTemplate;

  /// Template for [editKeyOf], using the `{key}` placeholder.
  final String editKeyOfTemplate;

  /// Message for [JsonEditErrorCode.nodeNotFound].
  final String errorNodeNotFound;

  /// Message for [JsonEditErrorCode.cannotRemoveRoot].
  final String errorCannotRemoveRoot;

  /// Message for [JsonEditErrorCode.cannotMoveRoot].
  final String errorCannotMoveRoot;

  /// Message for [JsonEditErrorCode.cannotDuplicateRoot].
  final String errorCannotDuplicateRoot;

  /// Message for [JsonEditErrorCode.cannotMoveIntoSelf].
  final String errorCannotMoveIntoSelf;

  /// Message for [JsonEditErrorCode.invalidParent].
  final String errorInvalidParent;

  /// Message for [JsonEditErrorCode.invalidTarget].
  final String errorInvalidTarget;

  /// Message for [JsonEditErrorCode.missingKey].
  final String errorMissingKey;

  /// Message for [JsonEditErrorCode.duplicateKey].
  final String errorDuplicateKey;

  /// Message for [JsonEditErrorCode.indexOutOfRange].
  final String errorInvalidArrayIndex;

  /// Message for [JsonEditErrorCode.invalidKind].
  final String errorInvalidKind;

  /// Message for [JsonEditErrorCode.invalidValue].
  final String errorInvalidValue;

  /// Message for [JsonEditErrorCode.maxDepthExceeded].
  final String errorMaxDepthExceeded;

  /// Message for [JsonEditErrorCode.maxNodesExceeded].
  final String errorMaxNodesExceeded;

  /// Message for [JsonEditErrorCode.rejectedByValidator].
  final String errorRejectedByValidator;

  /// Reason shown when a permission gate restricts whole-document editing.
  final String permissionRestricted;

  /// Hint text of the replace input.
  final String replaceHint;

  /// Tooltip and label of the replace-current-match action.
  final String replace;

  /// Tooltip and label of the replace-all-matches action.
  final String replaceAll;

  /// Tooltip of the chevron that shows or hides the replace row.
  final String toggleReplace;

  /// Scope label matching both keys and values.
  final String replaceScopeAll;

  /// Scope label matching object keys only.
  final String replaceScopeKeys;

  /// Scope label matching primitive values only.
  final String replaceScopeValues;

  /// Template for [replacedAnnouncement], using the `{count}` placeholder.
  final String replacedAnnouncementTemplate;

  /// Template for [replacedWithSkippedAnnouncement], using the `{replaced}`
  /// and `{skipped}` placeholders.
  final String replacedWithSkippedAnnouncementTemplate;

  /// Tooltip and title of the hex color picker.
  final String pickColor;

  /// Tooltip and title of the date and time picker.
  final String pickDateTime;

  /// Caption of the calendar section in the date and time picker.
  final String dateLabel;

  /// Caption of the clock section in the date and time picker.
  final String timeLabel;

  /// Label of the hour field in the date and time picker.
  final String hourLabel;

  /// Label of the minute field in the date and time picker.
  final String minuteLabel;

  /// Accessible label for the increase hour button.
  final String increaseHour;

  /// Accessible label for the decrease hour button.
  final String decreaseHour;

  /// Accessible label for the increase minute button.
  final String increaseMinute;

  /// Accessible label for the decrease minute button.
  final String decreaseMinute;

  /// Error shown when the hour or minute field holds an invalid value.
  final String invalidTime;

  /// Label of the button that confirms a picker value.
  final String apply;

  /// Label of the hex input in the color picker.
  final String colorHexLabel;

  /// Validation message for a malformed hex color input.
  final String invalidHexColor;

  /// Menu label for the sort submenu.
  final String sort;

  /// Menu label for sorting object children by key, ascending.
  final String sortKeysAscending;

  /// Menu label for sorting object children by key, descending.
  final String sortKeysDescending;

  /// Menu label for sorting children by value, ascending.
  final String sortValuesAscending;

  /// Menu label for sorting children by value, descending.
  final String sortValuesDescending;

  /// Menu label for extracting a subtree as the whole document.
  final String extractSubtree;

  /// Announcement made after a subtree is extracted.
  final String extractedAnnouncement;

  /// Message for [JsonEditErrorCode.cannotExtractRoot].
  final String errorCannotExtractRoot;

  /// Label above schema enum suggestion chips in the node editor.
  final String allowedValues;

  /// Button that starts an empty document with an object.
  final String newObject;

  /// Button that starts an empty document with an array.
  final String newArray;

  /// Button that starts an empty document with the JSON on the clipboard.
  final String pasteJson;

  /// Shown when [pasteJson] finds no JSON on the clipboard.
  final String errorClipboardNotJson;

  /// Hint of the search field above a long list of allowed values.
  final String findValueHint;

  /// Title and action for filtering, sorting, and reshaping a collection.
  final String transform;

  /// Heading of the conditions in the transform window.
  final String transformFilter;

  /// Adds a condition to the filter.
  final String addCondition;

  /// Removes a condition from the filter.
  final String removeCondition;

  /// Switches the filter from conditions to text.
  final String editAsJsonPath;

  /// Switches the filter from text back to conditions.
  final String useConditions;

  /// Heading of the sorting in the transform window.
  final String sortBy;

  /// The choice to sort by nothing.
  final String keepOrder;

  /// Sorts from the smallest value.
  final String ascending;

  /// Sorts from the largest value.
  final String descending;

  /// Heading of the fields to keep in the transform window.
  final String fields;

  /// The choice to keep every field.
  final String allFields;

  /// The choice to turn each item into the value of one field.
  final String valuesOnly;

  /// Stands for an item itself instead of one of its fields.
  final String wholeItem;

  /// Condition that a text contains another one.
  final String operatorContains;

  /// Condition that an item has a field.
  final String operatorExists;

  /// Condition that an item does not have a field.
  final String operatorMissing;

  /// Heading of the result in the transform window.
  final String preview;

  /// Template for [previewCount], using `{count}` and `{total}`.
  final String previewCountTemplate;

  /// Template for the note that a preview is cut off, using `{count}`.
  final String previewFirstTemplate;

  /// Title of the CSV import window.
  final String importCsv;

  /// Button that takes over the rows of the CSV import window.
  final String importAction;

  /// Placeholder of the text in the CSV import window.
  final String csvHint;

  /// Choice that finds the separator of a CSV text; `{delimiter}` is replaced
  /// by the one it found.
  final String csvAutomaticTemplate;

  /// Checkbox of the CSV import that turns the column `address.city` into an
  /// object.
  final String csvNestedNames;

  /// Checkbox of the CSV import; without it every cell is text.
  final String csvConvertValues;

  /// Error for CSV text with a missing quote.
  final String errorCsvQuote;

  /// Moves a row before the one above it.
  final String moveUp;

  /// Moves a row after the one below it.
  final String moveDown;

  /// Tooltip of the handle that moves a row.
  final String dragToMove;

  /// Tooltip and window title of the preview of a find-and-replace.
  final String previewReplace;

  /// Confirms the replacements the user kept, with `{count}`.
  final String replaceCountTemplate;

  /// How many replacements are kept, using `{selected}` and `{count}`.
  final String replaceSelectionTemplate;

  /// Shown when a find-and-replace changes nothing.
  final String replaceNothing;

  /// Label of the checkbox that keeps every replacement, or none.
  final String replaceSelectAll;

  /// Marks a replacement that changes the name of a key.
  final String replacedKey;

  /// Why a value cannot be replaced: the new text is another kind of value.
  final String replaceInvalidValue;

  /// Why a table cell cannot be replaced: it holds an object or array.
  final String replaceCollection;

  /// Says where a replacement in Code is, using `{line}`.
  final String replaceLineTemplate;

  /// Tooltip and window title of the duration picker.
  final String pickDuration;

  /// Label of the years field in the duration picker.
  final String yearsLabel;

  /// Label of the months field in the duration picker.
  final String monthsLabel;

  /// Label of the days field in the duration picker, and name of the unit.
  final String daysLabel;

  /// Label of the hours field in the duration picker, and name of the unit.
  final String hoursLabel;

  /// Label of the minutes field in the duration picker, and name of the unit.
  final String minutesLabel;

  /// Label of the seconds field in the duration picker, and name of the unit.
  final String secondsLabel;

  /// Name of the unit in the duration picker.
  final String millisecondsLabel;

  /// Name of the unit in the duration picker.
  final String microsecondsLabel;

  /// Says how the duration is stored, using `{format}`.
  final String storedAsTemplate;

  /// Shown when a duration does not fit in a number.
  final String durationTooLong;

  /// Tooltip of the button that counts a field up, using `{name}`.
  final String increaseTemplate;

  /// Tooltip of the button that counts a field down, using `{name}`.
  final String decreaseTemplate;

  /// Tooltip and window title of the reference picker.
  final String pickReference;

  /// Shown in the reference picker before a node is chosen.
  final String pickReferenceHint;

  /// The default English editing labels.
  static const JsonEditorEditStrings defaults = JsonEditorEditStrings();

  /// Label for removing [count] selected nodes.
  String removeMultiple(int count) =>
      removeMultipleTemplate.replaceAll('{count}', '$count');

  /// Label for duplicating [count] selected nodes.
  String duplicateMultiple(int count) =>
      duplicateMultipleTemplate.replaceAll('{count}', '$count');

  /// Label for cutting [count] selected nodes.
  String cutMultiple(int count) =>
      cutMultipleTemplate.replaceAll('{count}', '$count');

  /// Announcement for [count] replaced occurrences.
  String replacedAnnouncement(int count) =>
      replacedAnnouncementTemplate.replaceAll('{count}', '$count');

  /// Announcement for [replaced] occurrences with [skipped] candidates left
  /// untouched.
  String replacedWithSkippedAnnouncement({
    required int replaced,
    required int skipped,
  }) => replacedWithSkippedAnnouncementTemplate
      .replaceAll('{replaced}', '$replaced')
      .replaceAll('{skipped}', '$skipped');

  /// Localized type name for [kind].
  ///
  /// Circular references point at a collection, so they display as
  /// [typeObject]; synthetic closing-bracket rows have no editable type and
  /// return an empty string.
  String typeName(JsonNodeKind kind) => switch (kind) {
    JsonNodeKind.string => typeString,
    JsonNodeKind.number => typeNumber,
    JsonNodeKind.boolean => typeBoolean,
    JsonNodeKind.nullValue => typeNull,
    JsonNodeKind.object => typeObject,
    JsonNodeKind.array => typeArray,
    JsonNodeKind.circularReference => typeObject,
    JsonNodeKind.closingBracket => '',
  };

  /// Localized message for [code].
  String errorMessage(JsonEditErrorCode code) => switch (code) {
    JsonEditErrorCode.nodeNotFound => errorNodeNotFound,
    JsonEditErrorCode.cannotRemoveRoot => errorCannotRemoveRoot,
    JsonEditErrorCode.cannotMoveRoot => errorCannotMoveRoot,
    JsonEditErrorCode.cannotDuplicateRoot => errorCannotDuplicateRoot,
    JsonEditErrorCode.cannotExtractRoot => errorCannotExtractRoot,
    JsonEditErrorCode.cannotMoveIntoSelf => errorCannotMoveIntoSelf,
    JsonEditErrorCode.invalidParent => errorInvalidParent,
    JsonEditErrorCode.invalidTarget => errorInvalidTarget,
    JsonEditErrorCode.missingKey => errorMissingKey,
    JsonEditErrorCode.duplicateKey => errorDuplicateKey,
    JsonEditErrorCode.indexOutOfRange => errorInvalidArrayIndex,
    JsonEditErrorCode.invalidKind => errorInvalidKind,
    JsonEditErrorCode.invalidValue => errorInvalidValue,
    JsonEditErrorCode.maxDepthExceeded => errorMaxDepthExceeded,
    JsonEditErrorCode.maxNodesExceeded => errorMaxNodesExceeded,
    JsonEditErrorCode.rejectedByValidator => errorRejectedByValidator,
  };

  /// Accessible label for editing the value of [key].
  String editValueOf(String key) =>
      editValueOfTemplate.replaceAll('{key}', key);

  /// Accessible label for editing the key named [key].
  String editKeyOf(String key) => editKeyOfTemplate.replaceAll('{key}', key);

  /// How many items a transform keeps, for example `12 of 300 items`.
  String previewCount({required int count, required int total}) =>
      previewCountTemplate
          .replaceAll('{count}', '$count')
          .replaceAll('{total}', '$total');

  /// The note that a preview shows only the first [count] items.
  String previewFirst(int count) =>
      previewFirstTemplate.replaceAll('{count}', '$count');

  /// The choice that finds the separator, naming the one found.
  String csvAutomatic(String delimiter) =>
      csvAutomaticTemplate.replaceAll('{delimiter}', delimiter);

  /// The button that makes [count] replacements.
  String replaceCount(int count) =>
      replaceCountTemplate.replaceAll('{count}', '$count');

  /// Says that a replacement is in [line].
  String replaceLine(int line) =>
      replaceLineTemplate.replaceAll('{line}', '$line');

  /// How many replacements are kept, for example `3 of 5 replacements`.
  String replaceSelection({required int selected, required int count}) =>
      replaceSelectionTemplate
          .replaceAll('{selected}', '$selected')
          .replaceAll('{count}', '$count');

  /// Says how the duration is stored, for example `Stored as: Seconds`.
  String storedAs(String format) =>
      storedAsTemplate.replaceAll('{format}', format);

  /// Tooltip of the button that counts the field [name] up.
  String increase(String name) => increaseTemplate.replaceAll('{name}', name);

  /// Tooltip of the button that counts the field [name] down.
  String decrease(String name) => decreaseTemplate.replaceAll('{name}', name);

  /// Creates a copy with selected fields replaced.
  JsonEditorEditStrings copyWith({
    String? edit,
    String? editKey,
    String? editValue,
    String? changeType,
    String? insert,
    String? insertBefore,
    String? insertAfter,
    String? insertInside,
    String? insertProperty,
    String? insertItem,
    String? duplicate,
    String? remove,
    String? cut,
    String? copy,
    String? paste,
    String? pasteInside,
    String? undo,
    String? redo,
    String? moreActions,
    String? removeMultipleTemplate,
    String? duplicateMultipleTemplate,
    String? cutMultipleTemplate,
    String? typeString,
    String? typeNumber,
    String? typeBoolean,
    String? typeNull,
    String? typeObject,
    String? typeArray,
    String? editNodeTitle,
    String? newNodeTitle,
    String? keyLabel,
    String? typeLabel,
    String? valueLabel,
    String? valuePlaceholderHint,
    String? save,
    String? cancel,
    String? unsavedChanges,
    String? invalidNumber,
    String? updatedAnnouncement,
    String? removedAnnouncement,
    String? pastedAnnouncement,
    String? undoneAnnouncement,
    String? redoneAnnouncement,
    String? editValueOfTemplate,
    String? editKeyOfTemplate,
    String? errorNodeNotFound,
    String? errorCannotRemoveRoot,
    String? errorCannotMoveRoot,
    String? errorCannotDuplicateRoot,
    String? errorCannotMoveIntoSelf,
    String? errorInvalidParent,
    String? errorInvalidTarget,
    String? errorMissingKey,
    String? errorDuplicateKey,
    String? errorInvalidArrayIndex,
    String? errorInvalidKind,
    String? errorInvalidValue,
    String? errorMaxDepthExceeded,
    String? errorMaxNodesExceeded,
    String? errorRejectedByValidator,
    String? permissionRestricted,
    String? replaceHint,
    String? replace,
    String? replaceAll,
    String? toggleReplace,
    String? replaceScopeAll,
    String? replaceScopeKeys,
    String? replaceScopeValues,
    String? replacedAnnouncementTemplate,
    String? replacedWithSkippedAnnouncementTemplate,
    String? pickColor,
    String? pickDateTime,
    String? dateLabel,
    String? timeLabel,
    String? hourLabel,
    String? minuteLabel,
    String? increaseHour,
    String? decreaseHour,
    String? increaseMinute,
    String? decreaseMinute,
    String? invalidTime,
    String? apply,
    String? colorHexLabel,
    String? invalidHexColor,
    String? sort,
    String? sortKeysAscending,
    String? sortKeysDescending,
    String? sortValuesAscending,
    String? sortValuesDescending,
    String? extractSubtree,
    String? extractedAnnouncement,
    String? errorCannotExtractRoot,
    String? allowedValues,
    String? newObject,
    String? newArray,
    String? pasteJson,
    String? errorClipboardNotJson,
    String? findValueHint,
    String? transform,
    String? transformFilter,
    String? addCondition,
    String? removeCondition,
    String? editAsJsonPath,
    String? useConditions,
    String? sortBy,
    String? keepOrder,
    String? ascending,
    String? descending,
    String? fields,
    String? allFields,
    String? valuesOnly,
    String? wholeItem,
    String? operatorContains,
    String? operatorExists,
    String? operatorMissing,
    String? preview,
    String? previewCountTemplate,
    String? previewFirstTemplate,
    String? importCsv,
    String? importAction,
    String? csvHint,
    String? csvAutomaticTemplate,
    String? csvNestedNames,
    String? csvConvertValues,
    String? errorCsvQuote,
    String? moveUp,
    String? moveDown,
    String? dragToMove,
    String? previewReplace,
    String? replaceCountTemplate,
    String? replaceSelectionTemplate,
    String? replaceNothing,
    String? replaceSelectAll,
    String? replacedKey,
    String? replaceInvalidValue,
    String? replaceCollection,
    String? replaceLineTemplate,
    String? pickDuration,
    String? yearsLabel,
    String? monthsLabel,
    String? daysLabel,
    String? hoursLabel,
    String? minutesLabel,
    String? secondsLabel,
    String? millisecondsLabel,
    String? microsecondsLabel,
    String? storedAsTemplate,
    String? durationTooLong,
    String? increaseTemplate,
    String? decreaseTemplate,
    String? pickReference,
    String? pickReferenceHint,
  }) {
    return JsonEditorEditStrings(
      edit: edit ?? this.edit,
      editKey: editKey ?? this.editKey,
      editValue: editValue ?? this.editValue,
      changeType: changeType ?? this.changeType,
      insert: insert ?? this.insert,
      insertBefore: insertBefore ?? this.insertBefore,
      insertAfter: insertAfter ?? this.insertAfter,
      insertInside: insertInside ?? this.insertInside,
      insertProperty: insertProperty ?? this.insertProperty,
      insertItem: insertItem ?? this.insertItem,
      duplicate: duplicate ?? this.duplicate,
      remove: remove ?? this.remove,
      cut: cut ?? this.cut,
      copy: copy ?? this.copy,
      paste: paste ?? this.paste,
      pasteInside: pasteInside ?? this.pasteInside,
      undo: undo ?? this.undo,
      redo: redo ?? this.redo,
      moreActions: moreActions ?? this.moreActions,
      removeMultipleTemplate:
          removeMultipleTemplate ?? this.removeMultipleTemplate,
      duplicateMultipleTemplate:
          duplicateMultipleTemplate ?? this.duplicateMultipleTemplate,
      cutMultipleTemplate: cutMultipleTemplate ?? this.cutMultipleTemplate,
      typeString: typeString ?? this.typeString,
      typeNumber: typeNumber ?? this.typeNumber,
      typeBoolean: typeBoolean ?? this.typeBoolean,
      typeNull: typeNull ?? this.typeNull,
      typeObject: typeObject ?? this.typeObject,
      typeArray: typeArray ?? this.typeArray,
      editNodeTitle: editNodeTitle ?? this.editNodeTitle,
      newNodeTitle: newNodeTitle ?? this.newNodeTitle,
      keyLabel: keyLabel ?? this.keyLabel,
      typeLabel: typeLabel ?? this.typeLabel,
      valueLabel: valueLabel ?? this.valueLabel,
      valuePlaceholderHint: valuePlaceholderHint ?? this.valuePlaceholderHint,
      save: save ?? this.save,
      cancel: cancel ?? this.cancel,
      unsavedChanges: unsavedChanges ?? this.unsavedChanges,
      invalidNumber: invalidNumber ?? this.invalidNumber,
      updatedAnnouncement: updatedAnnouncement ?? this.updatedAnnouncement,
      removedAnnouncement: removedAnnouncement ?? this.removedAnnouncement,
      pastedAnnouncement: pastedAnnouncement ?? this.pastedAnnouncement,
      undoneAnnouncement: undoneAnnouncement ?? this.undoneAnnouncement,
      redoneAnnouncement: redoneAnnouncement ?? this.redoneAnnouncement,
      editValueOfTemplate: editValueOfTemplate ?? this.editValueOfTemplate,
      editKeyOfTemplate: editKeyOfTemplate ?? this.editKeyOfTemplate,
      errorNodeNotFound: errorNodeNotFound ?? this.errorNodeNotFound,
      errorCannotRemoveRoot:
          errorCannotRemoveRoot ?? this.errorCannotRemoveRoot,
      errorCannotMoveRoot: errorCannotMoveRoot ?? this.errorCannotMoveRoot,
      errorCannotDuplicateRoot:
          errorCannotDuplicateRoot ?? this.errorCannotDuplicateRoot,
      errorCannotMoveIntoSelf:
          errorCannotMoveIntoSelf ?? this.errorCannotMoveIntoSelf,
      errorInvalidParent: errorInvalidParent ?? this.errorInvalidParent,
      errorInvalidTarget: errorInvalidTarget ?? this.errorInvalidTarget,
      errorMissingKey: errorMissingKey ?? this.errorMissingKey,
      errorDuplicateKey: errorDuplicateKey ?? this.errorDuplicateKey,
      errorInvalidArrayIndex:
          errorInvalidArrayIndex ?? this.errorInvalidArrayIndex,
      errorInvalidKind: errorInvalidKind ?? this.errorInvalidKind,
      errorInvalidValue: errorInvalidValue ?? this.errorInvalidValue,
      errorMaxDepthExceeded:
          errorMaxDepthExceeded ?? this.errorMaxDepthExceeded,
      errorMaxNodesExceeded:
          errorMaxNodesExceeded ?? this.errorMaxNodesExceeded,
      errorRejectedByValidator:
          errorRejectedByValidator ?? this.errorRejectedByValidator,
      permissionRestricted: permissionRestricted ?? this.permissionRestricted,
      replaceHint: replaceHint ?? this.replaceHint,
      replace: replace ?? this.replace,
      replaceAll: replaceAll ?? this.replaceAll,
      toggleReplace: toggleReplace ?? this.toggleReplace,
      replaceScopeAll: replaceScopeAll ?? this.replaceScopeAll,
      replaceScopeKeys: replaceScopeKeys ?? this.replaceScopeKeys,
      replaceScopeValues: replaceScopeValues ?? this.replaceScopeValues,
      replacedAnnouncementTemplate:
          replacedAnnouncementTemplate ?? this.replacedAnnouncementTemplate,
      replacedWithSkippedAnnouncementTemplate:
          replacedWithSkippedAnnouncementTemplate ??
          this.replacedWithSkippedAnnouncementTemplate,
      pickColor: pickColor ?? this.pickColor,
      pickDateTime: pickDateTime ?? this.pickDateTime,
      dateLabel: dateLabel ?? this.dateLabel,
      timeLabel: timeLabel ?? this.timeLabel,
      hourLabel: hourLabel ?? this.hourLabel,
      minuteLabel: minuteLabel ?? this.minuteLabel,
      increaseHour: increaseHour ?? this.increaseHour,
      decreaseHour: decreaseHour ?? this.decreaseHour,
      increaseMinute: increaseMinute ?? this.increaseMinute,
      decreaseMinute: decreaseMinute ?? this.decreaseMinute,
      invalidTime: invalidTime ?? this.invalidTime,
      apply: apply ?? this.apply,
      colorHexLabel: colorHexLabel ?? this.colorHexLabel,
      invalidHexColor: invalidHexColor ?? this.invalidHexColor,
      sort: sort ?? this.sort,
      sortKeysAscending: sortKeysAscending ?? this.sortKeysAscending,
      sortKeysDescending: sortKeysDescending ?? this.sortKeysDescending,
      sortValuesAscending: sortValuesAscending ?? this.sortValuesAscending,
      sortValuesDescending: sortValuesDescending ?? this.sortValuesDescending,
      extractSubtree: extractSubtree ?? this.extractSubtree,
      extractedAnnouncement:
          extractedAnnouncement ?? this.extractedAnnouncement,
      errorCannotExtractRoot:
          errorCannotExtractRoot ?? this.errorCannotExtractRoot,
      allowedValues: allowedValues ?? this.allowedValues,
      newObject: newObject ?? this.newObject,
      newArray: newArray ?? this.newArray,
      pasteJson: pasteJson ?? this.pasteJson,
      errorClipboardNotJson:
          errorClipboardNotJson ?? this.errorClipboardNotJson,
      findValueHint: findValueHint ?? this.findValueHint,
      transform: transform ?? this.transform,
      transformFilter: transformFilter ?? this.transformFilter,
      addCondition: addCondition ?? this.addCondition,
      removeCondition: removeCondition ?? this.removeCondition,
      editAsJsonPath: editAsJsonPath ?? this.editAsJsonPath,
      useConditions: useConditions ?? this.useConditions,
      sortBy: sortBy ?? this.sortBy,
      keepOrder: keepOrder ?? this.keepOrder,
      ascending: ascending ?? this.ascending,
      descending: descending ?? this.descending,
      fields: fields ?? this.fields,
      allFields: allFields ?? this.allFields,
      valuesOnly: valuesOnly ?? this.valuesOnly,
      wholeItem: wholeItem ?? this.wholeItem,
      operatorContains: operatorContains ?? this.operatorContains,
      operatorExists: operatorExists ?? this.operatorExists,
      operatorMissing: operatorMissing ?? this.operatorMissing,
      preview: preview ?? this.preview,
      previewCountTemplate: previewCountTemplate ?? this.previewCountTemplate,
      previewFirstTemplate: previewFirstTemplate ?? this.previewFirstTemplate,
      importCsv: importCsv ?? this.importCsv,
      importAction: importAction ?? this.importAction,
      csvHint: csvHint ?? this.csvHint,
      csvAutomaticTemplate: csvAutomaticTemplate ?? this.csvAutomaticTemplate,
      csvNestedNames: csvNestedNames ?? this.csvNestedNames,
      csvConvertValues: csvConvertValues ?? this.csvConvertValues,
      errorCsvQuote: errorCsvQuote ?? this.errorCsvQuote,
      moveUp: moveUp ?? this.moveUp,
      moveDown: moveDown ?? this.moveDown,
      dragToMove: dragToMove ?? this.dragToMove,
      previewReplace: previewReplace ?? this.previewReplace,
      replaceCountTemplate: replaceCountTemplate ?? this.replaceCountTemplate,
      replaceSelectionTemplate:
          replaceSelectionTemplate ?? this.replaceSelectionTemplate,
      replaceNothing: replaceNothing ?? this.replaceNothing,
      replaceSelectAll: replaceSelectAll ?? this.replaceSelectAll,
      replacedKey: replacedKey ?? this.replacedKey,
      replaceInvalidValue: replaceInvalidValue ?? this.replaceInvalidValue,
      replaceCollection: replaceCollection ?? this.replaceCollection,
      replaceLineTemplate: replaceLineTemplate ?? this.replaceLineTemplate,
      pickDuration: pickDuration ?? this.pickDuration,
      yearsLabel: yearsLabel ?? this.yearsLabel,
      monthsLabel: monthsLabel ?? this.monthsLabel,
      daysLabel: daysLabel ?? this.daysLabel,
      hoursLabel: hoursLabel ?? this.hoursLabel,
      minutesLabel: minutesLabel ?? this.minutesLabel,
      secondsLabel: secondsLabel ?? this.secondsLabel,
      millisecondsLabel: millisecondsLabel ?? this.millisecondsLabel,
      microsecondsLabel: microsecondsLabel ?? this.microsecondsLabel,
      storedAsTemplate: storedAsTemplate ?? this.storedAsTemplate,
      durationTooLong: durationTooLong ?? this.durationTooLong,
      increaseTemplate: increaseTemplate ?? this.increaseTemplate,
      decreaseTemplate: decreaseTemplate ?? this.decreaseTemplate,
      pickReference: pickReference ?? this.pickReference,
      pickReferenceHint: pickReferenceHint ?? this.pickReferenceHint,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorEditStrings &&
          edit == other.edit &&
          editKey == other.editKey &&
          editValue == other.editValue &&
          changeType == other.changeType &&
          insert == other.insert &&
          insertBefore == other.insertBefore &&
          insertAfter == other.insertAfter &&
          insertInside == other.insertInside &&
          insertProperty == other.insertProperty &&
          insertItem == other.insertItem &&
          duplicate == other.duplicate &&
          remove == other.remove &&
          cut == other.cut &&
          copy == other.copy &&
          paste == other.paste &&
          pasteInside == other.pasteInside &&
          undo == other.undo &&
          redo == other.redo &&
          moreActions == other.moreActions &&
          removeMultipleTemplate == other.removeMultipleTemplate &&
          duplicateMultipleTemplate == other.duplicateMultipleTemplate &&
          cutMultipleTemplate == other.cutMultipleTemplate &&
          typeString == other.typeString &&
          typeNumber == other.typeNumber &&
          typeBoolean == other.typeBoolean &&
          typeNull == other.typeNull &&
          typeObject == other.typeObject &&
          typeArray == other.typeArray &&
          editNodeTitle == other.editNodeTitle &&
          newNodeTitle == other.newNodeTitle &&
          keyLabel == other.keyLabel &&
          typeLabel == other.typeLabel &&
          valueLabel == other.valueLabel &&
          valuePlaceholderHint == other.valuePlaceholderHint &&
          save == other.save &&
          cancel == other.cancel &&
          unsavedChanges == other.unsavedChanges &&
          invalidNumber == other.invalidNumber &&
          updatedAnnouncement == other.updatedAnnouncement &&
          removedAnnouncement == other.removedAnnouncement &&
          pastedAnnouncement == other.pastedAnnouncement &&
          undoneAnnouncement == other.undoneAnnouncement &&
          redoneAnnouncement == other.redoneAnnouncement &&
          editValueOfTemplate == other.editValueOfTemplate &&
          editKeyOfTemplate == other.editKeyOfTemplate &&
          errorNodeNotFound == other.errorNodeNotFound &&
          errorCannotRemoveRoot == other.errorCannotRemoveRoot &&
          errorCannotMoveRoot == other.errorCannotMoveRoot &&
          errorCannotDuplicateRoot == other.errorCannotDuplicateRoot &&
          errorCannotMoveIntoSelf == other.errorCannotMoveIntoSelf &&
          errorInvalidParent == other.errorInvalidParent &&
          errorInvalidTarget == other.errorInvalidTarget &&
          errorMissingKey == other.errorMissingKey &&
          errorDuplicateKey == other.errorDuplicateKey &&
          errorInvalidArrayIndex == other.errorInvalidArrayIndex &&
          errorInvalidKind == other.errorInvalidKind &&
          errorInvalidValue == other.errorInvalidValue &&
          errorMaxDepthExceeded == other.errorMaxDepthExceeded &&
          errorMaxNodesExceeded == other.errorMaxNodesExceeded &&
          errorRejectedByValidator == other.errorRejectedByValidator &&
          permissionRestricted == other.permissionRestricted &&
          replaceHint == other.replaceHint &&
          replace == other.replace &&
          replaceAll == other.replaceAll &&
          toggleReplace == other.toggleReplace &&
          replaceScopeAll == other.replaceScopeAll &&
          replaceScopeKeys == other.replaceScopeKeys &&
          replaceScopeValues == other.replaceScopeValues &&
          replacedAnnouncementTemplate == other.replacedAnnouncementTemplate &&
          replacedWithSkippedAnnouncementTemplate ==
              other.replacedWithSkippedAnnouncementTemplate &&
          pickColor == other.pickColor &&
          pickDateTime == other.pickDateTime &&
          dateLabel == other.dateLabel &&
          timeLabel == other.timeLabel &&
          hourLabel == other.hourLabel &&
          minuteLabel == other.minuteLabel &&
          increaseHour == other.increaseHour &&
          decreaseHour == other.decreaseHour &&
          increaseMinute == other.increaseMinute &&
          decreaseMinute == other.decreaseMinute &&
          invalidTime == other.invalidTime &&
          apply == other.apply &&
          colorHexLabel == other.colorHexLabel &&
          invalidHexColor == other.invalidHexColor &&
          sort == other.sort &&
          sortKeysAscending == other.sortKeysAscending &&
          sortKeysDescending == other.sortKeysDescending &&
          sortValuesAscending == other.sortValuesAscending &&
          sortValuesDescending == other.sortValuesDescending &&
          extractSubtree == other.extractSubtree &&
          extractedAnnouncement == other.extractedAnnouncement &&
          errorCannotExtractRoot == other.errorCannotExtractRoot &&
          newObject == other.newObject &&
          newArray == other.newArray &&
          pasteJson == other.pasteJson &&
          errorClipboardNotJson == other.errorClipboardNotJson &&
          findValueHint == other.findValueHint &&
          transform == other.transform &&
          transformFilter == other.transformFilter &&
          addCondition == other.addCondition &&
          removeCondition == other.removeCondition &&
          editAsJsonPath == other.editAsJsonPath &&
          useConditions == other.useConditions &&
          sortBy == other.sortBy &&
          keepOrder == other.keepOrder &&
          ascending == other.ascending &&
          descending == other.descending &&
          fields == other.fields &&
          allFields == other.allFields &&
          valuesOnly == other.valuesOnly &&
          wholeItem == other.wholeItem &&
          operatorContains == other.operatorContains &&
          operatorExists == other.operatorExists &&
          operatorMissing == other.operatorMissing &&
          preview == other.preview &&
          previewCountTemplate == other.previewCountTemplate &&
          previewFirstTemplate == other.previewFirstTemplate &&
          importCsv == other.importCsv &&
          importAction == other.importAction &&
          csvHint == other.csvHint &&
          csvAutomaticTemplate == other.csvAutomaticTemplate &&
          csvNestedNames == other.csvNestedNames &&
          csvConvertValues == other.csvConvertValues &&
          errorCsvQuote == other.errorCsvQuote &&
          moveUp == other.moveUp &&
          moveDown == other.moveDown &&
          dragToMove == other.dragToMove &&
          previewReplace == other.previewReplace &&
          replaceCountTemplate == other.replaceCountTemplate &&
          replaceSelectionTemplate == other.replaceSelectionTemplate &&
          replaceNothing == other.replaceNothing &&
          replaceSelectAll == other.replaceSelectAll &&
          replacedKey == other.replacedKey &&
          replaceInvalidValue == other.replaceInvalidValue &&
          replaceCollection == other.replaceCollection &&
          replaceLineTemplate == other.replaceLineTemplate &&
          pickDuration == other.pickDuration &&
          yearsLabel == other.yearsLabel &&
          monthsLabel == other.monthsLabel &&
          daysLabel == other.daysLabel &&
          hoursLabel == other.hoursLabel &&
          minutesLabel == other.minutesLabel &&
          secondsLabel == other.secondsLabel &&
          millisecondsLabel == other.millisecondsLabel &&
          microsecondsLabel == other.microsecondsLabel &&
          storedAsTemplate == other.storedAsTemplate &&
          durationTooLong == other.durationTooLong &&
          increaseTemplate == other.increaseTemplate &&
          decreaseTemplate == other.decreaseTemplate &&
          pickReference == other.pickReference &&
          pickReferenceHint == other.pickReferenceHint &&
          allowedValues == other.allowedValues;

  @override
  int get hashCode => Object.hashAll([
    edit,
    editKey,
    editValue,
    changeType,
    insert,
    insertBefore,
    insertAfter,
    insertInside,
    insertProperty,
    insertItem,
    duplicate,
    remove,
    cut,
    copy,
    paste,
    pasteInside,
    undo,
    redo,
    moreActions,
    removeMultipleTemplate,
    duplicateMultipleTemplate,
    cutMultipleTemplate,
    typeString,
    typeNumber,
    typeBoolean,
    typeNull,
    typeObject,
    typeArray,
    editNodeTitle,
    newNodeTitle,
    keyLabel,
    typeLabel,
    valueLabel,
    valuePlaceholderHint,
    save,
    cancel,
    unsavedChanges,
    invalidNumber,
    updatedAnnouncement,
    removedAnnouncement,
    pastedAnnouncement,
    undoneAnnouncement,
    redoneAnnouncement,
    editValueOfTemplate,
    editKeyOfTemplate,
    errorNodeNotFound,
    errorCannotRemoveRoot,
    errorCannotMoveRoot,
    errorCannotDuplicateRoot,
    errorCannotMoveIntoSelf,
    errorInvalidParent,
    errorInvalidTarget,
    errorMissingKey,
    errorDuplicateKey,
    errorInvalidArrayIndex,
    errorInvalidKind,
    errorInvalidValue,
    errorMaxDepthExceeded,
    errorMaxNodesExceeded,
    errorRejectedByValidator,
    permissionRestricted,
    replaceHint,
    replace,
    replaceAll,
    toggleReplace,
    replaceScopeAll,
    replaceScopeKeys,
    replaceScopeValues,
    replacedAnnouncementTemplate,
    replacedWithSkippedAnnouncementTemplate,
    pickColor,
    pickDateTime,
    dateLabel,
    timeLabel,
    hourLabel,
    minuteLabel,
    increaseHour,
    decreaseHour,
    increaseMinute,
    decreaseMinute,
    invalidTime,
    apply,
    colorHexLabel,
    invalidHexColor,
    sort,
    sortKeysAscending,
    sortKeysDescending,
    sortValuesAscending,
    sortValuesDescending,
    extractSubtree,
    extractedAnnouncement,
    errorCannotExtractRoot,
    allowedValues,
    newObject,
    newArray,
    pasteJson,
    errorClipboardNotJson,
    findValueHint,
    transform,
    transformFilter,
    addCondition,
    removeCondition,
    editAsJsonPath,
    useConditions,
    sortBy,
    keepOrder,
    ascending,
    descending,
    fields,
    allFields,
    valuesOnly,
    wholeItem,
    operatorContains,
    operatorExists,
    operatorMissing,
    preview,
    previewCountTemplate,
    previewFirstTemplate,
    importCsv,
    importAction,
    csvHint,
    csvAutomaticTemplate,
    csvNestedNames,
    csvConvertValues,
    errorCsvQuote,
    moveUp,
    moveDown,
    dragToMove,
    previewReplace,
    replaceCountTemplate,
    replaceSelectionTemplate,
    replaceNothing,
    replaceSelectAll,
    replacedKey,
    replaceInvalidValue,
    replaceCollection,
    replaceLineTemplate,
    pickDuration,
    yearsLabel,
    monthsLabel,
    daysLabel,
    hoursLabel,
    minutesLabel,
    secondsLabel,
    millisecondsLabel,
    microsecondsLabel,
    storedAsTemplate,
    durationTooLong,
    increaseTemplate,
    decreaseTemplate,
    pickReference,
    pickReferenceHint,
  ]);
}
