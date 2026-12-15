import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/painters/indent_guide_painter.dart';
import 'package:flutter_json_tree/src/painters/selection_highlight_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  double width = 800,
  double height = 600,
}) => MaterialApp(
  home: Directionality(
    textDirection: direction,
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, height: height, child: child),
      ),
    ),
  ),
);

void _mockClipboard(List<String> writes) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      writes.add(call.arguments['text'] as String);
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
}

/// Finds the global center of the first occurrence of [substring] inside the
/// `RichText` rendered by [rowFinder].
Offset _globalCenterOfToken(
  WidgetTester tester,
  Finder rowFinder,
  String substring,
) {
  final richTextFinder = find.descendant(
    of: rowFinder,
    matching: find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(substring),
    ),
  );
  expect(richTextFinder, findsWidgets, reason: 'Missing "$substring" in row');
  final element = tester.element(richTextFinder.first);
  final paragraph = element.renderObject! as RenderParagraph;
  final plain = paragraph.text.toPlainText();
  final index = plain.indexOf(substring);
  expect(
    index,
    greaterThanOrEqualTo(0),
    reason: 'Missing "$substring" in "$plain"',
  );
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: index, extentOffset: index + substring.length),
  );
  expect(boxes, isNotEmpty);
  final localCenter = boxes.first.toRect().center;
  return paragraph.localToGlobal(localCenter);
}

Offset _globalTrailingWhitespace(WidgetTester tester, Finder rowFinder) {
  final rect = tester.getRect(rowFinder);
  return Offset(rect.right - 24, rect.center.dy);
}

