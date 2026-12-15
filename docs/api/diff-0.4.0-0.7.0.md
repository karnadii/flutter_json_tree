## Removed symbols

- JsonTreeEditStrings
- JsonTreeSearchOptions
- JsonTreeStrings
- JsonTreePathFormat
- JsonTreeController
- JsonTreeEditBar
- JsonTreeEditBarDetails
- JsonTreeFooter
- JsonTreeFooterDetails
- JsonTreeGuideStyle
- JsonTreeIcons
- JsonTreeMetrics
- JsonTreePalette
- JsonTreeStringsDelegate
- JsonTreeStyle
- JsonTreeTheme
- JsonTreeTokenStyles
- JsonTreeValueDetails
- JsonTreeValueDisplay
- JsonTreeEditAction
- JsonTreeGuideLayout
- JsonTreeGuidePattern
- JsonTreeRowActionsVisibility
- JsonTreeSelectionBarPlacement
- JsonTreeSelectionIndicator
- JsonTreeSize
- JsonTreeValueTyping
- JsonTreeCanEdit
- JsonTreeEditBarBuilder
- JsonTreeErrorBuilder
- JsonTreeFooterBuilder
- JsonTreeStringsBuilder
- JsonTreeValueBuilder

## Added symbols

- JsonEditorEditStrings
- JsonEditorStrings
- JsonExtractSubtreeEdit
- JsonSchemaDiagnostic
- JsonSearchOptions
- JsonSortEdit
- JsonTextMatch
- JsonPathFormat
- JsonSchemaDiagnosticSeverity
- JsonSortMode
- validateJsonSchema
- kDefaultNestedJsonStringMaxLength
- JsonCode
- JsonCodeDraftResult
- JsonCodeOptions
- JsonCodeSearchBarDetails
- JsonCodeSession
- JsonCodeStatusBarDetails
- JsonDocumentController
- JsonEditor
- JsonEditorCommand
- JsonEditorController
- JsonEditorGuideStyle
- JsonEditorIcons
- JsonEditorMetrics
- JsonEditorPalette
- JsonEditorStringsDelegate
- JsonEditorStyle
- JsonEditorTheme
- JsonEditorTokenStyles
- JsonEditorToolbar
- JsonEditorToolbarDetails
- JsonEditorValueDetails
- JsonEditorValueDisplay
- JsonFindBar
- JsonModeToggle
- JsonTable
- JsonTableColumn
- JsonTableColumnId
- JsonTableColumnResult
- JsonTableEditResult
- JsonTableOptions
- JsonTableSearchBarDetails
- JsonTableSearchMatch
- JsonTableSelectionBarDetails
- JsonTableSession
- JsonTableStatusBarDetails
- JsonTableTargetResult
- JsonTreeEditResult
- JsonTreeOptions
- JsonTreeSession
- JsonTreeStatusBar
- JsonTreeStatusBarDetails
- JsonCodeDraftFailure
- JsonEditAction
- JsonEditorGuideLayout
- JsonEditorGuidePattern
- JsonEditorMode
- JsonEditorRowActionsVisibility
- JsonEditorSelectionBarPlacement
- JsonEditorSelectionIndicator
- JsonEditorSize
- JsonTableColumnFailure
- JsonTableEditFailure
- JsonTableTargetFailure
- JsonTreeEditFailure
- JsonValueTyping
- JsonCodeSearchBarBuilder
- JsonCodeStatusBarBuilder
- JsonEditorCanEdit
- JsonEditorErrorBuilder
- JsonEditorStringsBuilder
- JsonEditorToolbarBuilder
- JsonEditorValueBuilder
- JsonFindReplaceAction
- JsonTableSearchBarBuilder
- JsonTableSelectionBarBuilder
- JsonTableStatusBarBuilder
- JsonTreeStatusBarBuilder

## Changed symbols (member-level)

