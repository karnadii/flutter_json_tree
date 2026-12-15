/// Minimal JSON-RPC client for the Dart VM service.
///
/// Used by the memory measurement harness (`memory_profile_test.dart`) and
/// its runner (`run_memory_profile.dart`). Pure Dart (`dart:io` WebSocket)
/// so it works both inside `flutter test` and in a plain `dart` process.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A JSON-RPC 2.0 client for one Dart VM service endpoint.
///
/// The VM service speaks JSON-RPC over a WebSocket at
/// `<service-uri>/ws`. Call [connect] with the HTTP service URI (the one
/// printed as "The Dart VM service is listening on ..."), then use [call]
/// for protocol methods.
class VmServiceClient {
  VmServiceClient._(this._socket, this.serviceUri, this.timeout)
    : wsUri = serviceUri.replace(scheme: 'ws').resolve('ws');

  /// The HTTP service URI, for example `http://127.0.0.1:1234/token=/`.
  final Uri serviceUri;

  /// The WebSocket endpoint derived from [serviceUri].
  final Uri wsUri;

  /// Per-request timeout.
  final Duration timeout;

  final WebSocket _socket;
  final Map<int, Completer<Map<String, Object?>>> _pending =
      <int, Completer<Map<String, Object?>>>{};
  int _nextId = 0;

  /// Connects to the VM service at [serviceUri].
  ///
  /// Throws if the endpoint is unreachable.
  static Future<VmServiceClient> connect(
    Uri serviceUri, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final client = VmServiceClient._(
      await WebSocket.connect(
        serviceUri.replace(scheme: 'ws').resolve('ws').toString(),
      ),
      serviceUri,
      timeout,
    );
    client._socket.listen(client._onMessage);
    return client;
  }

  void _onMessage(Object? data) {
    final message = jsonDecode(data! as String) as Map<String, Object?>;
    final id = message['id'] as int?;
    final completer = id == null ? null : _pending.remove(id);
    if (completer == null) return;
    final error = message['error'];
    if (error != null) {
      completer.completeError(StateError('VM service error: $error'));
      return;
    }
    final result = message['result'];
    completer.complete(
      result is Map
          ? result.cast<String, Object?>()
          : const <String, Object?>{},
    );
  }

  /// Sends one JSON-RPC request and returns its result object.
  ///
  /// Throws [StateError] for a service error and [TimeoutException] after
  /// 30 seconds.
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const <String, Object?>{},
  ]) {
    final id = ++_nextId;
    final completer = Completer<Map<String, Object?>>();
    _pending[id] = completer;
    _socket.add(
      jsonEncode(<String, Object?>{
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        'params': params,
      }),
    );
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('VM service call $method timed out');
      },
    );
  }

  /// Returns the ids of the currently running isolates.
  Future<List<String>> isolateIds() async {
    final vm = await call('getVM');
    final isolates = (vm['isolates'] as List? ?? const <Object?>[])
        .cast<Map<Object?, Object?>>();
    return <String>[for (final isolate in isolates) isolate['id']! as String];
  }

  /// Resumes every running isolate (used to release `--start-paused`).
  Future<void> resumeAll() async {
    for (final isolateId in await isolateIds()) {
      await call('resume', <String, Object?>{'isolateId': isolateId});
    }
  }

  /// Runs a full garbage collection for [isolateId].
  Future<void> collectAllGarbage(String isolateId) =>
      call('collectAllGarbage', <String, Object?>{'isolateId': isolateId});

  /// Returns the `MemoryUsage` object for [isolateId] from
  /// `getMemoryUsage`.
  Future<Map<String, Object?>> getMemoryUsage(String isolateId) =>
      call('getMemoryUsage', <String, Object?>{'isolateId': isolateId});

  /// Returns the allocation profile for [isolateId].
  ///
  /// With [gc] the service performs a full collection first; with [reset]
  /// the per-class accumulators restart from zero.
  Future<Map<String, Object?>> getAllocationProfile(
    String isolateId, {
    bool gc = false,
    bool reset = false,
  }) => call('getAllocationProfile', <String, Object?>{
    'isolateId': isolateId,
    if (gc) 'gc': true,
    if (reset) 'reset': true,
  });

  /// Closes the WebSocket connection.
  Future<void> close() => _socket.close();
}
