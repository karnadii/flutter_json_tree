import 'dart:io';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Profile-mode scroll benchmark for Tree, Code, and Table in view and edit
/// mode, plus a plain ListView floor. Run with:
///
/// ```sh
/// flutter drive --profile -d macos \
///   --driver=test_driver/perf_driver.dart \
///   --target=integration_test/scroll_perf_test.dart
/// ```
///
/// Frames are pumped directly (benchmark frame policy), so results do not
/// depend on the window being visible.
///
/// Schema v2: every scenario reports, separately for the steady 240 × 50 px
/// steps and the 20 long jumps across the extent, the synchronous work inside
/// `jumpTo`, the following `pumpBenchmark`, and their total, each with
/// avg/p50/p90/max and counts above 8.33 / 16.67 ms. It also records how many
/// jumps actually changed the offset, the first settled frame after the 120 ms
/// Code rebase delay, engine raster samples (counted separately from UI
/// samples), and whether focused Code really has focus and a mounted field.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmark;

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
    'textScale': WidgetsBinding.instance.platformDispatcher.textScaleFactor,
    'timestamp': DateTime.now().toIso8601String(),
  };

  Map<String, Object?> stats(List<int> us) {
    if (us.isEmpty) {
      return {'samples': 0, 'avg': null, 'p50': null, 'p90': null, 'max': null};
    }
    final sorted = [...us]..sort();
    final avg = us.reduce((a, b) => a + b) / us.length / 1000;
    double pct(double p) =>
        sorted[(sorted.length * p).floor().clamp(0, sorted.length - 1)] / 1000;
    int over(double ms) => us.where((v) => v / 1000 > ms).length;
    return {
      'samples': us.length,
      'rawUs': List<int>.of(us),
      'avg': double.parse(avg.toStringAsFixed(2)),
      'p50': double.parse(pct(0.5).toStringAsFixed(2)),
      'p90': double.parse(pct(0.9).toStringAsFixed(2)),
      'max': double.parse((sorted.last / 1000).toStringAsFixed(2)),
      'over8_33': over(8.33),
      'over16_67': over(16.67),
    };
  }

  /// Resolves the pane's own vertical viewport.
  ///
  /// Chooses among the pane's descendants (never a global scrollable) the
  /// vertical scrollable with the greatest extent, and verifies its axis and
  /// that it can actually scroll.
  ScrollPosition panePosition(WidgetTester tester, Finder pane) {
    final candidates = find.descendant(
      of: pane,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    expect(candidates, findsWidgets, reason: 'pane has a vertical scrollable');
    ScrollPosition? best;
    for (var i = 0; i < candidates.evaluate().length; i++) {
      final position = tester.state<ScrollableState>(candidates.at(i)).position;
      if (best == null || position.maxScrollExtent > best.maxScrollExtent) {
        best = position;
      }
    }
    expect(best, isNotNull);
    expect(best!.axis, Axis.vertical);
    expect(best.maxScrollExtent, greaterThan(0));
    return best;
  }

  var clock = const Duration(seconds: 1);

  Future<void> scroll(
    WidgetTester tester,
    String name,
    Finder pane, {
    bool expectFocus = false,
  }) async {
    // Warm up without sampling: mount, layout, and first paint.
    for (var i = 0; i < 3; i++) {
      clock += const Duration(milliseconds: 16);
      await tester.pumpBenchmark(clock);
    }
    final position = panePosition(tester, pane);

    if (expectFocus) {
      final field = find.descendant(
        of: pane,
        matching: find.byKey(const ValueKey('jsonCodeField')),
      );
      expect(field, findsOneWidget, reason: 'focused Code mounts its field');
      final editable = find.descendant(
        of: field,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editable).focusNode.hasFocus,
        isTrue,
        reason: 'focused Code really has focus',
      );
    }

    final raster = <int>[];
    final rasterSpans = <int>[];
    void onTimings(List<FrameTiming> timings) {
      for (final t in timings) {
        raster.add(t.rasterDuration.inMicroseconds);
        rasterSpans.add(t.totalSpan.inMicroseconds);
      }
    }

    SchedulerBinding.instance.addTimingsCallback(onTimings);
    // Monotonic benchmark clock: only ever moves forward, including warm-up.
    final sync = <int>[];
    final pump = <int>[];
    final total = <int>[];
    var offsetChanges = 0;

    Future<void> frame(double offset) async {
      final clamped = offset.clamp(0.0, position.maxScrollExtent).toDouble();
      final before = position.pixels;
      final syncWatch = Stopwatch()..start();
      position.jumpTo(clamped);
      syncWatch.stop();
      if (position.pixels != before) offsetChanges++;
      clock += const Duration(milliseconds: 16);
      final pumpWatch = Stopwatch()..start();
      await tester.pumpBenchmark(clock);
      pumpWatch.stop();
      sync.add(syncWatch.elapsedMicroseconds);
      pump.add(pumpWatch.elapsedMicroseconds);
      total.add(syncWatch.elapsedMicroseconds + pumpWatch.elapsedMicroseconds);
    }

    // Steady scroll: 50 px per frame (3,000 px/s at 60 Hz), 240 frames.
    for (var i = 1; i <= 240; i++) {
      await frame(i * 50.0);
    }
    final steady = {
      'steps': 240,
      'offsetChanges': offsetChanges,
      'sync': stats(sync),
      'pump': stats(pump),
      'total': stats(total),
    };

    // Long jumps across the whole document.
    sync.clear();
    pump.clear();
    total.clear();
    offsetChanges = 0;
    for (var i = 1; i <= 20; i++) {
      await frame(position.maxScrollExtent * i / 20);
    }
    final jumps = {
      'steps': 20,
      'offsetChanges': offsetChanges,
      'sync': stats(sync),
      'pump': stats(pump),
      'total': stats(total),
    };

    // First settled frame after the 120 ms Code rebase delay.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final settledWatch = Stopwatch()..start();
    clock += const Duration(milliseconds: 16);
    await tester.pumpBenchmark(clock);
    settledWatch.stop();

    // Let the engine deliver the remaining frame timings.
    await Future<void>.delayed(const Duration(seconds: 2));
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    final summary = <String, Object?>{
      'schema': 2,
      'records': 10000,
      'focused': expectFocus,
      'viewportExtent': position.viewportDimension,
      'maxScrollExtent': position.maxScrollExtent,
      'steady': steady,
      'jumps': jumps,
      'settledFrameUs': settledWatch.elapsedMicroseconds,
      'raster': stats(raster),
      'rasterSpan': stats(rasterSpans),
    };
    debugPrint(
      'PERF $name steady p90=${(steady['total'] as Map)['p90']} ms '
      'jump p90=${(jumps['total'] as Map)['p90']} ms',
    );
    results[name] = summary;
  }

  final source = data(10000);
  testWidgets('floor: plain ListView of Text', (tester) async {
    binding.attachRootWidget(
      binding.wrapWithDefaultView(
        app(
          ListView.builder(
            itemExtent: 22,
            itemCount: 70000,
            itemBuilder: (context, i) => Text('"label": "Item #$i",'),
          ),
        ),
      ),
    );
    await scroll(tester, 'floor_listview', find.byType(ListView));
  });
  for (final readOnly in [true, false]) {
    final mode = readOnly ? 'view' : 'edit';
    testWidgets('tree $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonTree(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'tree_$mode', find.byType(JsonTree));
    });
    testWidgets('code $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonCode(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'code_$mode', find.byType(JsonCode));
    });
    testWidgets('table $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonTable(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'table_$mode', find.byType(JsonTable));
    });
  }

  testWidgets('code edit focused', (tester) async {
    binding.attachRootWidget(
      binding.wrapWithDefaultView(
        app(JsonCode(data: source, readOnly: false, autofocus: true)),
      ),
    );
    await scroll(
      tester,
      'code_edit_focused',
      find.byType(JsonCode),
      expectFocus: true,
    );
  });

  tearDownAll(() => binding.reportData = results);
}
