/// Memory measurements for the performance plan (phases 01, 08 and 09).
///
/// Run from the package root through `run_memory_profile.dart`, which
/// enables the Dart VM service and resumes the paused test:
///
/// ```sh
/// dart benchmark/run_memory_profile.dart
/// ```
///
/// Each `MEM` line is a measurement in bytes unless the key says otherwise.
/// Heap numbers come from the VM service after a full garbage collection,
/// so they are *retained* Dart heap, not RSS. `heapCapacity` is the VM's
/// page-granular capacity and only an upper-bound indicator.
/// `sampledPeakBytes` is a lower bound: a helper isolate polls heap usage
/// continuously while the workload runs, so short spikes between polls are
/// missed; it is reported only for the multi-millisecond broad parses.
///
/// Fixtures are deterministic. Nothing here edits production code.
///
/// The harness imports the controller/session surface directly instead of
/// the widget barrel: it measures document, session and mode-switch memory,
/// never renders a widget, and stays compilable while widget files change.
library;

import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/controller/json_code_session.dart';
import 'package:flutter_json_tree/src/controller/json_document_controller.dart';
import 'package:flutter_json_tree/src/controller/json_editor_controller.dart';
import 'package:flutter_json_tree/src/controller/json_tree_session.dart';
import 'package:flutter_json_tree/src/widgets/json_editor_modes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vm_service_client.dart';

const int _kBroadItems = 10000;
const int _kNestedItems = 2000;
const int _kDeepLevels = 200;
const int _kTypingEdits = 200;
const int _kTypingItems = 6500;
const int _kLoadIterations = 10;
const int _kModeRoundTrips = 20;

VmServiceClient? _client;
String _isolateId = '';

void _report(String message) {
  // ignore: avoid_print
  print(message);
}

/// ~11 nodes per record, same shape used by the other benchmarks.
List<Map<String, Object?>> _records(int items) =>
    List<Map<String, Object?>>.generate(
      items,
      (i) => <String, Object?>{
        'id': i,
        'label': 'Item #$i',
        'type': i.isEven ? 'even' : 'odd',
        'data': <String, Object?>{
          'value': i * 100,
          'flag': i % 10 == 0,
          'needle': i == items - 1 ? 'needle' : 'haystack',
        },
      },
    );

/// Records whose string values are themselves JSON documents.
List<Map<String, Object?>> _nestedRecords(int items) =>
    List<Map<String, Object?>>.generate(
      items,
      (i) => <String, Object?>{
        'id': i,
        'payload': '{"x": $i, "y": [1, 2, 3], "label": "nested $i"}',
      },
    );

/// A single [levels]-deep chain of one-element arrays around a small object.
Object? _deepValue(int levels) {
  Object? value = <String, Object?>{'leaf': 'value'};
  for (var i = 0; i < levels; i++) {
    value = <Object?>[value];
  }
  return value;
}

String _jsonText(Object? value) => jsonEncode(value);

class _MemoryUsage {
  const _MemoryUsage(this.heapUsage, this.heapCapacity, this.externalUsage);

  factory _MemoryUsage.fromJson(Map<String, Object?> json) => _MemoryUsage(
    (json['heapUsage'] as num?)?.toInt() ?? 0,
    (json['heapCapacity'] as num?)?.toInt() ?? 0,
    (json['externalUsage'] as num?)?.toInt() ?? 0,
  );

  final int heapUsage;
  final int heapCapacity;
  final int externalUsage;
}

/// Runs a full collection twice: the first pass frees ordinary garbage, the
/// second settles objects released by finalizers or weak handles.
///
/// The VM service no longer exposes a public collect RPC; the private
/// `_collectAllGarbage` used by the DevTools GC button is fast. If a future
/// VM drops it, fall back to `getAllocationProfile(gc: true)`.
Future<void> _collectGarbage(VmServiceClient client) async {
  try {
    for (var pass = 0; pass < 2; pass++) {
      await client.call('_collectAllGarbage', <String, Object?>{
        'isolateId': _isolateId,
      });
    }
  } on StateError {
    await client.getAllocationProfile(_isolateId, gc: true);
    await client.getAllocationProfile(_isolateId, gc: true);
  }
}

Future<_MemoryUsage> _heap(VmServiceClient client) async =>
    _MemoryUsage.fromJson(await client.getMemoryUsage(_isolateId));

