import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

/// Runs [onSave] on `Ctrl`+`S`, or `Cmd`+`S`, while the focus is inside
/// [child].
///
/// A `null` [onSave] leaves the shortcut to the app and the browser.
@internal
class JsonSaveShortcut extends StatelessWidget {
  /// Wraps a pane.
  const JsonSaveShortcut({
    super.key,
    required this.onSave,
    required this.child,
  });

  /// Saves the document.
  final VoidCallback? onSave;

  /// The pane.
  final Widget child;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final save = onSave;
    final keyboard = HardwareKeyboard.instance;
    if (save == null ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyS ||
        !(keyboard.isControlPressed || keyboard.isMetaPressed) ||
        keyboard.isShiftPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    save();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: child,
  );
}
