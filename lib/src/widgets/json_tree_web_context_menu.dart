import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

/// Hover-scoped, reference-counted suppression of the browser's native
/// context menu on web.
///
/// Flutter web shows the browser menu on right-click alongside (or instead
/// of) the framework menu. While the pointer is over a [JsonTree] with
/// context menus enabled, this removes the browser menu so only the tree's
/// own menu appears; anywhere else on the page the browser menu behaves
/// normally. Multiple trees (or one tree mounted twice) share one count, so
/// the browser menu is restored only after the last hover ends.
///
/// The count is tracked on every platform so widget tests can observe the
/// lifecycle; the platform calls only run when [kIsWeb].
@internal
class JsonTreeWebContextMenuSuppressor {
  JsonTreeWebContextMenuSuppressor._();

  static int _refCount = 0;

  /// Whether at least one tree currently hovers with suppression active.
  static bool get isActive => _refCount > 0;

  /// Current reference count, for tests.
  @visibleForTesting
  static int get debugRefCount => _refCount;

  /// Marks one more hover as suppressing the browser menu.
  static void acquire() {
    _refCount++;
    if (_refCount == 1 && kIsWeb) {
      unawaited(BrowserContextMenu.disableContextMenu());
    }
  }

  /// Marks one hover as no longer suppressing the browser menu.
  static void release() {
    if (_refCount == 0) return;
    _refCount--;
    if (_refCount == 0 && kIsWeb) {
      unawaited(BrowserContextMenu.enableContextMenu());
    }
  }

  /// Resets the count without platform calls; for tests only.
  @visibleForTesting
  static void resetForTesting() {
    _refCount = 0;
  }
}