/// Heap usage after a full collection.
Future<int> _settledHeap(VmServiceClient client) async {
  await _collectGarbage(client);
  return (await _heap(client)).heapUsage;
}

String _deltaFields(
  String label, {
  required int baseline,
  required _MemoryUsage current,
  int? retained,
  int? sampledPeak,
  int? elapsedUs,
}) {
  final buffer = StringBuffer('MEM $label ')
    ..write('heapDelta=${current.heapUsage - baseline} ')
    ..write('heapCapacity=${current.heapCapacity} ');
  if (sampledPeak != null) {
    buffer.write('sampledPeakBytes=$sampledPeak ');
  }
  if (retained != null) {
    buffer.write('retainedBytes=${retained - baseline} ');
  }
  if (elapsedUs != null) {
    buffer.write('elapsedUs=$elapsedUs ');
  }
  return buffer.toString().trimRight();
}

// ---------------------------------------------------------------------------
// Peak sampling
// ---------------------------------------------------------------------------

/// Polls heap usage from a helper isolate while the main isolate runs
/// [workload], and returns the maximum sample in bytes.
///
/// The main isolate cannot poll while it is busy, so the sampler runs on its
/// own isolate with its own VM service connection. Under
/// `flutter test --start-paused` every new isolate starts paused, so it is
/// resumed through the service first.
Future<int> _samplePeakDuring(
  VmServiceClient client,
  void Function() workload,
) async {
  final ready = ReceivePort();
  final results = ReceivePort();
  final isolate = await Isolate.spawn(_samplerIsolate, <Object?>[
    ready.sendPort,
    results.sendPort,
    client.serviceUri.toString(),
    _isolateId,
  ]);
  try {
    await _resumeSpawnedIsolates(client);
    final control =
        await ready.first.timeout(const Duration(seconds: 10)) as SendPort;
    workload();
    control.send('stop');
    return await results.first.timeout(const Duration(seconds: 10)) as int;
  } finally {
    isolate.kill(priority: Isolate.immediate);
    ready.close();
    results.close();
  }
}

Future<void> _resumeSpawnedIsolates(VmServiceClient client) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final spawned = <String>[
      for (final isolateId in await client.isolateIds())
        if (isolateId != _isolateId) isolateId,
    ];
    if (spawned.isNotEmpty) {
      for (final isolateId in spawned) {
        await client.call('resume', <String, Object?>{'isolateId': isolateId});
      }
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  throw StateError('spawned sampler isolate never appeared');
}

/// Helper isolate: connects its own VM service socket, polls heap usage for
/// [args] `[ready, results, serviceUri, isolateId]` as fast as the service
/// answers, and reports the maximum when told to stop.
Future<void> _samplerIsolate(List<Object?> args) async {
  final ready = args[0] as SendPort;
  final results = args[1] as SendPort;
  final targetIsolate = args[3] as String;
  final control = ReceivePort();
  var running = true;
  control.listen((_) => running = false);
  var peak = 0;
  try {
    final client = await VmServiceClient.connect(Uri.parse(args[2] as String));
    try {
      ready.send(control.sendPort);
      while (running) {
        final usage = await client.getMemoryUsage(targetIsolate);
        final heapUsage = (usage['heapUsage'] as num?)?.toInt() ?? 0;
        if (heapUsage > peak) peak = heapUsage;
      }
    } finally {
      await client.close();
    }
  } finally {
    results.send(peak);
    control.close();
  }
}

// ---------------------------------------------------------------------------
// Parse measurements
// ---------------------------------------------------------------------------

/// Measures one parse workload.
///
/// The parsed document is held while the retained heap is read and then
/// released, so `retainedBytes` is the document's live cost and
/// `releasedBytes` shows the heap afterwards.
Future<void> _measureParse(
  VmServiceClient client,
  String label,
  JsonDocument Function() parse, {
  bool samplePeak = false,
}) async {
  await _collectGarbage(client);
  final baseline = (await _heap(client)).heapUsage;
  JsonDocument? document;
  int? peak;
  final watch = Stopwatch()..start();
  if (samplePeak) {
    peak = await _samplePeakDuring(client, () {
      document = parse();
    });
  } else {
    document = parse();
  }
  watch.stop();
  final after = await _heap(client);
  final retained = await _settledHeap(client);
  final nodes = document!.length;
  document = null;
  final released = await _settledHeap(client);
  _report(
    '${_deltaFields(label, baseline: baseline, current: after, retained: retained, sampledPeak: peak == null ? null : peak - baseline, elapsedUs: watch.elapsedMicroseconds)} nodes=$nodes releasedBytes=${released - baseline}',
  );
}

