/// Flutter-free core library for `flutter_json_tree`.
///
/// Provides `JsonDocument`, `JsonNode`, `JsonTreeFormat`, `JsonPathFormat`,
/// `JsonSearchOptions`, `JsonTextMatch`, `JsonEditorStrings`, the replace models
/// (`JsonTreeReplaceScope`, `JsonTreeReplaceResult`), and the editing models
/// (`JsonEdit`, `JsonEditResult`, `JsonEditHistory`, `JsonDocumentChange`) with
/// no Flutter widget imports.
library;

export 'src/core/json_document.dart';
export 'src/core/json_document_change.dart';
export 'src/core/json_edit.dart';
export 'src/core/json_edit_history.dart';
export 'src/core/json_edit_validation.dart';
export 'src/core/json_node.dart'
    hide kMaxGuideMaskBits, nestedStringOriginIsObject;
export 'src/core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
export 'src/core/json_schema.dart'
    hide resolveSchemaForNode, propertySchemaForKey;
export 'src/core/json_tree_format.dart';
export 'src/core/json_path_format.dart';
export 'src/core/json_tree_replace.dart'
    show JsonTreeReplaceResult, JsonTreeReplaceScope;
export 'src/core/json_search_options.dart';
export 'src/core/text_search.dart' show JsonTextMatch;
export 'src/l10n/json_tree_edit_strings.dart';
export 'src/l10n/json_tree_strings.dart';
