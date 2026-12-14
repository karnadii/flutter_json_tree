import 'package:flutter/rendering.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Records a timeline with per-widget build, layout, and paint events while
/// scrolling, for attributing frame cost. Run with
/// `--target=integration_test/scroll_profile_test.dart` and
/// `--driver=test_driver/profile_driver.dart`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmark;

  final source = List.generate(
    10000,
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

  Future<void> profile(WidgetTester tester, String name, Widget child) async {
    binding.attachRootWidget(binding.wrapWithDefaultView(app(child)));
    for (var i = 0; i < 3; i++) {
      await tester.pumpBenchmark(Duration(milliseconds: 16 * i));
    }
    final position = tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        )
        .position;
    var clock = const Duration(seconds: 1);
    debugProfileBuildsEnabled = true;
    debugProfileLayoutsEnabled = true;
    debugProfilePaintsEnabled = true;
    await binding.traceAction(() async {
      for (var i = 1; i <= 120; i++) {
        position.jumpTo(i * 50.0);
        clock += const Duration(milliseconds: 16);
        await tester.pumpBenchmark(clock);
      }
    }, reportKey: name);
    debugProfileBuildsEnabled = false;
    debugProfileLayoutsEnabled = false;
    debugProfilePaintsEnabled = false;
  }

  testWidgets('tree', (t) => profile(t, 'tree', JsonTree(data: source)));
  testWidgets('code', (t) => profile(t, 'code', JsonCode(data: source)));
  testWidgets('table', (t) => profile(t, 'table', JsonTable(data: source)));
  testWidgets(
    'table_edit',
    (t) => profile(t, 'table_edit', JsonTable(data: source, readOnly: false)),
  );
}
