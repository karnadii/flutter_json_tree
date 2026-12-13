// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_web_context_menu.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

Widget _tree({bool enableContextMenu = true}) {
  return SizedBox(
    width: 400,
    height: 300,
    child: JsonTree(
      data: const {'a': 1},
      options: JsonTreeOptions(enableContextMenu: enableContextMenu),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => JsonTreeWebContextMenuSuppressor.resetForTesting());
  tearDown(() => JsonTreeWebContextMenuSuppressor.resetForTesting());

  test('suppressor ref-counts acquire/release', () {
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);
    JsonTreeWebContextMenuSuppressor.acquire();
    JsonTreeWebContextMenuSuppressor.acquire();
    expect(JsonTreeWebContextMenuSuppressor.debugRefCount, 2);
    JsonTreeWebContextMenuSuppressor.release();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isTrue);
    JsonTreeWebContextMenuSuppressor.release();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);
    // Extra releases are harmless.
    JsonTreeWebContextMenuSuppressor.release();
    expect(JsonTreeWebContextMenuSuppressor.debugRefCount, 0);
  });

  testWidgets('hovering the tree suppresses, leaving restores', (tester) async {
    await tester.pumpWidget(_wrap(_tree()));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: const Offset(600, 500));
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);

    await gesture.moveTo(const Offset(100, 100));
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isTrue);

    await gesture.moveTo(const Offset(600, 500));
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);

    await gesture.removePointer();
  });

  testWidgets('no suppression when context menus are disabled', (tester) async {
    await tester.pumpWidget(_wrap(_tree(enableContextMenu: false)));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: const Offset(100, 100));
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);
    await gesture.removePointer();
  });

  testWidgets('disposing while hovered releases the suppression', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_tree()));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: const Offset(100, 100));
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(JsonTreeWebContextMenuSuppressor.isActive, isFalse);
    await gesture.removePointer();
  });
}
