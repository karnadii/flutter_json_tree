// Negative API fixtures: each fixture lives in an isolated external package
// under `.dart_tool/`, elaborated one analyzer run at a time, so invalid Dart
// never stays in the repository's normal analysis tree.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

class _Diagnostic {
  const _Diagnostic(this.code, this.line);

  final String code;
  final int line;

  @override
  bool operator ==(Object other) =>
      other is _Diagnostic && other.code == code && other.line == line;

  @override
  int get hashCode => Object.hash(code, line);

  @override
  String toString() => '$code@line $line';
}

void main() {
  final projectRoot = Directory.current.path;
  var fixtureCounter = 0;

  /// Builds an external consumer package whose package_config resolves every
  /// dependency of this repository to absolute URIs, then analyzes [source].
  List<_Diagnostic> analyzeFixture(String name, String source) {
    fixtureCounter++;
    final fixtureDir = Directory(
      '$projectRoot/.dart_tool/json_tree_negative_fixtures/'
      '${pid}_${fixtureCounter}_$name',
    );
    try {
      fixtureDir.createSync(recursive: true);
      File('${fixtureDir.path}/pubspec.yaml').writeAsStringSync(
        'name: fixture_consumer\nenvironment:\n  sdk: ^3.14.0\n',
      );
      final packageConfig = jsonDecode(
        File('$projectRoot/.dart_tool/package_config.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final dotDartTool = Directory('$projectRoot/.dart_tool').absolute;
      for (final entry in packageConfig['packages'] as List<dynamic>) {
        final package = entry as Map<String, dynamic>;
        final rootUri = package['rootUri'] as String? ?? '';
        if (rootUri.isEmpty || rootUri.startsWith('file:')) continue;
        package['rootUri'] =
            '${dotDartTool.uri.resolve(rootUri).toString().replaceAll(RegExp(r'/+$'), '')}/';
      }
      final fixtureTool = Directory('${fixtureDir.path}/.dart_tool')
        ..createSync(recursive: true);
      File('${fixtureTool.path}/package_config.json')
          .writeAsStringSync(jsonEncode(packageConfig));
      final fixtureFile = File('${fixtureDir.path}/main.dart');
      fixtureFile.writeAsStringSync(source);

      final result = Process.runSync(Platform.environment['DART'] ?? 'dart', [
        'analyze',
        '--format=machine',
        fixtureFile.path,
      ], workingDirectory: fixtureDir.path);
      final diagnostics = <_Diagnostic>[];
      for (final line in '${result.stdout}'.split('\n')) {
        if (line.trim().isEmpty) continue;
        final parts = line.split('|');
        if (parts.length < 8) continue;
        final severity = parts[0];
        if (severity != 'ERROR' && severity != 'WARNING') continue;
        diagnostics.add(
          _Diagnostic(parts[2].toUpperCase(), int.parse(parts[4])),
        );
      }
      return diagnostics;
    } finally {
      if (fixtureDir.existsSync()) fixtureDir.deleteSync(recursive: true);
    }
  }

  void expectFixture(
    String name,
    String source, {
    required String description,
  }) {
    final expected = <_Diagnostic>[];
    final lines = source.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final match = RegExp(r'//\s*expect:\s*([A-Za-z0-9_,\s]+)$')
          .firstMatch(lines[i]);
      if (match == null) continue;
      for (final code in match.group(1)!.split(',')) {
        final trimmed = code.trim();
        if (trimmed.isEmpty) continue;
        expected.add(_Diagnostic(trimmed.toUpperCase(), i + 1));
      }
    }
    final actual = analyzeFixture(name, source);
    sorted(List<_Diagnostic> list) {
      final copy = [...list];
      copy.sort((a, b) {
        final byLine = a.line.compareTo(b.line);
        return byLine != 0 ? byLine : a.code.compareTo(b.code);
      });
      return copy;
    }

    expect(
      sorted(actual),
      sorted(expected),
      reason:
          '$description\nFixture:\n${source.split('\n').map((l) => '  $l').join('\n')}',
    );
  }

  group('nullable controlled constructors', () {
    test('API-02 reject null document and controller arguments', () {
      expectFixture('nullable_controls', '''
import 'package:flutter_json_tree/flutter_json_tree.dart';

void main() {
  JsonTree.controlled(document: null); // expect: ARGUMENT_TYPE_NOT_ASSIGNABLE
  JsonCode.controlled(document: null); // expect: ARGUMENT_TYPE_NOT_ASSIGNABLE
  JsonTable.controlled(document: null); // expect: ARGUMENT_TYPE_NOT_ASSIGNABLE
  JsonEditor.controlled(controller: null); // expect: ARGUMENT_TYPE_NOT_ASSIGNABLE
}
''', description: 'null passed to a required controlled constructor');
    });
  });

  group('removed and internal API', () {
    test('API-02 removed parameters and methods are not accepted', () {
      expectFixture('removed_api', '''
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final document = JsonDocumentController()..loadValue({'a': 1});
  final session = JsonTreeSession(document: document);
  final editor = JsonEditorController(document: document);
  JsonTree(
    data: 1,
    transitionGuardSink: null, // expect: UNDEFINED_NAMED_PARAMETER
  );
  JsonTree.controlled(
    document: document,
    loadingBuilder: (_) => const SizedBox(), // expect: UNDEFINED_NAMED_PARAMETER
    errorBuilder: (_, _, _) => const SizedBox(), // expect: UNDEFINED_NAMED_PARAMETER
  );
  JsonTreeSelectionBar(
    session: session,
    onCopySelection: () {},
    listenToSelection: false, // expect: UNDEFINED_NAMED_PARAMETER
  );
  editor.setTransitionGuard(null); // expect: UNDEFINED_METHOD
  JsonTreeSearchBarDetails( // expect: INVALID_USE_OF_INTERNAL_MEMBER
    session: session,
    focusNode: FocusNode(),
    close: () {},
    style: JsonEditorStyle.defaults,
    strings: JsonEditorStrings.defaults,
  );
  JsonEditorValueDetails( // expect: INVALID_USE_OF_INTERNAL_MEMBER
    node: document.document.root!,
    isExpanded: false,
    defaultText: '1',
    style: JsonEditorStyle.defaults,
    strings: JsonEditorStrings.defaults,
    fontSize: 12,
    rowHeight: 20,
  );
}
''', description: 'removed parameters, methods, and internal details');
    });
  });

  group('forbidden external implementations', () {
    test('API-02 final models, controllers, sessions, and sealed edits', () {
      expectFixture('final_classes', '''
import 'package:flutter_json_tree/flutter_json_tree.dart';

class MyDocument extends JsonDocument { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyDocument() : super.empty();
}
class MyController extends JsonDocumentController { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyController();
}
class MyTreeSession extends JsonTreeSession { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyTreeSession() : super(document: JsonDocumentController());
}
class MyCodeSession extends JsonCodeSession { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyCodeSession() : super(document: JsonDocumentController());
}
class MyTableSession extends JsonTableSession { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyTableSession() : super(document: JsonDocumentController());
}
class MyEditorController extends JsonEditorController { // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
  MyEditorController() : super(document: JsonDocumentController());
}
class MyEdit extends JsonEdit {} // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
class MyStyle extends JsonEditorStyle {} // expect: INVALID_USE_OF_TYPE_OUTSIDE_LIBRARY
''', description: 'extending final classes and the sealed edit hierarchy');
    });
  });

  group('imports', () {
    test(
      'API-03 core barrel does not export Flutter widgets or controllers',
      () {
        expectFixture('core_imports', '''
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  JsonDocument.fromValue({'a': 1});
  JsonTree(data: 1); // expect: UNDEFINED_FUNCTION
  JsonDocumentController(); // expect: UNDEFINED_FUNCTION
  JsonTreeSession(document: null); // expect: UNDEFINED_FUNCTION
}
''', description: 'widget and controller symbols leaking into the core barrel');
      },
    );

    test('API-03 internal symbols are absent from the public barrels', () {
      expectFixture('internal_exports', '''
import 'package:flutter_json_tree/flutter_json_tree.dart' show JsonTreeEngine; // expect: UNDEFINED_SHOWN_NAME
import 'package:flutter_json_tree/flutter_json_tree_core.dart' show freezeJsonValue; // expect: UNDEFINED_SHOWN_NAME

void main() {
  JsonTreeEngine(); // expect: UNDEFINED_FUNCTION
  freezeJsonValue(1); // expect: UNDEFINED_FUNCTION
}
''', description: 'internal-only symbols exported from a public barrel');
    });
  });
}
