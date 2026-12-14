import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Profile-mode scroll benchmark for Tree, Code, and Table in view and
/// edit mode. Run with:
///
/// ```sh
/// flutter drive --profile -d macos \
///   --driver=test_driver/perf_driver.dart \
///   --target=integration_test/scroll_perf_test.dart
/// ```
///
/// Frames are pumped directly (benchmark frame policy), so results do not
/// depend on the window being visible. Each scenario reports the average
/// and worst UI-thread frame time (build + layout + paint, measured around
/// `pump`) and the engine's raster time from [FrameTiming].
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

  String stats(List<int> us) {
    if (us.isEmpty) return 'n/a';
    final sorted = [...us]..sort();
    final avg = us.reduce((a, b) => a + b) / us.length / 1000;
    final p90 = sorted[(sorted.length * 0.9).floor()] / 1000;
    final worst = sorted.last / 1000;
    return 'avg=${avg.toStringAsFixed(2)} p90=${p90.toStringAsFixed(2)} '
        'max=${worst.toStringAsFixed(2)}';
  }

  Future<void> scroll(WidgetTester tester, String name) async {
    for (var i = 0; i < 3; i++) {
      await tester.pumpBenchmark(Duration(milliseconds: 16 * i));
    }
    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    final position = tester.state<ScrollableState>(scrollable.first).position;
    final end = position.maxScrollExtent;
    final ui = <int>[];
    final raster = <int>[];
    void onTimings(List<FrameTiming> timings) {
      for (final t in timings) {
        raster.add(t.rasterDuration.inMicroseconds);
      }
    }

    SchedulerBinding.instance.addTimingsCallback(onTimings);
    var clock = const Duration(seconds: 1);
    Future<void> frame(double offset) async {
      position.jumpTo(offset.clamp(0, end));
      clock += const Duration(milliseconds: 16);
      final watch = Stopwatch()..start();
      await tester.pumpBenchmark(clock);
      ui.add(watch.elapsedMicroseconds);
    }

    // Steady scroll: 50 px per frame (3,000 px/s at 60 Hz), 240 frames.
    for (var i = 1; i <= 240; i++) {
      await frame(i * 50.0);
    }
    // Long jumps across the whole document.
    for (var i = 1; i <= 20; i++) {
      await frame(end * i / 20);
    }
    // Let the engine deliver the remaining frame timings.
    await Future<void>.delayed(const Duration(seconds: 2));
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    final line =
        '$name ui[${stats(ui)}] raster[${stats(raster)}] '
        'frames=${ui.length} rasterFrames=${raster.length}';
    debugPrint('PERF $line');
    results[name] = line;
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
    await scroll(tester, 'floor_listview');
  });
  for (final readOnly in [true, false]) {
    final mode = readOnly ? 'view' : 'edit';
    testWidgets('tree $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonTree(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'tree_$mode');
    });
    testWidgets('code $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonCode(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'code_$mode');
    });
    testWidgets('table $mode', (tester) async {
      binding.attachRootWidget(
        binding.wrapWithDefaultView(
          app(JsonTable(data: source, readOnly: readOnly)),
        ),
      );
      await scroll(tester, 'table_$mode');
    });
  }

  testWidgets('code edit focused', (tester) async {
    binding.attachRootWidget(
      binding.wrapWithDefaultView(
        app(JsonCode(data: source, readOnly: false, autofocus: true)),
      ),
    );
    await scroll(tester, 'code_edit_focused');
  });

  tearDownAll(() => binding.reportData = results);
}