/// Creates a controller and tree session over [text], then disposes both.
Future<void> _loadAndDispose(String text) async {
  final controller = JsonDocumentController()..load(text);
  final session = JsonTreeSession(document: controller);
  expect(session.document, same(controller.document));
  session.dispose();
  controller.dispose();
}

/// Retained heap of one live document + tree session over [text].
///
/// Disposes them before returning so the caller's locals cannot keep the
/// document reachable during the released-heap measurement.
Future<int> _liveDocumentRetained(
  VmServiceClient client,
  String text,
  int base,
) async {
  final controller = JsonDocumentController()..load(text);
  final session = JsonTreeSession(document: controller);
  final live = await _settledHeap(client) - base;
  session.dispose();
  controller.dispose();
  return live;
}

/// Loads [text] into one controller [_kLoadIterations] times, sampling the
/// settled heap after each replacement load.
Future<List<int>> _reloadIntoOneController(
  VmServiceClient client,
  String text,
  int base,
) async {
  final controller = JsonDocumentController();
  final samples = <int>[];
  for (var i = 0; i < _kLoadIterations; i++) {
    controller.load(text);
    samples.add(await _settledHeap(client) - base);
  }
  controller.dispose();
  return samples;
}

/// Mode round-trips plus a pending draft over one loaded document.
///
/// Disposes the editor and document before returning; the caller measures
/// the released heap afterwards.
Future<({List<int> samples, int withDraft, int afterSwitches})>
_runModeWorkload(VmServiceClient client, String text, int base) async {
  final controller = JsonDocumentController()..load(text);
  final editor = JsonEditorController(document: controller);
  final samples = <int>[];
  for (var i = 0; i < _kModeRoundTrips; i++) {
    for (final mode in <JsonEditorMode>[
      JsonEditorMode.code,
      JsonEditorMode.table,
      JsonEditorMode.tree,
    ]) {
      expect(editor.requestMode(mode), isTrue);
      switch (mode) {
        case JsonEditorMode.code:
          editor.codeSession;
        case JsonEditorMode.table:
          editor.tableSession;
        case JsonEditorMode.tree:
          editor.treeSession;
      }
    }
    samples.add(await _settledHeap(client) - base);
  }

  // A pending ~1 MB draft survives switches without being copied per mode.
  final draft = const JsonEncoder.withIndent('  ')
      .convert(_records(_kTypingItems));
  editor.codeSession.saveDraft(
    TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    ),
    baseline: controller.document,
    baselineRevision: controller.contentRevision,
    baselineLoadGeneration: controller.loadGeneration,
    baselineDocumentOwner: controller,
    diverged: true,
    error: null,
    collapsedFolds: const <int>[],
    scrollOffset: 0,
  );
  final withDraft = await _settledHeap(client) - base;
  for (var i = 0; i < _kModeRoundTrips; i++) {
    editor.requestMode(JsonEditorMode.tree);
    editor.requestMode(JsonEditorMode.code);
  }
  final afterSwitches = await _settledHeap(client) - base;
  final draftChars = draft.length;
  editor.dispose();
  controller.dispose();
  _report(
    'MEM modes-draft draftChars=$draftChars '
    'withDraftBytes=$withDraft afterSwitchesBytes=$afterSwitches',
  );
  return (samples: samples, withDraft: withDraft, afterSwitches: afterSwitches);
}

