import 'package:meta/meta.dart';

import 'json_pane_binding.dart';

/// Internal registry mapping a `JsonEditorController` to the transition guard
/// currently registered by its mounted Tree or Table pane.
///
/// Each registration returns a [JsonPaneBinding] whose release clears only
/// that registration, so a stale dispose can never clear a newer guard.
@internal
final class JsonEditorTransitionBinding {
  JsonEditorTransitionBinding._();

  static final Expando<({Object token, bool Function() guard})> _guards =
      Expando<({Object token, bool Function() guard})>(
        'JsonEditorController.transitionGuard',
      );

  /// Returns the active guard for [controller], or `null` when none is
  /// registered.
  static bool Function()? guardFor(Object controller) =>
      _guards[controller]?.guard;

  /// Registers [guard] for [controller] and returns its release handle.
  static JsonPaneBinding register(Object controller, bool Function() guard) {
    final token = Object();
    _guards[controller] = (token: token, guard: guard);
    return JsonPaneBinding(() {
      final entry = _guards[controller];
      if (entry != null && identical(entry.token, token)) {
        _guards[controller] = null;
      }
    });
  }

  /// Clears any guard registered for [controller] (controller disposal).
  static void releaseAll(Object controller) {
    _guards[controller] = null;
  }
}