Future<void> _rightClick(WidgetTester tester, Offset position) async {
  await tester.tapAt(
    position,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryButton,
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sample = <String, Object?>{
    'name': 'Alice',
    'user': <String, Object?>{'role': 'admin'},
    'tags': <String>['a', 'b'],
  };

  group('target-specific context menus', () {
    testWidgets(
      'edit mode shows distinct menus for key, value, object, array, and row',
      (tester) async {
        final clipboard = <String>[];
        _mockClipboard(clipboard);
        final doc = JsonDocumentController()..loadValue(sample);
        final session = JsonTreeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: doc,
              session: session,
              readOnly: false,
              options: const JsonTreeOptions(enableSelection: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final nameNode = doc.document.nodes.firstWhere((n) => n.key == 'name');
        final nameRow = find.byKey(ValueKey(nameNode.id));

        // 1. Key target
        await _rightClick(
          tester,
          _globalCenterOfToken(tester, nameRow, 'name'),
        );
        expect(find.text('Edit key'), findsOneWidget);
        expect(find.text('Copy key'), findsOneWidget);
        expect(find.text('Edit value'), findsNothing);
        await tester.tap(find.text('Copy key'));
        await tester.pumpAndSettle();
        expect(clipboard, ['name']);

        // 2. Value target
        await _rightClick(
          tester,
          _globalCenterOfToken(tester, nameRow, '"Alice"'),
        );
        expect(find.text('Edit value'), findsOneWidget);
        expect(find.text('Show full value'), findsOneWidget);
        expect(find.text('Edit key'), findsNothing);
        expect(find.text('Copy key'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        // 3. Object target (brace)
        final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
        final userRow = find.byKey(ValueKey(userNode.id));
        await _rightClick(tester, _globalCenterOfToken(tester, userRow, '{'));
        expect(find.text('Insert property'), findsOneWidget);
        expect(find.text('Insert item'), findsNothing);
        expect(find.text('Copy JSON'), findsOneWidget);
        expect(find.text('Expand subtree'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        // 4. Array target (bracket)
        final tagsNode = doc.document.nodes.firstWhere((n) => n.key == 'tags');
        final tagsRow = find.byKey(ValueKey(tagsNode.id));
        await _rightClick(tester, _globalCenterOfToken(tester, tagsRow, '['));
        expect(find.text('Insert item'), findsOneWidget);
        expect(find.text('Insert property'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        // 5. Row target (trailing whitespace)
        await _rightClick(tester, _globalTrailingWhitespace(tester, nameRow));
        expect(find.text('Edit key'), findsOneWidget);
        expect(find.text('Edit value'), findsOneWidget);
        expect(find.text('Collapse all'), findsOneWidget);
      },
    );

    testWidgets('view mode shows target-specific viewer menus', (tester) async {
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final doc = JsonDocumentController()..loadValue(sample);
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(JsonTree.controlled(document: doc, session: session)),
      );
      await tester.pumpAndSettle();

      final nameNode = doc.document.nodes.firstWhere((n) => n.key == 'name');
      final nameRow = find.byKey(ValueKey(nameNode.id));

      await _rightClick(tester, _globalCenterOfToken(tester, nameRow, 'name'));
      expect(find.text('Copy key'), findsOneWidget);
      expect(find.text('Copy JSON Path'), findsOneWidget);
      expect(find.text('Edit key'), findsNothing);
      expect(find.text('Copy Value'), findsNothing);
      await tester.tap(find.text('Copy key'));
      await tester.pumpAndSettle();
      expect(clipboard, ['name']);

      await _rightClick(
        tester,
        _globalCenterOfToken(tester, nameRow, '"Alice"'),
      );
      expect(find.text('Copy Value'), findsOneWidget);
      expect(find.text('Show full value'), findsOneWidget);
      expect(find.text('Copy key'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
      final userRow = find.byKey(ValueKey(userNode.id));
      await _rightClick(tester, _globalCenterOfToken(tester, userRow, '{'));
      expect(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Copy JSON'),
        ),
        findsOneWidget,
      );
      expect(find.text('Expand subtree'), findsOneWidget);
      expect(find.text('Insert property'), findsNothing);
    });

    testWidgets('closing bracket right-click resolves to owning collection', (
      tester,
    ) async {
      final doc = JsonDocumentController()..loadValue(sample);
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      JsonTreeContextMenuTarget? seenTarget;
      JsonNode? seenNode;

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: JsonTreeOptions(
              contextMenuBuilder: (context, node, data, defaults) {
                seenTarget = data.contextMenuTarget;
                seenNode = node;
                return defaults;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
      final closingNode = doc.document.nodes[userNode.subtreeEndIndex];
      final closingRow = find.byKey(ValueKey(closingNode.id));

      await _rightClick(tester, _globalCenterOfToken(tester, closingRow, '}'));
      expect(seenTarget, JsonTreeContextMenuTarget.object);
      expect(seenNode?.id, userNode.id);
      expect(find.text('Insert property'), findsOneWidget);
    });

    testWidgets('multi-selection falls back to batch row menu', (tester) async {
      final doc = JsonDocumentController()..loadValue(sample);
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nameNode = doc.document.nodes.firstWhere((n) => n.key == 'name');
      final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
      session.toggleSelected(nameNode);
      session.toggleSelected(userNode);
      await tester.pumpAndSettle();

      final nameRow = find.byKey(ValueKey(nameNode.id));
      await _rightClick(tester, _globalCenterOfToken(tester, nameRow, 'name'));
      expect(find.text('Duplicate 2'), findsOneWidget);
      expect(find.text('Remove 2'), findsOneWidget);
      expect(find.text('Edit key'), findsNothing);
    });
  });

  group('hover scope & persistent context menu ring', () {
    testWidgets(
      'hovering object brace highlights subtree scope and active indent guide, while hovering its key does not',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(sample);
        final session = JsonTreeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(JsonTree.controlled(document: doc, session: session)),
        );
        await tester.pumpAndSettle();

        final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
        final roleNode = doc.document.nodes.firstWhere((n) => n.key == 'role');
        final userRow = find.byKey(ValueKey(userNode.id));
        final roleRow = find.byKey(ValueKey(roleNode.id));

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: Offset.zero);
        await tester.pump();

        // Hover over `{` of "user" -> activates subtree scope for userNode.
        await gesture.moveTo(_globalCenterOfToken(tester, userRow, '{'));
        await tester.pump();

        final roleGuides = tester
            .widgetList<CustomPaint>(
              find.descendant(of: roleRow, matching: find.byType(CustomPaint)),
            )
            .map((cp) => cp.painter)
            .whereType<IndentGuidePainter>()
            .toList();
        expect(roleGuides, isNotEmpty);
        expect(roleGuides.first.activeGuideDepth, userNode.depth);
        expect(roleGuides.first.activeGuideColor, isNotNull);

        // Move onto `"user"` key -> clears subtree scope.
        await gesture.moveTo(_globalCenterOfToken(tester, userRow, 'user'));
        await tester.pump();

        final roleGuidesAfterKey = tester
            .widgetList<CustomPaint>(
              find.descendant(of: roleRow, matching: find.byType(CustomPaint)),
            )
            .map((cp) => cp.painter)
            .whereType<IndentGuidePainter>()
            .toList();
        expect(roleGuidesAfterKey.first.activeGuideDepth, isNull);
      },
    );

    testWidgets(
      'persistent context menu ring highlights subtree for object target and clears on Escape',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(sample);
        final session = JsonTreeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
        final roleNode = doc.document.nodes.firstWhere((n) => n.key == 'role');
        final userRow = find.byKey(ValueKey(userNode.id));
        final roleRow = find.byKey(ValueKey(roleNode.id));

        await _rightClick(tester, _globalCenterOfToken(tester, userRow, '{'));

        final roleSelectionPainters = tester
            .widgetList<CustomPaint>(
              find.descendant(of: roleRow, matching: find.byType(CustomPaint)),
            )
            .map((cp) => cp.painter)
            .whereType<SelectionHighlightPainter>()
            .where((p) => p.showBorder)
            .toList();
        expect(roleSelectionPainters, hasLength(1));
        expect(roleSelectionPainters.single.startInset, greaterThan(1.0));

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        final rolePaintersAfter = tester
            .widgetList<CustomPaint>(
              find.descendant(of: roleRow, matching: find.byType(CustomPaint)),
            )
            .map((cp) => cp.painter)
            .whereType<SelectionHighlightPainter>()
            .where((p) => p.showBorder)
            .toList();
        expect(rolePaintersAfter, isEmpty);
      },
    );

    testWidgets(
      'collapsed collection context menu ring closes bottom border without merging',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(sample);
        final session = JsonTreeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final userNode = doc.document.nodes.firstWhere((n) => n.key == 'user');
        session.setExpanded(userNode, false);
        await tester.pumpAndSettle();

        final userRow = find.byKey(ValueKey(userNode.id));
        await _rightClick(
          tester,
          _globalCenterOfToken(tester, userRow, '{ 1 property }'),
        );

        final borderPainters = tester
            .widgetList<CustomPaint>(
              find.descendant(of: userRow, matching: find.byType(CustomPaint)),
            )
            .map((cp) => cp.painter)
            .whereType<SelectionHighlightPainter>()
            .where((p) => p.showBorder)
            .toList();
        expect(borderPainters, hasLength(1));
        expect(borderPainters.single.mergeTop, isFalse);
        expect(borderPainters.single.mergeBottom, isFalse);
      },
    );

    testWidgets('RTL hit-testing resolves key and value targets accurately', (
      tester,
    ) async {
      final doc = JsonDocumentController()..loadValue(sample);
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      JsonTreeContextMenuTarget? seenTarget;
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: JsonTreeOptions(
              contextMenuBuilder: (context, node, data, defaults) {
                seenTarget = data.contextMenuTarget;
                return defaults;
              },
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();

      final nameNode = doc.document.nodes.firstWhere((n) => n.key == 'name');
      final nameRow = find.byKey(ValueKey(nameNode.id));

      await _rightClick(tester, _globalCenterOfToken(tester, nameRow, 'name'));
      expect(seenTarget, JsonTreeContextMenuTarget.key);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await _rightClick(
        tester,
        _globalCenterOfToken(tester, nameRow, '"Alice"'),
      );
      expect(seenTarget, JsonTreeContextMenuTarget.value);
    });
  });
}
