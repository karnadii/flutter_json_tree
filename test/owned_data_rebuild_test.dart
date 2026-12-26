import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A parent that rebuilds [builder] on demand.
class _Parent extends StatefulWidget {
  const _Parent({super.key, required this.builder});

  final Widget Function(_ParentState state) builder;

  @override
  State<_Parent> createState() => _ParentState();
}

class _ParentState extends State<_Parent> {
  Object? data;
  Object? schema;
  JsonDocument? document;
  int changes = 0;

  void rebuild([VoidCallback? change]) => setState(change ?? () {});

  void onChanged(JsonDocumentChange change) {
    document = change.document;
    changes++;
  }

  @override
  Widget build(BuildContext context) => widget.builder(this);
}

final _parent = GlobalKey<_ParentState>();

Future<void> _pump(
  WidgetTester tester,
  Widget Function(_ParentState state) builder, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 900,
          height: 600,
          child: _Parent(key: _parent, builder: builder),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

/// Pumps while background parsing runs, until [finder] shows.
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump();
  }
}

Future<void> _rebuild(WidgetTester tester, [VoidCallback? change]) async {
  _parent.currentState!.rebuild(change);
  await tester.pumpAndSettle();
}

/// Edits the first Tree value from `Ada` to [text].
Future<void> _editName(WidgetTester tester, String text) async {
  final row = tester.getRect(find.textContaining('Ada', findRichText: true));
  final value = row.centerRight - const Offset(12, 0);
  await tester.tapAt(value, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tapAt(value, kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(EditableText).last, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
  expect(find.textContaining('Ada', findRichText: true), findsNothing);
}

void main() {
  testWidgets('rebuilding with an equal data literal keeps edits and undo', (
    tester,
  ) async {
    await _pump(
      tester,
      (state) => JsonTree(
        // A new, equal map on every build.
        data: {
          'name': 'Ada',
          'tags': [1, 2],
        },
        schema: {'type': 'object'},
        readOnly: false,
        onChanged: state.onChanged,
      ),
    );
    await _editName(tester, 'Grace');
    await _rebuild(tester);
    expect(find.textContaining('Grace', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ada', findRichText: true), findsOneWidget);
  });

  for (final isolate in [false, true]) {
    testWidgets(
      'feeding the edited document back keeps undo (isolate: $isolate)',
      (tester) => tester.runAsync(() async {
        final ada = find.textContaining('Ada', findRichText: true);
        final grace = find.textContaining('Grace', findRichText: true);
        await _pump(
          tester,
          (state) => JsonTree.source(
            source: state.document?.encode() ?? '{"name":"Ada"}',
            readOnly: false,
            parseInIsolate: isolate,
            onChanged: state.onChanged,
          ),
          settle: false,
        );
        await _pumpUntil(tester, ada);
        await _editName(tester, 'Grace');
        _parent.currentState!.rebuild();
        await tester.pump();
        await _pumpUntil(tester, grace);
        expect(grace, findsOneWidget);
        await tester.tap(find.byTooltip('Undo'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(ada, findsOneWidget);
        expect(_parent.currentState!.changes, 2);
      }),
    );
  }

  testWidgets('different data still reloads', (tester) async {
    await _pump(
      tester,
      (state) => JsonTree(
        data: state.data ?? {'name': 'Ada', 'n': 1},
        readOnly: false,
      ),
    );
    await _editName(tester, 'Grace');
    // The same entries in another order, and 1 against 1.0, are changes.
    await _rebuild(tester, () {
      _parent.currentState!.data = {'n': 1.0, 'name': 'Ada'};
    });
    expect(find.textContaining('Ada', findRichText: true), findsOneWidget);
    expect(find.textContaining('1.0', findRichText: true), findsOneWidget);
    await _rebuild(tester, () {
      _parent.currentState!.data = {'n': 2, 'name': 'Ada'};
    });
    expect(find.textContaining('2', findRichText: true), findsOneWidget);
  });

  testWidgets('an equal new schema neither reloads nor revalidates away', (
    tester,
  ) async {
    await _pump(
      tester,
      (state) => JsonTree(
        data: {'name': 'Ada'},
        schema: state.schema ?? {'type': 'object'},
        readOnly: false,
      ),
    );
    await _editName(tester, 'Grace');
    await _rebuild(tester, () {
      _parent.currentState!.schema = {'type': 'array'};
    });
    expect(find.textContaining('Grace', findRichText: true), findsOneWidget);
  });

  testWidgets('a cyclic value reloads instead of comparing forever', (
    tester,
  ) async {
    Map<String, Object?> cyclic() {
      final map = <String, Object?>{'name': 'Ada'};
      map['self'] = map;
      return map;
    }

    await _pump(
      tester,
      (_) => JsonTree(data: cyclic(), maxParseNodes: 1000, readOnly: false),
    );
    await _rebuild(tester);
    expect(find.textContaining('Ada', findRichText: true), findsOneWidget);
  });

  testWidgets('maxParseNodes also bounds later edits', (tester) async {
    var changes = 0;
    await _pump(
      tester,
      (_) => JsonCode(
        data: {'name': 'Ada'},
        maxParseNodes: 4,
        readOnly: false,
        onChanged: (_) => changes++,
      ),
    );
    Future<void> apply(String text) async {
      await tester.enterText(find.byType(EditableText).last, text);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    await apply('{"a":1,"b":2,"c":3}');
    expect(changes, 0);
    await apply('{"a":1,"b":2}');
    expect(changes, 1);
  });
}
