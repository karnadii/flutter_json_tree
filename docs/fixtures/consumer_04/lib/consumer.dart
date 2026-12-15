import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

/// A host written against flutter_json_tree 0.4.0.
class Consumer04 extends StatefulWidget {
  const Consumer04({super.key, required this.source, this.onChanged});

  final String source;
  final void Function(String text)? onChanged;

  @override
  State<Consumer04> createState() => Consumer04State();
}

class Consumer04State extends State<Consumer04> {
  final controller = JsonTreeController();
  final copied = <String>[];

  @override
  void initState() {
    super.initState();
    controller.load(widget.source, initialExpandDepth: 2);
    controller.addListener(_notify);
  }

  void _notify() => widget.onChanged?.call(controller.document.encode());

  @override
  void dispose() {
    controller.removeListener(_notify);
    controller.dispose();
    super.dispose();
  }

  /// Exercises the controller surface the host relied on in 0.4.
  List<String> searchNames(String query) {
    controller.search(query, options: const JsonTreeSearchOptions());
    controller.filterToMatches = true;
    return [
      for (final node in controller.queryJsonPath(r'$..name')) '${node.value}',
    ];
  }

  void revealLast() => controller.revealJsonPath(r'$.users[-1].name');

  bool undo() => controller.undo();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: JsonTree.controlled(
          controller: controller,
          style: const JsonTreeStyle(),
          readOnly: false,
          showEditBar: true,
          showFooter: true,
          showSearchBar: true,
          enableSelection: true,
          onJsonCopied: copied.add,
          footerBuilder: (context, details, defaultFooter) => defaultFooter,
        ),
      ),
    );
  }
}
