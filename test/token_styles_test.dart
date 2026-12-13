import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('JsonEditorTokenStyles', () {
    test('copyWith keeps unset fields and replaces set ones', () {
      const base = JsonEditorTokenStyles(
        key: TextStyle(color: Colors.red),
        string: TextStyle(fontStyle: FontStyle.italic),
      );

      final copy = base.copyWith(number: () => const TextStyle(fontSize: 12));

      expect(copy.key, base.key);
      expect(copy.string, base.string);
      expect(copy.number, const TextStyle(fontSize: 12));
      expect(copy.bracket, isNull);
    });

    test('lerp interpolates each token and clamps at the ends', () {
      const a = JsonEditorTokenStyles(
        key: TextStyle(color: Colors.red),
        string: TextStyle(fontWeight: FontWeight.w400),
      );
      const b = JsonEditorTokenStyles(
        key: TextStyle(color: Colors.blue),
        string: TextStyle(fontWeight: FontWeight.w800),
      );

      final mid = JsonEditorTokenStyles.lerp(a, b, 0.5)!;
      expect(mid.key!.color, Color.lerp(Colors.red, Colors.blue, 0.5));
      expect(mid.string!.fontWeight, FontWeight.w600);
      expect(JsonEditorTokenStyles.lerp(a, b, 0), a);
      expect(JsonEditorTokenStyles.lerp(a, b, 1), b);
      expect(JsonEditorTokenStyles.lerp(null, b, 0.5), b);
      expect(JsonEditorTokenStyles.lerp(a, null, 0.5), a);
    });

    test('equality and hashCode follow the token styles', () {
      const a = JsonEditorTokenStyles(key: TextStyle(color: Colors.red));
      const b = JsonEditorTokenStyles(key: TextStyle(color: Colors.red));
      const c = JsonEditorTokenStyles(key: TextStyle(color: Colors.blue));

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(JsonEditorTokenStyles.defaults, const JsonEditorTokenStyles());
    });
  });

  group('JsonEditorStyle token styles', () {
    test('token styles merge over palette styles', () {
      final base = JsonEditorStyle.defaults;
      final styled = base.copyWith(
        tokenStyles: const JsonEditorTokenStyles(
          key: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
      );

      expect(styled.keyTextStyle.color, Colors.red);
      expect(styled.keyTextStyle.fontWeight, FontWeight.bold);
      // Untouched tokens keep their palette style.
      expect(styled.stringTextStyle, base.stringTextStyle);
    });

    test('partial token style keeps the palette color', () {
      final base = JsonEditorStyle.defaults;
      final styled = base.copyWith(
        tokenStyles: const JsonEditorTokenStyles(
          number: TextStyle(fontWeight: FontWeight.w700),
        ),
      );

      expect(styled.numberTextStyle.color, base.numberTextStyle.color);
      expect(styled.numberTextStyle.fontWeight, FontWeight.w700);
    });

    test('circular references stay italic unless overridden', () {
      final base = JsonEditorStyle.defaults;
      expect(base.circularReferenceTextStyle.fontStyle, FontStyle.italic);

      final normal = base.copyWith(
        tokenStyles: const JsonEditorTokenStyles(
          circularReference: TextStyle(fontStyle: FontStyle.normal),
        ),
      );
      expect(normal.circularReferenceTextStyle.fontStyle, FontStyle.normal);
    });

    test('copyWith, lerp, equality, and hashCode include token styles', () {
      const tokens = JsonEditorTokenStyles(key: TextStyle(color: Colors.red));
      final styled = JsonEditorStyle.defaults.copyWith(tokenStyles: tokens);

      expect(styled.tokenStyles, tokens);
      expect(styled, isNot(JsonEditorStyle.defaults));
      expect(styled.hashCode, isNot(JsonEditorStyle.defaults.hashCode));

      final lerped = JsonEditorStyle.lerp(
        JsonEditorStyle.defaults,
        styled,
        0.5,
      )!;
      expect(
        lerped.tokenStyles,
        JsonEditorTokenStyles.lerp(JsonEditorTokenStyles.defaults, tokens, 0.5),
      );
    });

    test('factories carry token styles', () {
      const tokens = JsonEditorTokenStyles(
        number: TextStyle(fontWeight: FontWeight.w700),
      );
      final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);

      expect(
        JsonEditorStyle.fromColorScheme(
          scheme,
          tokenStyles: tokens,
        ).tokenStyles,
        tokens,
      );
      expect(
        JsonEditorStyle.fromHighlightTheme(const {
          'root': TextStyle(color: Colors.white),
        }, tokenStyles: tokens).tokenStyles,
        tokens,
      );
    });

    testWidgets('adaptive factory carries token styles', (tester) async {
      const tokens = JsonEditorTokenStyles(
        number: TextStyle(fontWeight: FontWeight.w700),
      );
      late JsonEditorStyle style;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              style = JsonEditorStyle.adaptive(context, tokenStyles: tokens);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(style.tokenStyles, tokens);
    });

    testWidgets('bold token styles do not change the row extent', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const JsonTree(data: {'a': 1}, style: JsonEditorStyle.defaults)),
      );
      await tester.pumpAndSettle();
      final baseExtent = tester
          .widget<ListView>(find.byType(ListView).first)
          .itemExtent;

      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'a': 1},
            style: JsonEditorStyle.defaults.copyWith(
              tokenStyles: const JsonEditorTokenStyles(
                key: TextStyle(fontWeight: FontWeight.w900, fontSize: 40),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boldExtent = tester
          .widget<ListView>(find.byType(ListView).first)
          .itemExtent;

      expect(boldExtent, baseExtent);
    });
  });
}