JsonDocument _parseAny(
  Object? data, {
  int maxDepth = kMaxJsonDepth,
  int maxNodes = kMaxJsonNodes,
  bool parseNestedJsonStrings = false,
  int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
}) => data is String
    ? JsonDocument.parse(
        data,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      )
    : JsonDocument.fromValue(
        data,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final info = await developer.Service.getInfo();
    final serviceUri = info.serverUri;
    if (serviceUri == null) {
      _report(
        'SKIP: VM service unavailable; run '
        '`dart benchmark/run_memory_profile.dart` instead.',
      );
      return;
    }
    final client = await VmServiceClient.connect(serviceUri);
    _client = client;
    _isolateId =
        developer.Service.getIsolateId(Isolate.current) ??
        (await client.isolateIds()).first;
    _report(
      'MEM env platform=${Platform.operatingSystem} '
      'dart="${RegExp(r'^\S+ \(\w+\)').stringMatch(Platform.version)}" '
      'processors=${Platform.numberOfProcessors} '
      'rss=${ProcessInfo.currentRss}',
    );
  });

  tearDownAll(() async {
    await _client?.close();
    _client = null;
  });

  test('parse allocation: broad 10k records, text vs decoded', () async {
    final client = _client;
    if (client == null) return;
    final records = _records(_kBroadItems);
    final text = _jsonText(records);
    // Warm up the parser and string interning before measuring.
    _parseAny(text);
    _parseAny(records);

    await _measureParse(client, 'parse-broad-text', () {
      return _parseAny(text);
    }, samplePeak: true);
    await _measureParse(client, 'parse-broad-decoded', () {
      return _parseAny(records);
    }, samplePeak: true);
    _report(
      'MEM parse-broad nodes=${_parseAny(text).length} '
      'textChars=${text.length}',
    );
  });

  test('parse allocation: nested JSON strings on/off', () async {
    final client = _client;
    if (client == null) return;
    final records = _nestedRecords(_kNestedItems);
    final text = _jsonText(records);
    _parseAny(text, parseNestedJsonStrings: true);

    await _measureParse(client, 'parse-nested-off', () {
      return _parseAny(text);
    });
    await _measureParse(client, 'parse-nested-on', () {
      return _parseAny(text, parseNestedJsonStrings: true);
    });
    _report(
      'MEM parse-nested nodesOff=${_parseAny(text).length} '
      'nodesOn=${_parseAny(text, parseNestedJsonStrings: true).length} '
      'textChars=${text.length}',
    );
  });

  test('parse allocation: deep input within limits', () async {
    final client = _client;
    if (client == null) return;
    final deep = _deepValue(_kDeepLevels);
    final text = _jsonText(deep);
    _parseAny(deep);

    await _measureParse(client, 'parse-deep-decoded', () {
      return _parseAny(deep);
    });
    await _measureParse(client, 'parse-deep-text', () {
      return _parseAny(text);
    });
    final document = _parseAny(deep);
    _report(
      'MEM parse-deep levels=$_kDeepLevels nodes=${document.length} '
      'depth=${document.depth} maxDepth=$kMaxJsonDepth',
    );
    expect(document.depth, _kDeepLevels + 1);
  });

  test('parse stages: decode vs flatten vs combined', () async {
    final client = _client;
    if (client == null) return;
    final records = _records(_kBroadItems);
    final text = _jsonText(records);
    _parseAny(text);

    Object? decoded;
    await _measureParse(client, 'stage-decode', () {
      decoded = jsonDecode(text);
      // Re-wrap the decoded value as a trivial document so the shared
      // measurement helper has a result to hold; the decode is the
      // workload being sampled.
      return _parseAny(const <Object?>[]);
    });
    await _measureParse(client, 'stage-flatten', () {
      return _parseAny(decoded);
    });
    await _measureParse(client, 'stage-combined', () {
      return _parseAny(text);
    });
    decoded = null;
  });

  test('retained heap: repeated loading and disposal', () async {
    final client = _client;
    if (client == null) return;
    final text = _jsonText(_records(_kBroadItems));
    // Warm up VM caches (classes, interned strings, code) before the
    // baseline so the first sample is not dominated by one-time setup.
    final warmup = JsonDocumentController()..load(text);
    warmup.dispose();
    _parseAny(text);
    final base = await _settledHeap(client);

    final disposeSamples = <int>[];
    for (var i = 0; i < _kLoadIterations; i++) {
      await _loadAndDispose(text);
      disposeSamples.add(await _settledHeap(client) - base);
    }
    _report('MEM load-dispose samples=$disposeSamples');

    // One live document + tree session. The helper disposes both before it
    // returns, so the caller can measure the released heap without the
    // disposed objects still being reachable from its locals.
    final live = await _liveDocumentRetained(client, text, base);
    final released = await _settledHeap(client) - base;
    _report('MEM load-live retainedBytes=$live releasedBytes=$released');

    // Repeated loads into one long-lived controller: each load replaces the
    // previous document, so the heap must not grow per load.
    final reloadSamples = await _reloadIntoOneController(client, text, base);
    final afterDispose = await _settledHeap(client) - base;
    _report('MEM load-reload samples=$reloadSamples');
    _report('MEM load-after-dispose deltaBytes=$afterDispose');

    expect(
      disposeSamples.reduce((a, b) => a > b ? a : b),
      lessThan(8 * 1024 * 1024),
    );
    expect(reloadSamples.last - reloadSamples.first, lessThan(8 * 1024 * 1024));
    expect(afterDispose, lessThan(8 * 1024 * 1024));
  });

  test('retained heap: 200 typing edits on a ~1 MB draft', () async {
    final client = _client;
    if (client == null) return;
    final draft = const JsonEncoder.withIndent('  ')
        .convert(_records(_kTypingItems));
    expect(draft.length, greaterThan(1000 * 1024));
    final document = JsonDocumentController();
    final session = JsonCodeSession(document: document);
    final base = await _settledHeap(client);

    // Range-edit history, exactly the mounted editor's per-keystroke call.
    var value = TextEditingValue(
      text: draft,
      selection: const TextSelection.collapsed(offset: 0),
    );
    for (var i = 0; i < _kTypingEdits; i++) {
      final offset = (i * 7919) % (value.text.length - 1);
      final next = TextEditingValue(
        text: value.text.replaceRange(offset, offset, 'x'),
        selection: TextSelection.collapsed(offset: offset + 1),
      );
      session.recordTypingUndo(value, next);
      value = next;
    }
    final historyChars = session.typingHistoryRetainedChars;
    final withHistory = await _settledHeap(client);
    expect(historyChars, _kTypingEdits);

    // Undo all: the same entries move to the redo stack.
    var current = value;
    for (var i = 0; i < _kTypingEdits; i++) {
      current = session.undoTypingTo(current)!;
    }
    expect(session.canRedoTyping, isTrue);
    final withRedo = await _settledHeap(client);

    session.clearTypingHistory();
    final cleared = await _settledHeap(client);
    _report(
      'MEM typing-range draftChars=${draft.length} edits=$_kTypingEdits '
      'historyChars=$historyChars historyBytes=${withHistory - cleared} '
      'redoBytes=${withRedo - cleared}',
    );

    // Reference: what 200 full-text snapshots (the previous history shape)
    // retain for the same edits. Materialized, not extrapolated.
    final snapshots = <TextEditingValue>[];
    value = TextEditingValue(
      text: draft,
      selection: const TextSelection.collapsed(offset: 0),
    );
    for (var i = 0; i < _kTypingEdits; i++) {
      snapshots.add(value);
      final offset = (i * 7919) % (value.text.length - 1);
      value = TextEditingValue(
        text: value.text.replaceRange(offset, offset, 'x'),
        selection: TextSelection.collapsed(offset: offset + 1),
      );
    }
    final snapshotHeap = await _settledHeap(client);
    _report(
      'MEM typing-snapshot-reference snapshots=${snapshots.length} '
      'retainedBytes=${snapshotHeap - cleared}',
    );
    expect(snapshots, hasLength(_kTypingEdits));
    expect(snapshotHeap - cleared, greaterThan(100 * 1024 * 1024));

    snapshots.clear();
    value = TextEditingValue.empty;
    current = TextEditingValue.empty;
    session.dispose();
    _report(
      'MEM typing-after-release retainedBytes='
      '${await _settledHeap(client) - base}',
    );
    expect(withHistory - cleared, lessThan(4 * 1024 * 1024));
  });

  test('retained heap: mode round-trips and a pending draft', () async {
    final client = _client;
    if (client == null) return;
    final text = _jsonText(_records(_kBroadItems));
    final base = await _settledHeap(client);
    final result = await _runModeWorkload(client, text, base);
    final released = await _settledHeap(client) - base;
    _report('MEM modes samples=${result.samples}');
    _report('MEM modes-after-dispose deltaBytes=$released');

    expect(
      result.samples.last - result.samples.first,
      lessThan(8 * 1024 * 1024),
    );
    expect(
      (result.afterSwitches - result.withDraft).abs(),
      lessThan(8 * 1024 * 1024),
    );
    expect(released, lessThan(8 * 1024 * 1024));
  });
}
