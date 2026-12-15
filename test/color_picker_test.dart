// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_color_picker.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 900, height: 700, child: child)),
  ),
);

const _colorButton = ValueKey('jsonTreeNodeEditorColorButton');
const _valueField = ValueKey('jsonTreeNodeEditorValueField');
const _saveButton = ValueKey('jsonTreeNodeEditorSave');
const _hexField = ValueKey('jsonTreeColorPickerHexField');
const _pickerApply = ValueKey('jsonTreeColorPickerApply');

Future<JsonTreeSession> _pumpTree(WidgetTester tester, Object? data) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final document = JsonDocumentController()..loadValue(data);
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
        readOnly: false,
        options: JsonTreeOptions(
          editorPresentation: JsonTreeEditorPresentation.modal,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _openEditor(
  WidgetTester tester,
  JsonTreeSession controller,
) async {
  final node = controller.document.nodes.firstWhere((n) => n.key != null);
  await tester.tap(find.byKey(ValueKey(node.id)));
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

void main() {
  group('parseJsonTreeHexColor', () {
    test('parses 3-digit form by doubling nibbles', () {
      final parsed = parseJsonTreeHexColor('#F00')!;
      expect(parsed.color, const Color(0xFFFF0000));
      expect(parsed.digits, 3);
      expect(parsed.hasAlpha, isFalse);
    });

    test('parses 4-digit form with alpha', () {
      final parsed = parseJsonTreeHexColor('#F008')!;
      expect(parsed.color, const Color(0x88FF0000));
      expect(parsed.digits, 4);
      expect(parsed.hasAlpha, isTrue);
    });

    test('parses 6-digit form case-insensitively, trimming space', () {
      final parsed = parseJsonTreeHexColor('  #3366cc ')!;
      expect(parsed.color, const Color(0xFF3366CC));
      expect(parsed.digits, 6);
    });

    test('parses 8-digit form', () {
      final parsed = parseJsonTreeHexColor('#3366CC80')!;
      expect(parsed.color, const Color(0x803366CC));
      expect(parsed.digits, 8);
    });

    test('rejects invalid forms', () {
      for (final value in [
        'FF0000',
        '#FF',
        '#FF00000',
        '#GGG',
        '#',
        '',
        'red',
        '#12 34',
      ]) {
        expect(parseJsonTreeHexColor(value), isNull, reason: value);
      }
    });
  });

  group('formatJsonTreeHexColor', () {
    test('keeps short forms when channels compress', () {
      expect(
        formatJsonTreeHexColor(const Color(0xFFFF0000), digits: 3),
        '#F00',
      );
      expect(
        formatJsonTreeHexColor(const Color(0x88FF0000), digits: 4),
        '#F008',
      );
    });

    test('expands short forms that do not compress', () {
      expect(
        formatJsonTreeHexColor(const Color(0xFFFF0100), digits: 3),
        '#FF0100',
      );
      expect(
        formatJsonTreeHexColor(const Color(0x81FF0000), digits: 4),
        '#FF000081',
      );
    });

    test('formats 6 and 8 digit forms uppercase', () {
      expect(
        formatJsonTreeHexColor(const Color(0xFF3366CC), digits: 6),
        '#3366CC',
      );
      expect(
        formatJsonTreeHexColor(const Color(0x803366CC), digits: 8),
        '#3366CC80',
      );
    });
  });

  testWidgets('modal editor offers a color picker for hex strings', (
    tester,
  ) async {
    final controller = await _pumpTree(tester, {'color': '#3366CC'});
    await _openEditor(tester, controller);

    expect(find.byKey(_colorButton), findsOneWidget);

    await tester.tap(find.byKey(_colorButton));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('jsonTreeColorPickerDialog')),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(_hexField), 'FF0000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_pickerApply));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byKey(_valueField));
    expect(field.controller!.text, '#FF0000');

    await tester.tap(find.byKey(_saveButton));
    await tester.pumpAndSettle();
    expect(controller.document.nodeAtPath(['color'])!.value, '#FF0000');
  });

  testWidgets('alpha hex keeps alpha through the picker', (tester) async {
    final controller = await _pumpTree(tester, {'color': '#3366CC80'});
    await _openEditor(tester, controller);

    await tester.tap(find.byKey(_colorButton));
    await tester.pumpAndSettle();
    // RGBA picker shows spectrum, hue bar, and alpha bar.
    expect(
      find.byKey(const ValueKey('jsonTreeColorPickerSpectrum')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('jsonTreeColorPickerHueBar')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('jsonTreeColorPickerAlphaBar')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('jsonTreeColorPreset0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_pickerApply));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byKey(_valueField));
    expect(field.controller!.text, '#00000080');
  });

  testWidgets('no color button for non-hex strings', (tester) async {
    final controller = await _pumpTree(tester, {'label': 'hello'});
    await _openEditor(tester, controller);
    expect(find.byKey(_colorButton), findsNothing);
  });

  testWidgets('HSV spectrum and hue bar update hex value', (tester) async {
    final controller = await _pumpTree(tester, {'color': '#3366CC'});
    await _openEditor(tester, controller);
    await tester.tap(find.byKey(_colorButton));
    await tester.pumpAndSettle();

    // Tap top-right of the spectrum (max saturation, max value) and left of hue bar (red).
    final hueBar = find.byKey(const ValueKey('jsonTreeColorPickerHueBar'));
    final hueRect = tester.getRect(hueBar);
    await tester.tapAt(Offset(hueRect.left + 1, hueRect.center.dy));
    await tester.pumpAndSettle();

    final spectrum = find.byKey(const ValueKey('jsonTreeColorPickerSpectrum'));
    final specRect = tester.getRect(spectrum);
    await tester.tapAt(Offset(specRect.right - 1, specRect.top + 1));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_pickerApply));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(_valueField));
    expect(field.controller!.text, startsWith('#F'));
  });

  testWidgets(
    'JsonTree inline hex swatch opens picker in edit mode, is static when '
    'readOnly, and respects showColorSwatches / valueBuilder',
    (tester) async {
      final doc = JsonDocumentController()..loadValue({'accent': '#3366CC'});
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(document: doc, session: session, readOnly: false),
        ),
      );
      await tester.pumpAndSettle();

      final colorNode = doc.document.nodeAtPath(['accent'])!;
      final swatch = find.byKey(
        ValueKey('jsonHexSwatch-${colorNode.id.index}'),
      );
      expect(swatch, findsOneWidget);

      await tester.tap(swatch);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeColorPickerDialog')),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(_hexField), '00FF00');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_pickerApply));
      await tester.pumpAndSettle();
      expect(doc.document.nodeAtPath(['accent'])!.value, '#00FF00');

      // Read-only mode keeps swatch visible but tapping does not open picker.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(document: doc, session: session, readOnly: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(swatch, findsOneWidget);
      await tester.tap(swatch);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeColorPickerDialog')),
        findsNothing,
      );

      // showColorSwatches: false hides the built-in swatch.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: const JsonTreeOptions(showColorSwatches: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(swatch, findsNothing);

      // Custom valueBuilder takes precedence over built-in swatch.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: JsonTreeOptions(
              valueBuilder: (context, details) =>
                  const JsonEditorValueDisplay(text: 'CUSTOM'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(swatch, findsNothing);
      expect(find.textContaining('CUSTOM'), findsOneWidget);
    },
  );

  testWidgets(
    'JsonTree edit toolbar and context menu open color picker for hex values',
    (tester) async {
      final doc = JsonDocumentController()..loadValue({'accent': '#3366CC'});
      final session = JsonTreeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(document: doc, session: session, readOnly: false),
        ),
      );
      await tester.pumpAndSettle();

      // Inline edit toolbar shows Pick color button.
      final colorNode = doc.document.nodeAtPath(['accent'])!;
      await tester.tap(find.byKey(ValueKey(colorNode.id)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonTreeEditColorPicker')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_hexField), '112233');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_pickerApply));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonTreeEditApply')));
      await tester.pumpAndSettle();
      expect(doc.document.nodeAtPath(['accent'])!.value, '#112233');

      // Right-clicking the value opens the context menu with Pick color.
      final valueText = find.descendant(
        of: find.byKey(ValueKey(colorNode.id)),
        matching: find.byType(RichText),
      );
      final paragraph =
          tester.element(valueText.first).renderObject! as RenderParagraph;
      final plain = paragraph.text.toPlainText();
      final at = plain.indexOf('#112233');
      expect(at, greaterThanOrEqualTo(0));
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + 7),
      );
      await tester.tapAt(
        paragraph.localToGlobal(boxes.first.toRect().center),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Pick color'), findsOneWidget);
      await tester.tap(find.text('Pick color'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeColorPickerDialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('jsonTreeColorPickerCancel')));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'JsonTable inline hex swatch, edit toolbar, and cell context menu open '
    'color picker',
    (tester) async {
      final doc = JsonDocumentController()
        ..loadValue([
          {'name': 'Primary', 'hex': '#3366CC'},
        ]);
      final session = JsonTableSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: doc,
            session: session,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final hexNode = doc.document.nodeAtPath([0, 'hex'])!;
      final swatch = find.byKey(ValueKey('jsonHexSwatch-${hexNode.id.index}'));
      expect(swatch, findsOneWidget);

      await tester.tap(swatch);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_hexField), 'AABBCC');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_pickerApply));
      await tester.pumpAndSettle();
      expect(doc.document.nodeAtPath([0, 'hex'])!.value, '#AABBCC');

      // Tapping the hex cell opens cell editor with toolbar Pick color button.
      await tester.tap(find.textContaining('#AABBCC'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonTableEditColorPicker')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_hexField), '445566');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_pickerApply));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(doc.document.nodeAtPath([0, 'hex'])!.value, '#445566');

      // Right-clicking the cell opens context menu with Pick color.
      await tester.tapAt(
        tester.getCenter(find.textContaining('#445566')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Pick color'), findsOneWidget);
      await tester.tap(find.text('Pick color'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeColorPickerDialog')),
        findsOneWidget,
      );
    },
  );
}
