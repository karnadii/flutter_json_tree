import 'package:meta/meta.dart';

/// Internal lifetime binding between a session and its document controller.
///
/// When the document controller is disposed first, it calls
/// `detachFromDocument` on every still-bound session so reverse teardown is
/// safe; disposing the session instead removes the binding itself.
@internal
abstract interface class JsonBoundSession {
  /// Detaches from the owning document controller without disposing the
  /// session.
  void detachFromDocument();
}
