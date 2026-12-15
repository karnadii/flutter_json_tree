import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/row_text_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _lri = '\u2068';
const _pdi = '\u2069';
const _fontSize = 14.0;

Widget _wrap(Widget child, {TextDirection direction = TextDirection.ltr}) {
  return MaterialApp(
    home: Scaffold(
      body: Directionality(textDirection: direction, child: child),
    ),
  );
}

JsonNode _nodeFor(Object? data, String? key) {
  final document = JsonDocument.fromValue(data);
  return document.nodes.firstWhere((node) => node.key == key);
}

/// Lays out row spans right-to-left and exposes visual box positions.
class _MeasuredRow {
  _MeasuredRow(List<InlineSpan> spans) {
    painter = TextPainter(
      text: TextSpan(
        children: spans,
        style: const TextStyle(fontSize: _fontSize),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    plain = painter.text!.toPlainText();
  }

  late final TextPainter painter;
  late final String plain;

  Rect range(int start, int end) {
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    );
    expect(
      boxes,
      isNotEmpty,
      reason: 'no boxes for [$start, $end) in "$plain"',
    );
    var rect = boxes.first.toRect();
    for (final box in boxes.skip(1)) {
      rect = rect.expandToInclude(box.toRect());
    }
    return rect;
  }

  Rect charAt(int index) => range(index, index + 1);

  int indexOf(String needle, [int from = 0]) {
    final index = plain.indexOf(needle, from);
    expect(index, isNot(-1), reason: 'missing "$needle" in "$plain"');
    return index;
  }

  /// Asserts every character in [start, end) advances left-to-right, i.e. the
  /// range is laid out as one LTR run in logical order.
  void expectLogicalOrder(int start, int end) {
    for (var i = start; i + 1 < end; i++) {
      expect(
        charAt(i).left,
        lessThanOrEqualTo(charAt(i + 1).left + 0.01),
        reason: 'character $i is not left of ${i + 1} in "$plain"',
      );
    }
  }
}

List<InlineSpan> _spans(
  Object? data,
  String? key, {
  bool quoteKeys = true,
  RegExp? search,
  InlineSpan? leadingValueSpan,
}) {
  return buildRowSpans(
    node: _nodeFor(data, key),
    style: const JsonEditorStyle(),
    format: JsonTreeFormat(quoteKeys: quoteKeys),
    strings: JsonEditorStrings.defaults,
    isExpanded: false,
    searchRegExp: search,
    matchColor: const Color(0x33000000),
    leadingValueSpan: leadingValueSpan,
    textDirection: TextDirection.rtl,
  );
}

void _expectKeyRightOfValue(_MeasuredRow row, String key, String value) {
  final keyRect = row.range(row.indexOf(key), row.indexOf(key) + key.length);
  final valueRect = row.range(
    row.indexOf(value),
    row.indexOf(value) + value.length,
  );
  expect(
    keyRect.left,
    greaterThanOrEqualTo(valueRect.right - 0.01),
    reason: 'key "$key" should be visually right of "$value" in RTL',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const longValue = 'Deep nesting stays responsive with flat-list rendering.';

  group('RTL token ordering', () {
    test('quoted key keeps both quotes and the value period in place', () {
      final row = _MeasuredRow(
        _spans({'message': longValue}, 'message', quoteKeys: true),
      );
      final keyStart = row.indexOf('"message"');
      final value = '"$longValue"';
      final valueStart = row.indexOf(value);

      expect(row.plain, contains('$_lri"message"$_pdi'));
      expect(row.plain, contains('$_lri$value$_pdi'));

      // Both quotes stay around the key, in visual LTR order.
      row.expectLogicalOrder(keyStart, keyStart + '"message"'.length);
      expect(
        row.charAt(keyStart).left,
        lessThan(row.charAt(keyStart + 1).left),
      );
      expect(
        row.charAt(keyStart + 8).left,
        greaterThan(row.charAt(keyStart + 7).left),
      );

      // The whole value stays in logical order, including its trailing period
      // immediately before the closing quote.
      row.expectLogicalOrder(valueStart, valueStart + value.length);
      final period = valueStart + value.length - 2;
      final renderingEnd = valueStart + value.indexOf('rendering') + 9;
      expect(
        row.charAt(period).left,
        greaterThanOrEqualTo(row.charAt(renderingEnd - 1).right - 0.01),
      );
      expect(
        row.charAt(period).right,
        lessThanOrEqualTo(
          row.charAt(valueStart + value.length - 1).left + 0.01,
        ),
      );

      _expectKeyRightOfValue(row, '"message"', value);
    });

    test('unquoted key stays contiguous with the separator', () {
      final row = _MeasuredRow(
        _spans({'message': longValue}, 'message', quoteKeys: false),
      );
      expect(row.plain, startsWith('message : $_lri'));
      final value = '"$longValue"';
      expect(row.plain, contains('$_lri$value$_pdi'));
      _expectKeyRightOfValue(row, 'message', value);

      // The closing quote and period end the value instead of jumping before
      // the key.
      final valueStart = row.indexOf(value);
      final period = valueStart + value.length - 2;
      expect(
        row.charAt(period).left,
        greaterThanOrEqualTo(row.charAt(period - 1).right - 0.01),
      );
      expect(
        row.charAt(period).right,
        lessThanOrEqualTo(
          row.charAt(valueStart + value.length - 1).left + 0.01,
        ),
      );
    });

    test('number value keeps both key quotes around the key', () {
      final row = _MeasuredRow(_spans({'id': 1}, 'id', quoteKeys: true));
      final keyStart = row.indexOf('"id"');
      row.expectLogicalOrder(keyStart, keyStart + 4);
      expect(
        row.charAt(keyStart).left,
        lessThan(row.charAt(keyStart + 1).left),
      );
      expect(
        row.charAt(keyStart + 3).left,
        greaterThan(row.charAt(keyStart + 2).left),
      );
      _expectKeyRightOfValue(row, '"id"', '1');
    });

    test('circular reference keeps both key quotes around the key', () {
      final circular = <String, Object?>{};
      circular['parent'] = circular;
      final row = _MeasuredRow(_spans(circular, 'parent', quoteKeys: true));
      final keyStart = row.indexOf('"parent"');
      row.expectLogicalOrder(keyStart, keyStart + '"parent"'.length);
      _expectKeyRightOfValue(
        row,
        '"parent"',
        JsonEditorStrings.defaults.circularReference,
      );
    });

    test('special-character key starts with its dollar sign', () {
      final row = _MeasuredRow(
        _spans(
          {r"$['quoted']": 'Handled cleanly'},
          r"$['quoted']",
          quoteKeys: false,
        ),
      );
      final keyStart = row.indexOf(r"$['quoted']");
      expect(row.plain, contains('$_lri\$[\'quoted\']$_pdi'));
      row.expectLogicalOrder(keyStart, keyStart + r"$['quoted']".length);
      expect(
        row.charAt(keyStart).left,
        lessThan(row.charAt(keyStart + 1).left),
      );
      _expectKeyRightOfValue(row, r"$['quoted']", '"Handled cleanly"');
    });

    test('LTR output has no isolate controls', () {
      final node = _nodeFor({'id': 1}, 'id');
      final spans = buildRowSpans(
        node: node,
        style: const JsonEditorStyle(),
        strings: JsonEditorStrings.defaults,
        isExpanded: false,
        searchRegExp: null,
        matchColor: const Color(0x00000000),
      );
      final text = TextSpan(children: spans).toPlainText();
      expect(text, isNot(contains(_lri)));
      expect(text, isNot(contains(_pdi)));
    });

    test('expanded collection brackets are not isolated', () {
      final document = JsonDocument.fromValue({
        'items': [1],
      });
      final node = document.nodes.firstWhere((n) => n.key == 'items');
      final spans = buildRowSpans(
        node: node,
        style: const JsonEditorStyle(),
        strings: JsonEditorStrings.defaults,
        isExpanded: true,
        searchRegExp: null,
        matchColor: const Color(0x00000000),
        textDirection: TextDirection.rtl,
      );
      final text = TextSpan(children: spans).toPlainText();
      expect(text, isNot(contains(_lri)));
      expect(text, isNot(contains(_pdi)));
      expect(text, contains('['));
    });
  });

  group('RTL search highlighting', () {
    List<String> highlighted(List<InlineSpan> spans) {
      final hits = <String>[];
      TextSpan(children: spans).visitChildren((span) {
        if (span is TextSpan &&
            span.text != null &&
            span.style?.backgroundColor != null) {
          hits.add(span.text!);
        }
        return true;
      });
      return hits;
    }

    test('quoted key cross-boundary query keeps exact offsets', () {
      final spans = _spans(
        {'id': 1},
        'id',
        quoteKeys: true,
        search: RegExp(RegExp.escape('id" : 1')),
      );
      expect(highlighted(spans).join(), 'id" : 1');
    });

    test('unquoted key cross-boundary query keeps exact offsets', () {
      final spans = _spans(
        {'a': 'hello'},
        'a',
        quoteKeys: false,
        search: RegExp(RegExp.escape('a : "hello"')),
      );
      expect(highlighted(spans).join(), 'a : "hello"');
    });
  });

  group('RTL widgets', () {
    Future<List<String>> rowTexts(
      WidgetTester tester, {
      required TextDirection direction,
      required bool quoteKeys,
    }) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {
              'a': 1,
              'message': longValue,
              'nested': {'b': true},
            },
            style: const JsonEditorStyle(),
            options: JsonTreeOptions(
              format: JsonTreeFormat(quoteKeys: quoteKeys),
            ),
          ),
          direction: direction,
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .widgetList<RichText>(find.byType(RichText))
          .map((rich) => rich.text.toPlainText())
          .toList();
    }

    for (final quoteKeys in [true, false]) {
      testWidgets(
        'quoteKeys: $quoteKeys strips back to the same logical text in RTL',
        (tester) async {
          tester.view.physicalSize = const Size(800, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final ltr = await rowTexts(
            tester,
            direction: TextDirection.ltr,
            quoteKeys: quoteKeys,
          );
          final rtl = await rowTexts(
            tester,
            direction: TextDirection.rtl,
            quoteKeys: quoteKeys,
          );
          expect(rtl.length, ltr.length);
          for (var i = 0; i < ltr.length; i++) {
            expect(rtl[i].replaceAll(_lri, '').replaceAll(_pdi, ''), ltr[i]);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('leading widget span stays outside the isolated value', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final node = _nodeFor({'reachable': true}, 'reachable');
      final spans = buildRowSpans(
        node: node,
        style: const JsonEditorStyle(),
        format: const JsonTreeFormat(quoteKeys: true),
        strings: JsonEditorStrings.defaults,
        isExpanded: false,
        searchRegExp: null,
        matchColor: const Color(0x00000000),
        leadingValueSpan: const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox.square(dimension: 8),
        ),
        textDirection: TextDirection.rtl,
      );
      await tester.pumpWidget(
        _wrap(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 600,
              child: Text.rich(TextSpan(children: spans)),
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      final rich = tester
          .widgetList<RichText>(find.byType(RichText))
          .firstWhere(
            (widget) => widget.text.toPlainText().contains('reachable'),
          );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidget(rich),
      );
      final plain = paragraph.text.toPlainText();
      Rect rectOf(int start, int end) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        );
        var rect = boxes.first.toRect();
        for (final box in boxes.skip(1)) {
          rect = rect.expandToInclude(box.toRect());
        }
        return rect;
      }

      final keyStart = plain.indexOf('"reachable"');
      expect(plain, contains('$_lri"reachable"$_pdi'));
      expect(plain, contains('true$_pdi'));
      // The placeholder comes before the isolated value in logical text.
      expect(plain.indexOf('\uFFFC'), lessThan(plain.indexOf('true')));
      for (var i = keyStart; i + 1 < keyStart + '"reachable"'.length; i++) {
        expect(
          rectOf(i, i + 1).left,
          lessThanOrEqualTo(rectOf(i + 1, i + 2).left + 0.01),
        );
      }
      expect(
        rectOf(keyStart, keyStart + '"reachable"'.length).left,
        greaterThanOrEqualTo(
          rectOf(plain.indexOf('true'), plain.indexOf('true') + 4).right - 0.01,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('quoted RTL rows keep key text findable and ordered', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(
          const JsonTree(
            data: {'message': longValue},
            style: JsonEditorStyle(),
            options: JsonTreeOptions(format: JsonTreeFormat(quoteKeys: true)),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('"message"'), findsOneWidget);
      final rich = tester
          .widgetList<RichText>(find.byType(RichText))
          .firstWhere(
            (widget) => widget.text.toPlainText().contains('message'),
          );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidget(rich),
      );
      final plain = paragraph.text.toPlainText();
      final keyStart = plain.indexOf('"message"');
      final valueStart = plain.indexOf('"$longValue"');
      Rect rectOf(int start, int end) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        );
        var rect = boxes.first.toRect();
        for (final box in boxes.skip(1)) {
          rect = rect.expandToInclude(box.toRect());
        }
        return rect;
      }

      expect(
        rectOf(keyStart, keyStart + '"message"'.length).left,
        greaterThanOrEqualTo(
          rectOf(valueStart, valueStart + longValue.length + 2).right - 0.01,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('G7 accessibility fallback', () {
    testWidgets('UI-03 narrow RTL large-text Code keeps Apply/Revert route', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SizedBox(
                  width: 340,
                  height: 540,
                  child: JsonCode.controlled(
                    document: document,
                    session: session,
                    readOnly: false,
                    showToolbar: false,
                    showSearchBar: false,
                    showStatusBar: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a":2}',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonCodeCommitStrip')), findsOneWidget);
      expect(find.byTooltip('Apply'), findsWidgets);
      expect(find.byTooltip('Revert'), findsWidgets);
      expect(tester.takeException(), isNull);
      // Ctrl+Enter still applies the draft without any built-in toolbar.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(document.toJson(), {'a': 2});
    });
  });
}
