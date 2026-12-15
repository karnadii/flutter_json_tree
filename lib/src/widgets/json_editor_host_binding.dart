import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../controller/json_pane_binding.dart';

/// Internal host binding that lets a hosting `JsonEditor` receive guarded
/// mode transitions from a mounted Tree or Table pane.
///
/// Kept out of the public widget signatures: a standalone pane has no host
/// binding and never registers a guard.
@internal
class JsonEditorHostBinding extends InheritedWidget {
  /// Creates a host binding that registers the active pane's transition
  /// guard and returns its release handle.
  const JsonEditorHostBinding({
    super.key,
    required this.registerTransitionGuard,
    required super.child,
  });

  /// Registers the active pane's transition guard and returns its release
  /// handle.
  final JsonPaneBinding Function(bool Function() guard) registerTransitionGuard;

  /// Returns the nearest editor host binding, or `null` for standalone panes.
  static JsonEditorHostBinding? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<JsonEditorHostBinding>();

  @override
  bool updateShouldNotify(JsonEditorHostBinding oldWidget) =>
      registerTransitionGuard != oldWidget.registerTransitionGuard;
}