### JsonBatchEdit
- [flutter]   new JsonBatchEdit(List<JsonEdit> edits)
+ [flutter]   new JsonBatchEdit(Iterable<JsonEdit> edits)
+ [flutter]   new JsonBatchEdit.empty()
### JsonDocument
- [flutter] class JsonDocument {} extends Object
- [flutter]   new JsonDocument(Iterable<JsonNode> nodes)
- [flutter]   new JsonDocument.parse(Object? input, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes)
- [flutter]   @internal new JsonDocument.edited(List<JsonNode> nodes, {required Map<JsonNodeId, int>? idToIndex, {required int nextId, {int? depth, {bool copyList = true)
- [flutter]   method formatPath(JsonNode node, {JsonTreePathFormat format = JsonTreePathFormat.jsonPath, {String javaScriptRoot = 'data') -> String
+ [flutter] class JsonDocument {final} extends Object
+ [flutter]   @internal new JsonDocument.fromNodes(Iterable<JsonNode> nodes, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength)
+ [flutter]   new JsonDocument.empty()
+ [flutter]   new JsonDocument.parse(String source, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength)
+ [flutter]   new JsonDocument.fromValue(Object? value, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength)
+ [flutter]   @internal new JsonDocument.edited(List<JsonNode> nodes, {required Map<JsonNodeId, int>? idToIndex, {required int nextId, {int? depth, {bool copyList = true, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength)
+ [flutter]   field parseNestedJsonStrings: bool
+ [flutter]   field nestedJsonStringMaxLength: int
+ [flutter]   method nodeAtPath(Iterable<Object> path) -> JsonNode?
+ [flutter]   @internal method subtreeJsonValue(JsonNode node) -> Object?
+ [flutter]   method sortChildren(JsonNodeId id, {JsonSortMode mode = JsonSortMode.byKeys, {bool descending = false, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator) -> JsonEditResult
+ [flutter]   method extractSubtree(JsonNodeId id, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes) -> JsonEditResult
+ [flutter]   @internal method canonicalJsonPathMatches(String expression) -> List<JsonNode>
+ [flutter]   @internal method filterRootsForMatches(List<JsonNode> canonicalMatches) -> List<JsonNode>
+ [flutter]   method transformJsonPath(String expression, Object? Function(Object?) transform, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes) -> JsonEditResult
+ [flutter]   method filterJsonPath(String expression, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {int maxDepth = kMaxJsonDepth, {int maxNodes = kMaxJsonNodes) -> JsonEditResult
+ [flutter]   method formatPath(JsonNode node, {JsonPathFormat format = JsonPathFormat.jsonPath, {String javaScriptRoot = 'data') -> String
### JsonDocumentChange
- [flutter] class JsonDocumentChange {} extends Object
+ [flutter] class JsonDocumentChange {final} extends Object
+ [flutter]   field hashCode: int
+ [flutter]   method ==(Object other) -> bool
### JsonEditHistory
- [flutter] class JsonEditHistory {} extends Object
+ [flutter] class JsonEditHistory {final} extends Object
+ [flutter]   field peekUndo: JsonEditHistoryEntry?
+ [flutter]   field peekRedo: JsonEditHistoryEntry?
+ [flutter]   method toString() -> String
### JsonEditHistoryEntry
- [flutter] class JsonEditHistoryEntry {} extends Object
+ [flutter] class JsonEditHistoryEntry {final} extends Object
### JsonEditResult
- [flutter] class JsonEditResult {} extends Object
+ [flutter] class JsonEditResult {final} extends Object
+ [flutter]   field hashCode: int
+ [flutter]   method ==(Object other) -> bool
### JsonEditValidationResult
- [flutter] class JsonEditValidationResult {} extends Object
- [flutter]   new JsonEditValidationResult.invalid(String message, {JsonEditErrorCode? code = JsonEditErrorCode.rejectedByValidator, {JsonEditValidationSource? source = JsonEditValidationSource.validator)
+ [flutter] class JsonEditValidationResult {final} extends Object
+ [flutter]   new JsonEditValidationResult.invalid(String message, {JsonEditErrorCode code = JsonEditErrorCode.rejectedByValidator, {JsonEditValidationSource source = JsonEditValidationSource.validator)
### JsonNode
- [flutter] class JsonNode {} extends Object
- [flutter]   @internal new JsonNode({required JsonNodeId id, {int? flatIndex, {String? key, {int? arrayIndex, {required JsonNodeKind kind, {Object? value, {required int depth, {required String path, {JsonNodeId? parentId, {int childCount = 0, {int subtreeEndIndex = -1, {bool hasNextSibling = false, {int ancestorGuideMask = 0, {bool closesObject = false)
- [flutter]   @internal field hasNextSibling: bool
- [flutter]   @internal field closesObject: bool
- [flutter]   @internal method copyWith({JsonNodeId? id, {int? flatIndex, {Object? key = _unset, {Object? arrayIndex = _unset, {JsonNodeKind? kind, {Object? value = _unset, {int? depth, {String? path, {Object? parentId = _unset, {int? childCount, {int? subtreeEndIndex, {bool? hasNextSibling, {int? ancestorGuideMask, {bool? closesObject) -> JsonNode
+ [flutter] class JsonNode {final} extends Object
+ [flutter]   @internal new JsonNode({required JsonNodeId id, {int? flatIndex, {String? key, {int? arrayIndex, {required JsonNodeKind kind, {Object? value, {required int depth, {required String path, {JsonNodeId? parentId, {bool hasNestedJson = false, {int childCount = 0, {int subtreeEndIndex = -1, {bool hasNextSibling = false, {int ancestorGuideMask = 0, {bool closesObject = false)
+ [flutter]   @internal new JsonNode.rangeChunk({required JsonNodeId id, {int? flatIndex, {String? key, {int? arrayIndex, {required JsonNodeKind kind, {Object? value, {required int depth, {required String path, {JsonNodeId? parentId, {bool hasNestedJson, {required int rangeStart, {required int rangeEnd, {required String rangeLabel, {int childCount, {int subtreeEndIndex, {bool hasNextSibling, {int ancestorGuideMask, {bool closesObject)
+ [flutter]   field hasNestedJson: bool
+ [flutter]   field rangeStart: int?
+ [flutter]   field rangeEnd: int?
+ [flutter]   field rangeLabel: String?
+ [flutter]   field isRangeChunk: bool
+ [flutter]   field hasNextSibling: bool
+ [flutter]   field closesObject: bool
+ [flutter]   @internal method copyWith({JsonNodeId? id, {int? flatIndex, {Object? key = _unset, {Object? arrayIndex = _unset, {JsonNodeKind? kind, {Object? value = _unset, {int? depth, {String? path, {Object? parentId = _unset, {bool? hasNestedJson, {int? rangeStart, {int? rangeEnd, {String? rangeLabel, {int? childCount, {int? subtreeEndIndex, {bool? hasNextSibling, {int? ancestorGuideMask, {bool? closesObject) -> JsonNode
+ [flutter]   method toString() -> String
### JsonTreeEditingTarget
- [flutter] class JsonTreeEditingTarget {} extends Object
+ [flutter] class JsonTreeEditingTarget {final} extends Object
### JsonTreeFormat
- [flutter] class JsonTreeFormat {} extends Object
- [flutter]   method copyWith({bool? showBrackets, {bool? showArrayIndices, {bool? quoteKeys, {String? keyValueSeparator, {String? rootLabel, {bool clearRootLabel = false) -> JsonTreeFormat
- [flutter]   static method lerp(JsonTreeFormat? a, JsonTreeFormat? b, double t) -> JsonTreeFormat?
+ [flutter] class JsonTreeFormat {final} extends Object
+ [flutter]   method copyWith({bool? showBrackets, {bool? showArrayIndices, {bool? quoteKeys, {String? keyValueSeparator, {String? Function()? rootLabel) -> JsonTreeFormat
+ [flutter]   method toString() -> String
### JsonTreeReplaceResult
- [flutter] class JsonTreeReplaceResult {} extends Object
- [flutter]   new JsonTreeReplaceResult({int replacedCount = 0, {int affectedNodeCount = 0, {int skippedCount = 0, {JsonEditResult? editResult)
+ [flutter] class JsonTreeReplaceResult {final} extends Object
+ [flutter]   new JsonTreeReplaceResult({int replacedCount = 0, {int affectedNodeCount = 0, {int skippedCount = 0, {int deniedCount = 0, {JsonEditResult? editResult)
+ [flutter]   field deniedCount: int
### JsonEditErrorCode
- [flutter] enum JsonEditErrorCode {nodeNotFound, cannotRemoveRoot, cannotMoveRoot, cannotDuplicateRoot, cannotMoveIntoSelf, invalidParent, invalidTarget, missingKey, duplicateKey, invalidArrayIndex, invalidKind, invalidValue, maxDepthExceeded, maxNodesExceeded, rejectedByValidator}
+ [flutter] enum JsonEditErrorCode {nodeNotFound, cannotRemoveRoot, cannotMoveRoot, cannotDuplicateRoot, cannotExtractRoot, cannotMoveIntoSelf, invalidParent, invalidTarget, missingKey, duplicateKey, indexOutOfRange, invalidKind, invalidValue, maxDepthExceeded, maxNodesExceeded, rejectedByValidator}
### JsonTree
- [flutter]   new JsonTree({Key? key, {Object? data, {int? initialExpandDepth, {JsonTreeStyle? style, {void Function(String)? onJsonCopied, {void Function(String)? onPathCopied, {void Function(String)? onLinkTap, {void Function(JsonNode)? onNodeTap, {bool showDefaultRowActions = true, {List<Widget> Function(BuildContext, JsonNode, Color)? rowActionsBuilder, {Widget? Function(BuildContext, JsonNode, JsonTreeRowData)? rowBuilder, {JsonTreeValueDisplay? Function(BuildContext, JsonTreeValueDetails)? valueBuilder, {bool enableContextMenu = true, {List<JsonTreeContextMenuItem>? Function(BuildContext, JsonNode, JsonTreeRowData)? contextMenuBuilder, {bool enableSelection = false, {bool showSelectionBar = true, {JsonTreeSelectionBarPlacement selectionBarPlacement = JsonTreeSelectionBarPlacement.docked, {Widget Function(BuildContext, JsonTreeSelectionBarDetails, Widget)? selectionBarBuilder, {bool showFooter = false, {bool showSearchMarkers = true, {bool showScrollbar = true, {bool? scrollbarThumbVisibility, {bool expandOnRowTap = true, {JsonTreeRowActionsVisibility rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus, {bool selectOnRowTap = false, {JsonTreeStrings? strings, {int maxParseDepth = kMaxJsonDepth, {int maxParseNodes = kMaxJsonNodes, {bool parseInIsolate = false, {bool showSearchBar = false, {Widget Function(BuildContext, JsonTreeSearchBarDetails, Widget)? searchBarBuilder, {Widget Function(BuildContext, String)? noMatchesBuilder, {bool enableSearchShortcut = true, {void Function(bool)? onSearchVisibilityChanged, {Widget Function(BuildContext, JsonTreeFooterDetails, Widget)? footerBuilder, {Widget Function(BuildContext)? loadingBuilder, {Widget Function(BuildContext, Object, StackTrace?)? errorBuilder, {Widget Function(BuildContext)? emptyBuilder, {bool enableTextSelection = false, {ScrollController? scrollController, {ScrollController? horizontalScrollController, {JsonTreeValueOverflow valueOverflow = JsonTreeValueOverflow.ellipsis, {double maxRowWidth = 20000, {ScrollPhysics? scrollPhysics, {EdgeInsetsGeometry? padding, {String? copyIndent, {List<JsonTreePathFormat> copyPathFormats = const [JsonTreePathFormat.jsonPath], {Widget Function(BuildContext, JsonTreeFullValueDetails)? fullValueBuilder, {bool showStickyParents = false, {int maxStickyParents = 5, {bool readOnly = true, {double narrowLayoutBreakpoint = 520, {bool showEditBar = true, {Widget Function(BuildContext, JsonTreeEditBarDetails, Widget)? editBarBuilder, {bool Function(JsonNode, JsonTreeEditAction)? canEdit, {bool enableEditShortcuts = true, {void Function(JsonEditResult)? onEditRejected, {void Function(JsonDocumentChange)? onChanged, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {JsonTreeValueTyping valueTyping = JsonTreeValueTyping.preserve, {JsonTreeEditorPresentation editorPresentation = JsonTreeEditorPresentation.auto, {Widget Function(BuildContext, JsonTreeValueEditorDetails, Widget)? valueEditorBuilder)
- [flutter]   new JsonTree.controlled({Key? key, {required JsonTreeController? controller, {JsonTreeStyle? style, {void Function(String)? onJsonCopied, {void Function(String)? onPathCopied, {void Function(String)? onLinkTap, {void Function(JsonNode)? onNodeTap, {bool showDefaultRowActions = true, {List<Widget> Function(BuildContext, JsonNode, Color)? rowActionsBuilder, {Widget? Function(BuildContext, JsonNode, JsonTreeRowData)? rowBuilder, {JsonTreeValueDisplay? Function(BuildContext, JsonTreeValueDetails)? valueBuilder, {bool enableContextMenu = true, {List<JsonTreeContextMenuItem>? Function(BuildContext, JsonNode, JsonTreeRowData)? contextMenuBuilder, {bool enableSelection = false, {bool showSelectionBar = true, {JsonTreeSelectionBarPlacement selectionBarPlacement = JsonTreeSelectionBarPlacement.docked, {Widget Function(BuildContext, JsonTreeSelectionBarDetails, Widget)? selectionBarBuilder, {bool showFooter = false, {bool showSearchMarkers = true, {bool showScrollbar = true, {bool? scrollbarThumbVisibility, {bool expandOnRowTap = true, {JsonTreeRowActionsVisibility rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus, {bool selectOnRowTap = false, {JsonTreeStrings? strings, {bool showSearchBar = false, {Widget Function(BuildContext, JsonTreeSearchBarDetails, Widget)? searchBarBuilder, {Widget Function(BuildContext, String)? noMatchesBuilder, {bool enableSearchShortcut = true, {void Function(bool)? onSearchVisibilityChanged, {Widget Function(BuildContext, JsonTreeFooterDetails, Widget)? footerBuilder, {Widget Function(BuildContext)? loadingBuilder, {Widget Function(BuildContext, Object, StackTrace?)? errorBuilder, {Widget Function(BuildContext)? emptyBuilder, {bool enableTextSelection = false, {ScrollController? scrollController, {ScrollController? horizontalScrollController, {JsonTreeValueOverflow valueOverflow = JsonTreeValueOverflow.ellipsis, {double maxRowWidth = 20000, {ScrollPhysics? scrollPhysics, {EdgeInsetsGeometry? padding, {String? copyIndent, {List<JsonTreePathFormat> copyPathFormats = const [JsonTreePathFormat.jsonPath], {Widget Function(BuildContext, JsonTreeFullValueDetails)? fullValueBuilder, {bool showStickyParents = false, {int maxStickyParents = 5, {bool readOnly = true, {double narrowLayoutBreakpoint = 520, {bool showEditBar = true, {Widget Function(BuildContext, JsonTreeEditBarDetails, Widget)? editBarBuilder, {bool Function(JsonNode, JsonTreeEditAction)? canEdit, {bool enableEditShortcuts = true, {void Function(JsonEditResult)? onEditRejected, {JsonTreeValueTyping valueTyping = JsonTreeValueTyping.preserve, {JsonTreeEditorPresentation editorPresentation = JsonTreeEditorPresentation.auto, {Widget Function(BuildContext, JsonTreeValueEditorDetails, Widget)? valueEditorBuilder)
- [flutter]   field controller: JsonTreeController?
- [flutter]   field initialExpandDepth: int?
- [flutter]   field style: JsonTreeStyle?
- [flutter]   field onLinkTap: void Function(String)?
- [flutter]   field onNodeTap: void Function(JsonNode)?
- [flutter]   field showDefaultRowActions: bool
- [flutter]   field rowActionsBuilder: List<Widget> Function(BuildContext, JsonNode, Color)?
- [flutter]   field rowBuilder: Widget? Function(BuildContext, JsonNode, JsonTreeRowData)?
- [flutter]   field valueBuilder: JsonTreeValueDisplay? Function(BuildContext, JsonTreeValueDetails)?
- [flutter]   field enableContextMenu: bool
- [flutter]   field contextMenuBuilder: List<JsonTreeContextMenuItem>? Function(BuildContext, JsonNode, JsonTreeRowData)?
- [flutter]   field enableSelection: bool
- [flutter]   field selectionBarPlacement: JsonTreeSelectionBarPlacement
- [flutter]   field showFooter: bool
- [flutter]   field showSearchMarkers: bool
- [flutter]   field expandOnRowTap: bool
- [flutter]   field rowActionsVisibility: JsonTreeRowActionsVisibility
- [flutter]   field selectOnRowTap: bool
- [flutter]   field strings: JsonTreeStrings?
- [flutter]   field noMatchesBuilder: Widget Function(BuildContext, String)?
- [flutter]   field footerBuilder: Widget Function(BuildContext, JsonTreeFooterDetails, Widget)?
- [flutter]   field enableTextSelection: bool
- [flutter]   field scrollController: ScrollController?
- [flutter]   field horizontalScrollController: ScrollController?
- [flutter]   field valueOverflow: JsonTreeValueOverflow
- [flutter]   field maxRowWidth: double
- [flutter]   field scrollPhysics: ScrollPhysics?
- [flutter]   field padding: EdgeInsetsGeometry?
- [flutter]   field copyIndent: String?
- [flutter]   field copyPathFormats: List<JsonTreePathFormat>
- [flutter]   field fullValueBuilder: Widget Function(BuildContext, JsonTreeFullValueDetails)?
- [flutter]   field showStickyParents: bool
- [flutter]   field maxStickyParents: int
- [flutter]   field showEditBar: bool
- [flutter]   field editBarBuilder: Widget Function(BuildContext, JsonTreeEditBarDetails, Widget)?
- [flutter]   field canEdit: bool Function(JsonNode, JsonTreeEditAction)?
- [flutter]   field enableEditShortcuts: bool
- [flutter]   field valueTyping: JsonTreeValueTyping
- [flutter]   field editorPresentation: JsonTreeEditorPresentation
- [flutter]   field valueEditorBuilder: Widget Function(BuildContext, JsonTreeValueEditorDetails, Widget)?
+ [flutter]   new JsonTree({Key? key, {Object? data, {bool readOnly = true, {bool Function(JsonNode, JsonEditAction)? canEdit, {JsonEditorStyle? style, {JsonEditorStrings? strings, {JsonTreeOptions options = const JsonTreeOptions(), {void Function(String)? onJsonCopied, {void Function(String)? onPathCopied, {bool showScrollbar = true, {bool? scrollbarThumbVisibility, {bool showSearchBar = true, {bool initiallySearchVisible = false, {bool enableSearchShortcut = true, {void Function(bool)? onSearchVisibilityChanged, {Widget Function(BuildContext)? loadingBuilder, {Widget Function(BuildContext, Object, StackTrace?)? errorBuilder, {Widget Function(BuildContext)? emptyBuilder, {double narrowLayoutBreakpoint = 520, {bool showToolbar = true, {Widget Function(BuildContext, JsonEditorToolbarDetails, Widget)? toolbarBuilder, {bool showSelectionBar = true, {Widget Function(BuildContext, JsonTreeSelectionBarDetails, Widget)? selectionBarBuilder, {bool showStatusBar = true, {Widget Function(BuildContext, JsonTreeStatusBarDetails, Widget)? statusBarBuilder, {Widget Function(BuildContext, JsonTreeSearchBarDetails, Widget)? searchBarBuilder, {void Function(JsonEditResult)? onEditRejected, {int maxParseDepth = kMaxJsonDepth, {int maxParseNodes = kMaxJsonNodes, {bool parseInIsolate = false, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength, {void Function(JsonDocumentChange)? onChanged, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {Object? schema)
+ [flutter]   new JsonTree.source({Key? key, {required String source, {bool readOnly = true, {bool Function(JsonNode, JsonEditAction)? canEdit, {JsonEditorStyle? style, {JsonEditorStrings? strings, {JsonTreeOptions options = const JsonTreeOptions(), {void Function(String)? onJsonCopied, {void Function(String)? onPathCopied, {bool showScrollbar = true, {bool? scrollbarThumbVisibility, {bool showSearchBar = true, {bool initiallySearchVisible = false, {bool enableSearchShortcut = true, {void Function(bool)? onSearchVisibilityChanged, {Widget Function(BuildContext)? loadingBuilder, {Widget Function(BuildContext, Object, StackTrace?)? errorBuilder, {Widget Function(BuildContext)? emptyBuilder, {double narrowLayoutBreakpoint = 520, {bool showToolbar = true, {Widget Function(BuildContext, JsonEditorToolbarDetails, Widget)? toolbarBuilder, {bool showSelectionBar = true, {Widget Function(BuildContext, JsonTreeSelectionBarDetails, Widget)? selectionBarBuilder, {bool showStatusBar = true, {Widget Function(BuildContext, JsonTreeStatusBarDetails, Widget)? statusBarBuilder, {Widget Function(BuildContext, JsonTreeSearchBarDetails, Widget)? searchBarBuilder, {void Function(JsonEditResult)? onEditRejected, {int maxParseDepth = kMaxJsonDepth, {int maxParseNodes = kMaxJsonNodes, {bool parseInIsolate = false, {bool parseNestedJsonStrings = false, {int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength, {void Function(JsonDocumentChange)? onChanged, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? validator, {Object? schema)
+ [flutter]   new JsonTree.controlled({Key? key, {required JsonDocumentController document, {JsonTreeSession? session, {bool readOnly = true, {bool Function(JsonNode, JsonEditAction)? canEdit, {JsonEditorStyle? style, {JsonEditorStrings? strings, {JsonTreeOptions options = const JsonTreeOptions(), {void Function(String)? onJsonCopied, {void Function(String)? onPathCopied, {bool showScrollbar = true, {bool? scrollbarThumbVisibility, {bool showSearchBar = true, {bool initiallySearchVisible = false, {bool enableSearchShortcut = true, {void Function(bool)? onSearchVisibilityChanged, {Widget Function(BuildContext)? emptyBuilder, {double narrowLayoutBreakpoint = 520, {bool showToolbar = true, {Widget Function(BuildContext, JsonEditorToolbarDetails, Widget)? toolbarBuilder, {bool showSelectionBar = true, {Widget Function(BuildContext, JsonTreeSelectionBarDetails, Widget)? selectionBarBuilder, {bool showStatusBar = true, {Widget Function(BuildContext, JsonTreeStatusBarDetails, Widget)? statusBarBuilder, {Widget Function(BuildContext, JsonTreeSearchBarDetails, Widget)? searchBarBuilder, {void Function(JsonEditResult)? onEditRejected)
+ [flutter]   field document: JsonDocumentController?
+ [flutter]   field session: JsonTreeSession?
+ [flutter]   field canEdit: bool Function(JsonNode, JsonEditAction)?
+ [flutter]   field style: JsonEditorStyle?
+ [flutter]   field strings: JsonEditorStrings?
+ [flutter]   field options: JsonTreeOptions
+ [flutter]   field initiallySearchVisible: bool
+ [flutter]   field showToolbar: bool
+ [flutter]   field toolbarBuilder: Widget Function(BuildContext, JsonEditorToolbarDetails, Widget)?
+ [flutter]   field showStatusBar: bool
+ [flutter]   field statusBarBuilder: Widget Function(BuildContext, JsonTreeStatusBarDetails, Widget)?
+ [flutter]   field parseNestedJsonStrings: bool
+ [flutter]   field nestedJsonStringMaxLength: int
+ [flutter]   field schema: Object?
### JsonTreeContextMenuItem
- [flutter] class JsonTreeContextMenuItem {} extends Object
+ [flutter] class JsonTreeContextMenuItem {final} extends Object
### JsonTreeEditDraft
- [flutter] class JsonTreeEditDraft {} extends Object
- [flutter]   method copyWith({String? key, {JsonNodeKind? kind, {Object? value, {bool clearKey = false, {bool clearValue = false) -> JsonTreeEditDraft
+ [flutter] class JsonTreeEditDraft {final} extends Object
+ [flutter]   method copyWith({String? Function()? key, {JsonNodeKind? kind, {Object? Function()? value) -> JsonTreeEditDraft
### JsonTreeFullValueDetails
- [flutter] class JsonTreeFullValueDetails {} extends Object
- [flutter]   new JsonTreeFullValueDetails({required JsonNode node, {required String valueText, {required void Function() copy, {required void Function() close, {required JsonTreeStyle style, {required JsonTreeStrings strings)
- [flutter]   field style: JsonTreeStyle
- [flutter]   field strings: JsonTreeStrings
+ [flutter] class JsonTreeFullValueDetails {final} extends Object
+ [flutter]   @internal new JsonTreeFullValueDetails({required JsonNode node, {required String valueText, {required void Function() copy, {required void Function() close, {required JsonEditorStyle style, {required JsonEditorStrings strings)
+ [flutter]   field style: JsonEditorStyle
+ [flutter]   field strings: JsonEditorStrings
### JsonTreeRowData
- [flutter] class JsonTreeRowData {} extends Object
- [flutter]   new JsonTreeRowData({required JsonNode node, {required bool isExpanded, {required bool isCurrentMatch, {required bool isSelected, {required bool isPartiallySelected, {required bool hasKeyboardFocus, {required bool isHovered, {required bool hasSearchQuery, {required RegExp? searchRegExp, {required Color matchColor, {required Color? matchTextColor, {required JsonTreeStyle style, {required JsonTreeStrings strings, {JsonTreeValueDisplay? valueDisplay)
- [flutter]   field style: JsonTreeStyle
- [flutter]   field strings: JsonTreeStrings
- [flutter]   field valueDisplay: JsonTreeValueDisplay?
+ [flutter] class JsonTreeRowData {final} extends Object
+ [flutter]   new JsonTreeRowData({required JsonNode node, {required bool isExpanded, {required bool isCurrentMatch, {required bool isSelected, {required bool isPartiallySelected, {required bool hasKeyboardFocus, {required bool isHovered, {required bool hasSearchQuery, {required RegExp? searchRegExp, {required Color matchColor, {required Color? matchTextColor, {required JsonEditorStyle style, {required JsonEditorStrings strings, {JsonTreeFormat format = JsonTreeFormat.defaults, {JsonEditorValueDisplay? valueDisplay)
+ [flutter]   field style: JsonEditorStyle
+ [flutter]   field strings: JsonEditorStrings
+ [flutter]   field format: JsonTreeFormat
+ [flutter]   field valueDisplay: JsonEditorValueDisplay?
### JsonTreeSearchBar
- [flutter]   new JsonTreeSearchBar({Key? key, {required JsonTreeController controller, {JsonTreeStyle? style, {JsonTreeStrings? strings, {Duration debounceDuration = const Duration(milliseconds: 150), {bool showOptions = true, {bool showFilterToggle = true, {bool showMatchNavigation = true, {bool showResultCount = true, {String? hintText, {TextStyle? hintStyle, {EdgeInsetsGeometry? padding, {TextEditingController? textController, {FocusNode? focusNode, {void Function(String)? onChanged, {void Function()? onClose, {List<Widget> trailing = const [], {double narrowLayoutBreakpoint = 500, {bool enableReplace = false, {bool? replaceExpanded, {bool initialReplaceExpanded = false, {void Function(bool)? onReplaceExpandedChanged, {TextEditingController? replaceController, {FocusNode? replaceFocusNode, {String? replaceHintText, {JsonTreeReplaceResult Function(String, JsonTreeReplaceScope)? onReplace, {JsonTreeReplaceResult Function(String, JsonTreeReplaceScope)? onReplaceAll, {bool Function(JsonNode, JsonTreeEditAction)? canEdit, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? editValidator)
- [flutter]   field controller: JsonTreeController
- [flutter]   field style: JsonTreeStyle?
- [flutter]   field strings: JsonTreeStrings?
- [flutter]   field onReplace: JsonTreeReplaceResult Function(String, JsonTreeReplaceScope)?
- [flutter]   field onReplaceAll: JsonTreeReplaceResult Function(String, JsonTreeReplaceScope)?
- [flutter]   field canEdit: bool Function(JsonNode, JsonTreeEditAction)?
+ [flutter]   new JsonTreeSearchBar({Key? key, {required JsonTreeSession session, {JsonEditorStyle? style, {JsonEditorStrings? strings, {Duration debounceDuration = const Duration(milliseconds: 150), {bool showOptions = true, {bool showFilterToggle = true, {bool showMatchNavigation = true, {bool showResultCount = true, {String? hintText, {TextStyle? hintStyle, {EdgeInsetsGeometry? padding, {TextEditingController? textController, {FocusNode? focusNode, {void Function(String)? onChanged, {void Function()? onClose, {List<Widget> trailing = const [], {double narrowLayoutBreakpoint = 500, {bool enableReplace = false, {bool? replaceExpanded, {bool initialReplaceExpanded = false, {void Function(bool)? onReplaceExpandedChanged, {TextEditingController? replaceController, {FocusNode? replaceFocusNode, {String? replaceHintText, {JsonTreeEditResult Function(String, JsonTreeReplaceScope)? onReplace, {JsonTreeEditResult Function(String, JsonTreeReplaceScope)? onReplaceAll, {bool Function(JsonNode, JsonEditAction)? canEdit, {JsonEditValidationResult Function(JsonDocument, JsonEdit)? editValidator)
+ [flutter]   field session: JsonTreeSession
+ [flutter]   field style: JsonEditorStyle?
+ [flutter]   field strings: JsonEditorStrings?
+ [flutter]   field onReplace: JsonTreeEditResult Function(String, JsonTreeReplaceScope)?
+ [flutter]   field onReplaceAll: JsonTreeEditResult Function(String, JsonTreeReplaceScope)?
+ [flutter]   field canEdit: bool Function(JsonNode, JsonEditAction)?
### JsonTreeSearchBarDetails
- [flutter] class JsonTreeSearchBarDetails {} extends Object
- [flutter]   new JsonTreeSearchBarDetails({required JsonTreeController controller, {required FocusNode focusNode, {required void Function()? close, {required JsonTreeStyle style, {required JsonTreeStrings strings, {bool enableReplace = false, {bool isReplaceExpanded = false, {void Function(bool)? setReplaceExpanded)
- [flutter]   field controller: JsonTreeController
- [flutter]   field style: JsonTreeStyle
- [flutter]   field strings: JsonTreeStrings
+ [flutter] class JsonTreeSearchBarDetails {final} extends Object
+ [flutter]   @internal new JsonTreeSearchBarDetails({required JsonTreeSession session, {required FocusNode focusNode, {required void Function()? close, {required JsonEditorStyle style, {required JsonEditorStrings strings, {bool enableReplace = false, {bool isReplaceExpanded = false, {void Function(bool)? setReplaceExpanded)
+ [flutter]   field session: JsonTreeSession
+ [flutter]   field style: JsonEditorStyle
+ [flutter]   field strings: JsonEditorStrings
### JsonTreeSelectionBar
- [flutter]   new JsonTreeSelectionBar({Key? key, {required JsonTreeController controller, {JsonTreeStyle? style, {JsonTreeStrings? strings, {required void Function() onCopySelection, {void Function()? onSelectAll, {void Function()? onClearSelection, {void Function()? onDuplicateSelection, {void Function()? onCutSelection, {void Function()? onRemoveSelection, {JsonTreeSelectionBarPlacement placement = JsonTreeSelectionBarPlacement.docked, {EdgeInsetsGeometry? padding, {List<Widget> trailing = const [], {double narrowLayoutBreakpoint = 380)
- [flutter]   field controller: JsonTreeController
- [flutter]   field style: JsonTreeStyle?
- [flutter]   field strings: JsonTreeStrings?
- [flutter]   field placement: JsonTreeSelectionBarPlacement
+ [flutter]   new JsonTreeSelectionBar({Key? key, {required JsonTreeSession session, {JsonEditorStyle? style, {JsonEditorStrings? strings, {required void Function() onCopySelection, {void Function()? onSelectAll, {void Function()? onClearSelection, {void Function()? onDuplicateSelection, {void Function()? onCutSelection, {void Function()? onRemoveSelection, {JsonEditorSelectionBarPlacement placement = JsonEditorSelectionBarPlacement.docked, {EdgeInsetsGeometry? padding, {List<Widget> trailing = const [], {double narrowLayoutBreakpoint = 380)
+ [flutter]   field session: JsonTreeSession
+ [flutter]   field style: JsonEditorStyle?
+ [flutter]   field strings: JsonEditorStrings?
+ [flutter]   field placement: JsonEditorSelectionBarPlacement
### JsonTreeSelectionBarDetails
- [flutter] class JsonTreeSelectionBarDetails {} extends Object
- [flutter]   new JsonTreeSelectionBarDetails({required JsonTreeController controller, {required int selectionCount, {required void Function() copySelection, {required void Function() selectAll, {required void Function() clearSelection, {void Function()? duplicateSelection, {void Function()? cutSelection, {void Function()? removeSelection, {JsonTreeSelectionBarPlacement placement = JsonTreeSelectionBarPlacement.docked, {required JsonTreeStyle style, {required JsonTreeStrings strings)
- [flutter]   field controller: JsonTreeController
- [flutter]   field placement: JsonTreeSelectionBarPlacement
- [flutter]   field style: JsonTreeStyle
- [flutter]   field strings: JsonTreeStrings
+ [flutter] class JsonTreeSelectionBarDetails {final} extends Object
+ [flutter]   @internal new JsonTreeSelectionBarDetails({required JsonTreeSession session, {required int selectionCount, {required void Function() copySelection, {required void Function() selectAll, {required void Function() clearSelection, {void Function()? duplicateSelection, {void Function()? cutSelection, {void Function()? removeSelection, {JsonEditorSelectionBarPlacement placement = JsonEditorSelectionBarPlacement.docked, {required JsonEditorStyle style, {required JsonEditorStrings strings)
+ [flutter]   field session: JsonTreeSession
+ [flutter]   field placement: JsonEditorSelectionBarPlacement
+ [flutter]   field style: JsonEditorStyle
+ [flutter]   field strings: JsonEditorStrings
### JsonTreeValueEditorDetails
- [flutter] class JsonTreeValueEditorDetails {} extends Object
- [flutter]   new JsonTreeValueEditorDetails({required JsonNode? node, {required bool isNewNode, {required JsonTreeEditDraft initial, {required String? Function(JsonTreeEditDraft) validate, {required String? Function(JsonTreeEditDraft) submit, {required void Function() cancel, {required JsonTreeStyle style, {required JsonTreeStrings strings)
- [flutter]   field style: JsonTreeStyle
- [flutter]   field strings: JsonTreeStrings
+ [flutter] class JsonTreeValueEditorDetails {final} extends Object
+ [flutter]   @internal new JsonTreeValueEditorDetails({required JsonNode? node, {required bool isNewNode, {required JsonTreeEditDraft initial, {required String? Function(JsonTreeEditDraft) validate, {required String? Function(JsonTreeEditDraft) submit, {required void Function() cancel, {required JsonEditorStyle style, {required JsonEditorStrings strings)
+ [flutter]   field style: JsonEditorStyle
+ [flutter]   field strings: JsonEditorStrings
### JsonTreeContextMenuBuilder
- [flutter] typedef JsonTreeContextMenuBuilder = List<JsonTreeContextMenuItem>? Function(BuildContext, JsonNode, JsonTreeRowData)
+ [flutter] typedef JsonTreeContextMenuBuilder = List<JsonTreeContextMenuItem>? Function(BuildContext, JsonNode, JsonTreeRowData, List<JsonTreeContextMenuItem>)
### JsonTreeReplaceAction
- [flutter] typedef JsonTreeReplaceAction = JsonTreeReplaceResult Function(String, JsonTreeReplaceScope)
+ [flutter] typedef JsonTreeReplaceAction = JsonTreeEditResult Function(String, JsonTreeReplaceScope)