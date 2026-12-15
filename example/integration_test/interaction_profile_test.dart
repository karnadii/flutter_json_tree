import 'dart:convert';
import 'dart:io';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/code_perf_counters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

// Benchmarks read @internal counters for evidence.
// ignore_for_file: invalid_use_of_internal_member

/// Profile-mode interaction benchmark: parse, async installation, Code typing,
/// Table search/sort/filter/selection, Tree operations, and large fixtures.
///
/// Run with:
///
/// ```sh
/// flutter drive --profile -d macos \
///   --driver=test_driver/interaction_driver.dart \
///   --target=integration_test/interaction_profile_test.dart \
///   --dart-define=GIT_REVISION=$(git rev-parse --short HEAD)
/// ```
///
/// Every number is wall-clock on this machine and is diagnostic only:
/// compare runs of the same scenario, never across machines. Raw output is
/// written to the ignored `build/interaction_profile.json`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmark;

  final results = <String, Object?>{};
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  results['meta'] = {
    'schema': 2,
    'revision': const String.fromEnvironment(
      'GIT_REVISION',
      defaultValue: 'unknown',
    ),
    'runLabel': const String.fromEnvironment('RUN_LABEL', defaultValue: ''),
    'dart': Platform.version,
    'os': Platform.operatingSystem,
    'osVersion': Platform.operatingSystemVersion,
    'hostname': Platform.localHostname,
    'viewport': {
      'width': view.physicalSize.width / view.devicePixelRatio,
      'height': view.physicalSize.height / view.devicePixelRatio,
    },
    'devicePixelRatio': view.devicePixelRatio,
    'textScale': view.platformDispatcher.textScaleFactor,
    'timestamp': DateTime.now().toIso8601String(),
  };

  Map<String, Object?> stats(List<int> us) {
    if (us.isEmpty) return {'samples': 0};
    final sorted = [...us]..sort();
    double ms(int v) => double.parse((v / 1000).toStringAsFixed(2));
    double pct(double p) =>
        ms(sorted[(sorted.length * p).floor().clamp(0, sorted.length - 1)]);
    int over(double limitMs) => us.where((v) => v / 1000 > limitMs).length;
    return {
      'samples': us.length,
      'rawUs': us,
      'avg': ms(us.reduce((a, b) => a + b) ~/ us.length),
      'p50': pct(0.5),
      'p90': pct(0.9),
      'max': ms(sorted.last),
      'over8_33': over(8.33),
      'over16_67': over(16.67),
    };
  }

  void record(String name, Map<String, Object?> value) {
    results[name] = value;
    debugPrint('PROFILE $name $value');
  }

  // Comma-separated scenario tags (parse, tree, modes, table, table-wide,
  // code, code-large, code-long, fixtures); empty runs everything. Pass
  // `--dart-define=PROFILE_ONLY=code-large` to run the expensive ones alone.
  const only = String.fromEnvironment('PROFILE_ONLY');
  bool enabled(String tag) => only.isEmpty || only.split(',').contains(tag);

  void profileTest(String tag, String description, dynamic Function() body) =>
      test(description, body, skip: !enabled(tag));

  void profileWidgets(
    String tag,
    String description,
    WidgetTesterCallback body,
  ) => testWidgets(description, body, skip: !enabled(tag));

  List<Map<String, Object?>> data(int items) => List.generate(
    items,
    (i) => {
      'id': i,
      'label': 'Item #$i',
      'category': i.isEven ? 'even' : 'odd',
      'payload': {'value': i * 100, 'flagged': i % 10 == 0},
    },
  );

  Widget app(Widget child) => MaterialApp(
    theme: ThemeData(brightness: Brightness.dark),
    home: Scaffold(body: child),
  );

  // The benchmark frame policy only pumps frames on request, so the whole
  // file drives frames through pumpBenchmark with a monotonic clock.
  var clock = const Duration(seconds: 1);

  Future<void> pumpFrame(WidgetTester tester) async {
    clock += const Duration(milliseconds: 16);
    await tester.pumpBenchmark(clock);
  }

  Future<void> mount(WidgetTester tester, Widget child) async {
    binding.attachRootWidget(binding.wrapWithDefaultView(app(child)));
    await pumpFrame(tester);
  }

  ScrollPosition panePosition(
    WidgetTester tester,
    Type pane, {
    AxisDirection direction = AxisDirection.down,
  }) {
    final candidates = find.descendant(
      of: find.byType(pane),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == direction,
      ),
    );
    ScrollPosition? best;
    for (var i = 0; i < candidates.evaluate().length; i++) {
      final position = tester.state<ScrollableState>(candidates.at(i)).position;
      if (best == null || position.maxScrollExtent > best.maxScrollExtent) {
        best = position;
      }
    }
    return best!;
  }

  profileTest('parse', 'parse: decoded vs string, nested on/off', () {
    final decoded = data(10000);
    final encoded = jsonEncode(decoded);
    final nestedData = [
      for (var i = 0; i < 2000; i++)
        {'id': i, 'payload': '{"a": $i, "b": [$i]}'},
    ];
    final decodeSamples = <int>[];
    jsonDecode(encoded);
    for (var i = 0; i < 10; i++) {
      final watch = Stopwatch()..start();
      final rows = jsonDecode(encoded) as List;
      watch.stop();
      expect(rows, hasLength(10000));
      decodeSamples.add(watch.elapsedMicroseconds);
    }
    record('decodeOnly10k', stats(decodeSamples));
    final cases = <String, Object? Function()>{
      'decoded10k': () => JsonDocument.fromValue(decoded),
      'string10k': () => JsonDocument.fromValue(encoded),
      'nestedOff2k': () => JsonDocument.fromValue(nestedData),
      'nestedOn2k': () =>
          JsonDocument.fromValue(nestedData, parseNestedJsonStrings: true),
    };
    final summary = <String, Object?>{};
    for (final entry in cases.entries) {
      entry.value(); // warm up
      final samples = <int>[];
      var nodes = 0;
      for (var i = 0; i < 10; i++) {
        final watch = Stopwatch()..start();
        final document = entry.value() as JsonDocument;
        watch.stop();
        samples.add(watch.elapsedMicroseconds);
        nodes = document.length;
      }
      summary[entry.key] = {
        'nodes': nodes,
        'jsonChars': entry.key.startsWith('string') ? encoded.length : null,
        ...stats(samples),
      };
    }
    record('parse', summary);
  });

  profileTest('parse', 'async submission through installation', () async {
    final source = data(10000);
    final controller = JsonDocumentController();
    addTearDown(controller.dispose);
    final samples = <int>[];
    for (var i = 0; i < 5; i++) {
      final watch = Stopwatch()..start();
      final future = controller.loadValueAsync(source);
      await future;
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
      expect(controller.document.length, 90002);
    }
    record('asyncLoad', stats(samples));
  });

  profileWidgets('tree', 'first usable frame at 10k records', (tester) async {
    final samples = <int>[];
    for (var i = 0; i < 3; i++) {
      final fixture = data(10000);
      final watch = Stopwatch()..start();
      await mount(tester, JsonTree(data: fixture));
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
      expect(find.byType(JsonTree), findsOneWidget);
      expect(find.textContaining('Item #'), findsWidgets);
      await mount(tester, const SizedBox.shrink());
    }
    record('treeFirstFrame10k', stats(samples));
  });

  profileWidgets('code-large', 'Code typing in a 10k-record draft', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue(data(10000));
    final session = JsonCodeSession(document: document);
    addTearDown(document.dispose);
    addTearDown(session.dispose);
    await mount(
      tester,
      JsonCode.controlled(
        document: document,
        session: session,
        readOnly: false,
        autofocus: true,
      ),
    );
    await pumpFrame(tester);
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final editor = tester.widget<TextField>(field);
    final window = editor.controller!;
    expect(editor.focusNode!.hasFocus, isTrue);
    final original = document.document.encode(
      indent: const JsonCodeOptions().indent,
    );
    expect(original.length, greaterThan(1000000));
    expect(window.text.length, lessThan(original.length));
    final samples = <int>[];
    JsonCodePerfCounters.resetTimings();
    JsonCodePerfCounters.timingEnabled = true;
    for (var i = 0; i < 12; i++) {
      final pos = window.text.indexOf('Item #0');
      expect(pos, isNonNegative);
      final watch = Stopwatch()..start();
      window.value = TextEditingValue(
        text: window.text.replaceRange(pos, pos, 'x'),
        selection: TextSelection.collapsed(offset: pos + 1),
      );
      await pumpFrame(tester);
      samples.add(watch.elapsedMicroseconds);
    }
    JsonCodePerfCounters.timingEnabled = false;
    expect(
      session.draft!.text,
      original.replaceFirst('Item #0', '${'x' * 12}Item #0'),
    );
    expect(session.isValid, isTrue);
    final steps = <String, Object?>{};
    for (final entry in JsonCodePerfCounters.timings.entries) {
      final calls = JsonCodePerfCounters.timingCalls[entry.key] ?? 1;
      steps[entry.key] = {
        'totalUs': entry.value,
        'calls': calls,
        'usPerEdit': (entry.value / samples.length).round(),
      };
    }
    record('codeTyping10k', {
      'draftChars': original.length,
      'windowChars': window.text.length,
      'steps': steps,
      ...stats(samples),
    });

    // Active search: submit a query with thousands of matches, then type
    // again while the matches are live.
    final searchWatch = Stopwatch()..start();
    session.search('Item #1');
    await pumpFrame(tester);
    searchWatch.stop();
    final matches = session.searchMatchCount;
    expect(matches, greaterThan(1000));
    final searching = <int>[];
    JsonCodePerfCounters.resetTimings();
    JsonCodePerfCounters.timingEnabled = true;
    for (var i = 0; i < 12; i++) {
      final pos = window.text.indexOf('Item #0');
      expect(pos, isNonNegative);
      final watch = Stopwatch()..start();
      window.value = TextEditingValue(
        text: window.text.replaceRange(pos, pos, 'x'),
        selection: TextSelection.collapsed(offset: pos + 1),
      );
      await pumpFrame(tester);
      searching.add(watch.elapsedMicroseconds);
    }
    JsonCodePerfCounters.timingEnabled = false;
    expect(
      session.draft!.text,
      original.replaceFirst('Item #0', '${'x' * 24}Item #0'),
    );
    final searchSteps = <String, Object?>{
      for (final entry in JsonCodePerfCounters.timings.entries)
        entry.key: {
          'totalUs': entry.value,
          'usPerEdit': (entry.value / searching.length).round(),
        },
    };
    record('codeTypingSearch10k', {
      'draftChars': original.length,
      'query': 'Item #1',
      'matches': matches,
      'submitUs': searchWatch.elapsedMicroseconds,
      'steps': searchSteps,
      ...stats(searching),
    });
  });

  profileWidgets(
    'code',
    'code typing, invalid input, caret, folds, undo, search',
    (tester) async {
      final controller = JsonDocumentController()
        ..loadValue({
          'a': {'b': 'hello world'},
          'c': [1, 2, 3],
        });
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await mount(
        tester,
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      );
      final field = find.byKey(const ValueKey('jsonCodeField'));
      expect(field, findsOneWidget);
      final text = tester.widget<TextField>(field).controller!;
      final summary = <String, Object?>{};

      final fold = find.byKey(const ValueKey('jsonCodeFold-1'));
      await tester.tap(fold);
      await pumpFrame(tester);
      expect(session.collapsedFolds, contains(1));
      await tester.tap(fold);
      await pumpFrame(tester);
      expect(session.collapsedFolds, isEmpty);

      // Ten single-character inserts inside a valid string, each driven
      // through the mounted window controller and one pumped frame (the same
      // path platform text input takes after `_onWindowChanged`).
      final valid = <int>[];
      var caret = text.text.indexOf('hello') + 2;
      for (var i = 0; i < 10; i++) {
        final next = text.text.replaceRange(caret, caret, 'x');
        final watch = Stopwatch()..start();
        text.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: caret + 1),
        );
        await pumpFrame(tester);
        watch.stop();
        valid.add(watch.elapsedMicroseconds);
        caret++;
      }
      expect(session.draft!.text, contains('hexxxxxxxxxxllo'));
      summary['validCharInserts'] = stats(valid);

      // Invalid intermediate JSON, then recovery.
      final invalidWatch = Stopwatch()..start();
      text.value = const TextEditingValue(
        text: '{"a": "unterminated',
        selection: TextSelection.collapsed(offset: 18),
      );
      await pumpFrame(tester);
      invalidWatch.stop();
      expect(session.isValid, isFalse);
      final recoveryWatch = Stopwatch()..start();
      text.value = const TextEditingValue(
        text: '{"a": "ok"}',
        selection: TextSelection.collapsed(offset: 10),
      );
      await pumpFrame(tester);
      recoveryWatch.stop();
      summary['invalidIntermediateUs'] = invalidWatch.elapsedMicroseconds;
      summary['recoveryUs'] = recoveryWatch.elapsedMicroseconds;

      // Caret-only moves: no text change, no line-cache rebuild.
      final caretMoves = <int>[];
      for (var i = 0; i < 20; i++) {
        final watch = Stopwatch()..start();
        text.selection = TextSelection.collapsed(
          offset: (1 + i).clamp(0, text.text.length),
        );
        await pumpFrame(tester);
        watch.stop();
        caretMoves.add(watch.elapsedMicroseconds);
      }
      summary['caretOnly'] = stats(caretMoves);

      // Undo the last typing edit.
      final undoWatch = Stopwatch()..start();
      tester
          .widget<JsonEditorToolbar>(find.byType(JsonEditorToolbar))
          .onUndo
          ?.call();
      await pumpFrame(tester);
      undoWatch.stop();
      expect(session.draft!.text, '{"a": "unterminated');
      summary['undoUs'] = undoWatch.elapsedMicroseconds;

      // Active search over the draft, submitted through the session and
      // measured through the next frame.
      final searchWatch = Stopwatch()..start();
      session.search('unterminated');
      await pumpFrame(tester);
      searchWatch.stop();
      summary['searchUs'] = searchWatch.elapsedMicroseconds;
      summary['searchMatches'] = session.searchMatchCount;
      expect(session.searchMatchCount, 1);
      record('codeInteractions', summary);
      expect(tester.takeException(), isNull);
    },
  );

  profileWidgets('table', 'table query sequence, sort, filter, selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()..loadValue(data(10000));
    addTearDown(controller.dispose);
    final session = JsonTableSession(document: controller);
    addTearDown(session.dispose);
    await mount(
      tester,
      JsonTable.controlled(
        document: controller,
        session: session,
        readOnly: true,
        options: const JsonTableOptions(enableRowSelection: true),
      ),
    );

    final summary = <String, Object?>{};
    const expected = {
      'I': 10000,
      'It': 10000,
      'Item': 10000,
      'Item #2': 1111,
      'Item #29': 111,
      '': 0,
    };
    final queries = <String>[];
    final queryTimes = <int>[];
    final counts = <String, Object?>{};
    for (final query in expected.keys) {
      final watch = Stopwatch()..start();
      session.search(query);
      await pumpFrame(tester);
      watch.stop();
      expect(session.searchMatchCount, expected[query]);
      expect(session.displayedRowCount, 10000);
      queries.add(query);
      queryTimes.add(watch.elapsedMicroseconds);
      counts[query.isEmpty ? '(cleared)' : query] = {
        'matches': session.searchMatchCount,
        'displayedRows': session.displayedRowCount,
      };
    }
    summary['queryUs'] = {
      for (var i = 0; i < queries.length; i++)
        queries[i].isEmpty ? '(cleared)' : queries[i]: queryTimes[i],
    };
    summary['queryCounts'] = counts;

    // Filter-only toggle (matches already computed).
    session.search('Item #2');
    await pumpFrame(tester);
    final filterWatch = Stopwatch()..start();
    session.setFilterToMatches(true);
    await pumpFrame(tester);
    filterWatch.stop();
    summary['filterToggleUs'] = filterWatch.elapsedMicroseconds;
    summary['filteredRows'] = session.displayedRowCount;

    expect(session.displayedRowCount, 1111);
    // Sort.
    final sortWatch = Stopwatch()..start();
    final labelColumn = session.columns.singleWhere(
      (column) =>
          column.segments.length == 1 && column.segments.first == 'label',
    );
    expect(session.setSort(labelColumn.id, ascending: false).succeeded, isTrue);
    await pumpFrame(tester);
    sortWatch.stop();
    summary['sortUs'] = sortWatch.elapsedMicroseconds;

    expect(
      session.searchMatches.first.rowId,
      controller.document.nodeAtPath([2999])!.id,
    );
    final sorted = <String, int>{};
    for (final entry in expected.entries) {
      final watch = Stopwatch()..start();
      session.search(entry.key);
      await pumpFrame(tester);
      sorted[entry.key] = watch.elapsedMicroseconds;
      expect(session.searchMatchCount, entry.value);
      expect(
        session.displayedRowCount,
        entry.key.isEmpty ? 10000 : entry.value,
      );
    }
    summary['sortedFilteredQueryUs'] = sorted;

    // Selection: select all displayed, scroll, copy, clear.
    session.setFilterToMatches(false);
    await pumpFrame(tester);
    final selectWatch = Stopwatch()..start();
    session.selectAllDisplayedRows();
    await pumpFrame(tester);
    selectWatch.stop();
    summary['selectAllUs'] = selectWatch.elapsedMicroseconds;
    summary['selectedRows'] = session.selectedRowCount;

    expect(session.selectedRowCount, 10000);
    final position = panePosition(tester, JsonTable);
    final scrollSamples = <int>[];
    for (var i = 1; i <= 10; i++) {
      final watch = Stopwatch()..start();
      position.jumpTo(position.maxScrollExtent * i / 10);
      await pumpFrame(tester);
      watch.stop();
      scrollSamples.add(watch.elapsedMicroseconds);
    }
    summary['scrollWithSelection'] = stats(scrollSamples);

    final copyWatch = Stopwatch()..start();
    final copied = session.encodeSelectedRows();
    copyWatch.stop();
    summary['encodeSelectedUs'] = copyWatch.elapsedMicroseconds;
    expect((jsonDecode(copied!) as List).first['id'], 9999);
    session.clearRowSelection();
    await pumpFrame(tester);
    summary['selectedAfterClear'] = session.selectedRowCount;

    expect(session.selectedRowCount, 0);
    record('tableInteractions', summary);
    expect(tester.takeException(), isNull);
  });

  profileWidgets(
    'tree',
    'tree operations: expand, edit, search, collapse, chunk',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = JsonDocumentController()..loadValue(data(2000));
      addTearDown(controller.dispose);
      final session = JsonTreeSession(document: controller);
      addTearDown(session.dispose);
      await mount(
        tester,
        JsonTree.controlled(document: controller, session: session),
      );
      final summary = <String, Object?>{};

      var watch = Stopwatch()..start();
      session.expandAll();
      await pumpFrame(tester);
      watch.stop();
      summary['expandAllUs'] = watch.elapsedMicroseconds;
      summary['expandedRows'] = session.visibleNodes.length;

      final leaf = session.document.nodeAtPath([1000, 'payload', 'value'])!;
      watch = Stopwatch()..start();
      controller.setValue(leaf.id, -1);
      await pumpFrame(tester);
      watch.stop();
      summary['scalarEditOneSessionUs'] = watch.elapsedMicroseconds;
      summary['visibilityRecomputations'] =
          session.engine.visibilityRecomputations;

      watch = Stopwatch()..start();
      session.search('Item #1999');
      await pumpFrame(tester);
      watch.stop();
      summary['searchUs'] = watch.elapsedMicroseconds;
      summary['searchMatches'] = session.visibleMatchCount;
      session.clearSearch();
      await pumpFrame(tester);

      final items = session.document.root!;
      session.setExpanded(items, false);
      await pumpFrame(tester);
      watch = Stopwatch()..start();
      session.filterToMatches = true; // forces a full traversal
      watch.stop();
      summary['collapsedFullTraversalUs'] = watch.elapsedMicroseconds;
      summary['collapsedTraversalVisits'] = session.engine.lastTraversalVisits;
      summary['documentNodes'] = session.document.length;

      record('treeOperations', summary);
      expect(tester.takeException(), isNull);
    },
  );

  profileTest(
    'tree',
    'scalar edits with zero, one and two sessions, then chunking',
    () {
      final fixture = JsonDocument.fromValue(data(10000));
      final target = fixture.nodeAtPath([5000, 'payload', 'value'])!;
      final summary = <String, Object?>{};
      for (var count = 0; count <= 2; count++) {
        final doc = JsonDocumentController()..setDocument(fixture);
        final sessions = List.generate(
          count,
          (_) => JsonTreeSession(document: doc),
        );
        try {
          final samples = <int>[];
          for (var edit = 0; edit <= 10; edit++) {
            final watch = Stopwatch()..start();
            final result = doc.setValue(target.id, -edit - 1);
            watch.stop();
            expect(result.applied, isTrue);
            if (edit > 0) samples.add(watch.elapsedMicroseconds);
            for (final session in sessions) {
              expect(session.document.nodeById(target.id)!.value, -edit - 1);
            }
          }
          summary['sessions$count'] = stats(samples);
        } finally {
          for (final session in sessions) {
            session.dispose();
          }
          doc.dispose();
        }
      }
      final doc = JsonDocumentController()..setDocument(fixture);
      final chunked = JsonTreeSession(document: doc, chunkSize: 100);
      addTearDown(doc.dispose);
      addTearDown(chunked.dispose);
      final watch = Stopwatch()..start();
      chunked.setExpanded(fixture.root!, true);
      watch.stop();
      expect(
        chunked.visibleNodes.where((row) => row.isRangeChunk),
        hasLength(100),
      );
      summary['chunkExpandUs'] = watch.elapsedMicroseconds;
      record('treeSessionCosts', summary);
    },
  );

  profileWidgets(
    'modes',
    'pending Code draft survives a round trip through Tree and Table',
    (tester) async {
      final doc = JsonDocumentController()..loadValue(data(10));
      final editor = JsonEditorController(
        document: doc,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(doc.dispose);
      addTearDown(editor.dispose);
      await mount(
        tester,
        JsonEditor.controlled(controller: editor, readOnly: false),
      );
      final field = find.byKey(const ValueKey('jsonCodeField'));
      final window = tester.widget<TextField>(field).controller!;
      final draft = window.text.replaceFirst('Item #0', 'pending');
      window.text = draft;
      await pumpFrame(tester);
      final times = <String, int>{};
      for (final mode in [
        JsonEditorMode.tree,
        JsonEditorMode.table,
        JsonEditorMode.code,
      ]) {
        final watch = Stopwatch()..start();
        final accepted = editor.requestMode(mode);
        await pumpFrame(tester);
        times[mode.name] = watch.elapsedMicroseconds;
        expect(accepted, isTrue);
        expect(editor.hasPendingCodeDraft, isTrue);
        expect(editor.codeSession.draft!.text, draft);
      }
      expect(tester.widget<TextField>(field).controller!.text, draft);
      expect(doc.document.nodeAtPath([0, 'label'])!.value, 'Item #0');
      record('pendingDraftSwitchUs', times);
    },
  );

  profileWidgets(
    'table-wide',
    'wide sparse Table scroll across capped columns',
    (tester) async {
      final rows = List.generate(
        1000,
        (row) => {
          for (var col = 0; col < 48; col++)
            if ((row + col) % 3 != 0) 'k$col': 'cell $row $col',
        },
      );
      final summary = <String, Object?>{};
      for (final cap in [4, 24]) {
        await mount(
          tester,
          JsonTable(
            data: rows,
            options: JsonTableOptions(maxColumns: cap),
          ),
        );
        await pumpFrame(tester);
        final position = panePosition(tester, JsonTable);
        final samples = <int>[];
        for (var step = 1; step <= 20; step++) {
          final watch = Stopwatch()..start();
          position.jumpTo(position.maxScrollExtent * step / 20);
          await pumpFrame(tester);
          samples.add(watch.elapsedMicroseconds);
        }
        summary['columns$cap'] = stats(samples);
        await mount(tester, const SizedBox.shrink());
      }
      record('wideTableJumps', summary);
    },
  );

  profileTest(
    'code-large',
    'typing history retention: 200 edits on a ~1 MB draft',
    () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      final buffer = StringBuffer('{"rows":[');
      for (var i = 0; i < 60000; i++) {
        if (i > 0) buffer.write(',');
        buffer.write('{"i":$i,"s":"value $i"}');
      }
      buffer.write(']}');
      var value = TextEditingValue(
        text: buffer.toString(),
        selection: const TextSelection.collapsed(offset: 0),
      );
      final rssBefore = ProcessInfo.currentRss;
      for (var i = 0; i < 200; i++) {
        final offset = 12 + i;
        final next = TextEditingValue(
          text: value.text.replaceRange(offset, offset, 'x'),
          selection: TextSelection.collapsed(offset: offset + 1),
        );
        session.recordTypingUndo(value, next);
        value = next;
      }
      final rssAfter = ProcessInfo.currentRss;
      record('typingHistory', {
        'draftChars': value.text.length,
        'retainedTypingChars': session.typingHistoryRetainedChars,
        'fullSnapshotCharsIfCopied': value.text.length * 200,
        // RSS is diagnostic: no forced GC exists here, so this is not a heap
        // measurement.
        'rssDeltaBytes': rssAfter - rssBefore,
        'rssNote': 'diagnostic RSS; no forced GC',
      });
      expect(session.typingHistoryRetainedChars, lessThan(10000));
    },
  );

  profileTest(
    'fixtures',
    'fixtures: larger, long line, wide, deep, nested',
    () {
      final summary = <String, Object?>{};
      void measure(String name, Object? input, {bool nested = false}) {
        final watch = Stopwatch()..start();
        final document = JsonDocument.fromValue(
          input,
          parseNestedJsonStrings: nested,
        );
        watch.stop();
        summary[name] = {
          'nodes': document.length,
          'depth': document.depth,
          'parseUs': watch.elapsedMicroseconds,
        };
      }

      measure('records1k', data(1000));
      measure('records10k', data(10000));
      measure('records50k', data(50000));
      measure('singleLongLine', [for (var i = 0; i < 50000; i++) 'value-$i']);
      final wide = <String, Object?>{
        for (var i = 0; i < 20000; i++) 'key$i': i,
      };
      measure('wideSparse20k', wide);
      Object? deep = 1;
      for (var i = 0; i < 200; i++) {
        deep = {'n': deep};
      }
      measure('deep200', deep);
      measure('nestedString', {'s': '{"x":[1,2,{"y":"z"}]}'}, nested: true);
      record('fixtures', summary);
    },
  );

  profileWidgets('code-long', 'code long single line mounts and scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()
      ..load(jsonEncode('${'abc' * 80000}END'));
    addTearDown(controller.dispose);
    final watch = Stopwatch()..start();
    await mount(
      tester,
      JsonCode.controlled(document: controller, readOnly: true),
    );
    watch.stop();
    final position = panePosition(
      tester,
      JsonCode,
      direction: AxisDirection.right,
    );
    expect(position.maxScrollExtent, greaterThan(100000));
    expect(controller.document.encode(), isNot(contains('\n')));
    final scrollSamples = <int>[];
    for (var i = 1; i <= 10; i++) {
      final sample = Stopwatch()..start();
      position.jumpTo(position.maxScrollExtent * i / 10);
      await pumpFrame(tester);
      sample.stop();
      scrollSamples.add(sample.elapsedMicroseconds);
    }
    expect(position.pixels, position.maxScrollExtent);
    expect(find.textContaining('END', findRichText: true), findsWidgets);
    record('codeLongLine', {
      'mountUs': watch.elapsedMicroseconds,
      'scroll': stats(scrollSamples),
      'jsonChars': controller.document.encode().length,
    });
    expect(tester.takeException(), isNull);
  });

  tearDownAll(() => binding.reportData = results);
}
