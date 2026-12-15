import 'package:meta/meta.dart';

/// Handle for one mounted pane's registration on a session or editor host.
///
/// Releasing is idempotent and clears only this registration, so a stale
/// widget disposing after a rekey can never clear a newer binding.
@internal
final class JsonPaneBinding {
  /// Creates a binding whose `release` runs its callback at most once.
  JsonPaneBinding(this._onRelease);

  void Function()? _onRelease;

  /// Whether this binding still owns its registration.
  bool get isActive => _onRelease != null;

  /// Releases this registration once; later calls are no-ops.
  void release() {
    final onRelease = _onRelease;
    if (onRelease == null) return;
    _onRelease = null;
    onRelease();
  }
}
