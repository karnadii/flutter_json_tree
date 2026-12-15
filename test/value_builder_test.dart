import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

RichText _rowRichText(WidgetTester tester, String needle) {
  return tester
      .widgetList<RichText>(find.byType(RichText))
      .firstWhere((rich) => rich.text.toPlainText().contains(needle));
}

List<String> _highlightedTexts(InlineSpan root) {
  final hits = <String>[];
  root.visitChildren((span) {
    if (span is TextSpan &&
        span.text != null &&
        span.style?.backgroundColor != null) {
      hits.add(span.text!);
    }
    return true;
  });
  return hits;
}

void main() {
  group('valueBuilder', () {
    testWidgets('is called only for primitives and collapsed collections', (
      tester,
    ) async {
      final cyclic = <String, Object?>{'a': 1};
      cyclic['self'] = cyclic;
      final document = JsonDocumentController()..loadValue(cyclic);
      final controller = JsonTreeSession(document: document);
      controller.expandAll();
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final seen = <JsonNodeKind>[];
      String? collapsedDefaultText;
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(
              valueBuilder: (context, details) {
                seen.add(details.node.kind);
                if (details.node.depth == 0) {
                  collapsedDefaultText = details.defaultText;
                }
                return null;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(seen, [JsonNodeKind.number]);

      controller.setExpanded(controller.document.root!, false);
      await tester.pumpAndSettle();

      expect(seen.last, JsonNodeKind.object);
      expect(collapsedDefaultText, contains('properties'));
    });

    testWidgets('text, style, leading and trailing render', (tester) async {
      String? defaultText;
      bool? isExpanded;
      double? fontSize;
      double? rowHeight;
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'s': 'hello'},
            options: JsonTreeOptions(
              valueBuilder: (context, details) {
                defaultText = details.defaultText;
                isExpanded = details.isExpanded;
                fontSize = details.fontSize;
                rowHeight = details.rowHeight;
                return const JsonEditorValueDisplay(
                  text: 'CUSTOM',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                  leading: TextSpan(text: 'L'),
                  trailing: TextSpan(text: 'T'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(defaultText, '"hello"');
      expect(isExpanded, isFalse);
      expect(fontSize, greaterThan(0));
      expect(rowHeight, greaterThan(0));

      final rich = _rowRichText(tester, 'CUSTOM');
      expect(rich.text.toPlainText(), 's : LCUSTOMT');
      TextSpan? custom;
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'CUSTOM') custom = span;
        return true;
      });
      expect(custom?.style?.color, Colors.red);
      expect(custom?.style?.fontWeight, FontWeight.bold);
    });

    testWidgets('returning null keeps the default rendering', (tester) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'s': 'hello'},
            options: JsonTreeOptions(valueBuilder: (context, details) => null),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('"hello"'), findsOneWidget);
    });

    testWidgets('search highlighting applies to replacement text', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'n': 42});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(
              valueBuilder: (context, details) =>
                  const JsonEditorValueDisplay(text: 'alpha beta'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.search('beta');
      await tester.pumpAndSettle();

      expect(_highlightedTexts(_rowRichText(tester, 'alpha beta').text), [
        'beta',
      ]);
    });

    testWidgets('JsonTreeRowData.buildSpans honors the value display', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'k': 1},
            options: JsonTreeOptions(
              valueBuilder: (context, details) =>
                  const JsonEditorValueDisplay(text: 'VIA-DATA'),
              rowBuilder: (context, node, data) {
                if (node.isCollection) return null;
                return Text.rich(
                  TextSpan(children: data.buildSpans()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('VIA-DATA'), findsOneWidget);
    });

    testWidgets('link recognizer still applies to overridden URL text', (
      tester,
    ) async {
      String? tapped;
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'url': 'https://example.com'},
            options: JsonTreeOptions(
              onLinkTap: (url) => tapped = url,
              valueBuilder: (context, details) =>
                  const JsonEditorValueDisplay(text: 'CLICK'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap inside the short 'CLICK' span (after the 'url : ' key prefix)
      // instead of the center of the expanded row.
      final row = find.textContaining('CLICK');
      await tester.tapAt(
        tester.getTopLeft(row) + Offset(100, tester.getSize(row).height / 2),
      );
      await tester.pumpAndSettle();

      expect(tapped, 'https://example.com');
    });
  });
}
