import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

String t(DartType? type) => type?.getDisplayString() ?? 'dynamic';

String params(List<FormalParameterElement> ps) => ps
    .map((p) {
      final req = p.isRequiredNamed ? 'required ' : '';
      final d = p.defaultValueCode == null ? '' : ' = ${p.defaultValueCode}';
      final n = p.isNamed
          ? '{'
          : p.isOptionalPositional
          ? '['
          : '';
      return '$n$req${t(p.type)} ${p.name}$d';
    })
    .join(', ');

String ann(Element e) {
  final a = <String>[];
  if (e.metadata.hasInternal) a.add('@internal');
  if (e.metadata.hasDeprecated) a.add('@deprecated');
  return a.isEmpty ? '' : '${a.join(' ')} ';
}

Future<void> main(List<String> args) async {
  final root = Directory(args[0]).absolute.path;
  final collection = AnalysisContextCollection(includedPaths: [root]);
  final blocks = <List<String>>[];
  late List<String> out;
  for (final barrel in [
    'flutter_json_tree.dart',
    'flutter_json_tree_core.dart',
  ]) {
    final ctx = collection.contextFor('$root/lib/$barrel');
    final r = await ctx.currentSession.getLibraryByUri(
      'package:flutter_json_tree/$barrel',
    );
    if (r is! LibraryElementResult) {
      stderr.writeln('fail $barrel');
      continue;
    }
    final lib = r.element;
    for (final e in lib.exportNamespace.definedNames2.values) {
      final tag = barrel.contains('core') ? 'core' : 'flutter';
      out = <String>[];
      blocks.add(out);
      switch (e) {
        case ClassElement c:
          final mods = [
            if (c.isSealed) 'sealed',
            if (c.isAbstract) 'abstract',
            if (c.isBase) 'base',
            if (c.isInterface) 'interface',
            if (c.isFinal) 'final',
            if (c.isMixinClass) 'mixin',
          ].join(' ');
          out.add('[$tag] class ${c.name} {$mods} extends ${t(c.supertype)}');
          for (final k in c.constructors) {
            if (!k.isPublic) continue;
            out.add(
              '[$tag]   ${ann(k)}new ${c.name}${k.name == 'new' ? '' : '.${k.name}'}(${params(k.formalParameters)})',
            );
          }
          for (final f in c.fields) {
            if (!f.isPublic) continue;
            out.add(
              '[$tag]   ${ann(f)}${f.isStatic ? 'static ' : ''}field ${f.name}: ${t(f.type)}${f.setter != null ? ' (rw)' : ''}',
            );
          }
          for (final m in c.methods) {
            if (!m.isPublic) continue;
            out.add(
              '[$tag]   ${ann(m)}${m.isStatic ? 'static ' : ''}method ${m.name}(${params(m.formalParameters)}) -> ${t(m.returnType)}',
            );
          }
        case EnumElement en:
          out.add(
            '[$tag] enum ${en.name} {${en.constants.map((c) => c.name).join(', ')}}',
          );
        case TopLevelFunctionElement f:
          out.add(
            '[$tag] function ${f.name}(${params(f.formalParameters)}) -> ${t(f.returnType)}',
          );
        case TypeAliasElement a:
          out.add('[$tag] typedef ${a.name} = ${t(a.aliasedType)}');
        case ExtensionTypeElement x:
          out.add('[$tag] extension type ${x.name}');
        case ExtensionElement x:
          out.add('[$tag] extension ${x.name ?? '<unnamed>'}');
        case TopLevelVariableElement v:
          out.add('[$tag] variable ${v.name}: ${t(v.type)}');
        case GetterElement g:
          out.add('[$tag] getter ${g.name}: ${t(g.returnType)}');
        default:
          out.add('[$tag] ${e.kind.displayName} ${e.name}');
      }
    }
  }
  blocks.sort((a, b) => a.first.compareTo(b.first));
  final seen = <String>{};
  for (final b in blocks) {
    if (seen.add(b.first)) stdout.writeln(b.join('\n'));
  }
}
