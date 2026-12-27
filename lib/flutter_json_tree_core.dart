/// Flutter-free core library for `flutter_json_tree`.
///
/// Provides `JsonDocument`, `JsonNode`, `JsonTreeFormat`, `JsonPathFormat`,
/// `JsonSearchOptions`, `JsonTextMatch`, `JsonEditorStrings`, the replace models
/// (`JsonTreeReplaceScope`, `JsonTreeReplaceResult`), and the editing models
/// (`JsonEdit`, `JsonEditResult`, `JsonEditHistory`, `JsonDocumentChange`) with
/// no Flutter widget imports.
library;

export 'src/core/json_csv.dart' show JsonCsv;
export 'src/core/json_diff.dart'
    show JsonArrayMatching, JsonDiff, JsonDiffEntry, JsonDiffKind;
export 'src/core/json_document.dart' show JsonDocument;
export 'src/core/json_document_change.dart'
    show JsonChangeSource, JsonDocumentChange;
export 'src/core/json_duplicate_key.dart' show JsonDuplicateKey;
export 'src/core/json_duration.dart' show JsonDurationFormat;
export 'src/core/json_edit.dart'
    show
        JsonBatchEdit,
        JsonChangeTypeEdit,
        JsonDuplicateEdit,
        JsonEdit,
        JsonExtractSubtreeEdit,
        JsonInsertEdit,
        JsonMoveEdit,
        JsonRemoveEdit,
        JsonRenameKeyEdit,
        JsonSetRootEdit,
        JsonSetValueEdit,
        JsonSortEdit,
        JsonSortMode;
export 'src/core/json_edit_history.dart'
    show JsonEditHistory, JsonEditHistoryEntry;
export 'src/core/json_edit_validation.dart'
    show
        JsonEditErrorCode,
        JsonEditResult,
        JsonEditValidationResult,
        JsonEditValidationSource,
        JsonEditValidator;
export 'src/core/json_node.dart' show JsonNode, JsonNodeId, JsonNodeKind;
export 'src/core/json_node_marks.dart' show JsonNodeMarks;
export 'src/core/json_number.dart' show JsonNumber;
export 'src/core/json_parser.dart'
    show kDefaultNestedJsonStringMaxLength, kMaxJsonDepth, kMaxJsonNodes;
export 'src/core/json_path_format.dart' show JsonPathFormat;
export 'src/core/json_repair.dart'
    show JsonRepairChange, JsonRepairKind, JsonRepairResult, repairJson;
export 'src/core/json_replaced_part.dart' show JsonReplacedPart;
export 'src/core/json_schema.dart'
    show JsonSchemaDiagnostic, JsonSchemaDiagnosticSeverity, validateJsonSchema;
export 'src/core/json_search_options.dart' show JsonSearchOptions;
export 'src/core/json_syntax_error.dart'
    show JsonSyntaxError, JsonSyntaxErrorCode;
export 'src/core/json_transform.dart' show JsonTransform, JsonTransformResult;
export 'src/core/json_tree_format.dart' show JsonTreeFormat;
export 'src/core/json_tree_replace.dart'
    show JsonTreeReplaceResult, JsonTreeReplaceScope;
export 'src/core/text_search.dart' show JsonTextMatch;
export 'src/l10n/json_tree_edit_strings.dart' show JsonEditorEditStrings;
export 'src/l10n/json_tree_strings.dart' show JsonEditorStrings;
