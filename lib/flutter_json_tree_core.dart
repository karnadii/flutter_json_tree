/// Flutter-free core library for `flutter_json_tree`.
///
/// Provides `JsonDocument`, `JsonNode`, `JsonTreeFormat`, `JsonTreePathFormat`,
/// `JsonTreeSearchOptions`, and `JsonTreeStrings` with no Flutter widget
/// imports.
library;

export 'src/core/json_document.dart';
export 'src/core/json_node.dart' hide kMaxGuideMaskBits;
export 'src/core/json_parser.dart' show kMaxJsonDepth, kMaxJsonNodes;
export 'src/core/json_tree_format.dart';
export 'src/core/json_tree_path_format.dart';
export 'src/core/json_tree_search_options.dart';
export 'src/l10n/json_tree_strings.dart';
