import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../controller/json_document_controller.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/json_tree_style.dart';
import 'json_editor_notice.dart';

/// Warns that the loaded source repeated object keys, until dismissed.
///
/// The dismissal lives on the document, so it holds across view switches.
@internal
class JsonDuplicateKeysNotice extends StatelessWidget {
  /// Creates the notice for [document].
  const JsonDuplicateKeysNotice({
    super.key,
    required this.document,
    required this.style,
    required this.strings,
  });

  /// The document controller whose load is reported.
  final JsonDocumentController document;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// Localized labels.
  final JsonEditorStrings strings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: document,
    builder: (context, _) {
      final keys = document.core.duplicateKeyWarning;
      if (keys.isEmpty) return const SizedBox.shrink();
      return JsonEditorNotice(
        message: strings.duplicateKeysWarning(keys),
        severity: JsonEditorNoticeSeverity.warning,
        onDismiss: document.core.dismissDuplicateKeyWarning,
        style: style,
        strings: strings,
      );
    },
  );
}
