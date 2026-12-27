import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

/// Two editors side by side, built only from the public API.
///
/// Each panel has its own document, view, search, and undo history, and one
/// document can be copied over the other. "Same document" shows the left
/// document in both panels instead, for example as a tree beside its code.
class TwoPanelPage extends StatefulWidget {
  /// Creates the page, with [initialJson] in the left panel.
  const TwoPanelPage({super.key, this.initialJson = '', this.style});

  /// JSON text for the left panel.
  final String initialJson;

  /// Style of both editors.
  final JsonEditorStyle? style;

  @override
  State<TwoPanelPage> createState() => _TwoPanelPageState();
}

/// A document with the editor that shows it.
class _Panel {
  _Panel(this.name, this.document, {required JsonEditorMode mode})
    : editor = JsonEditorController(document: document, initialMode: mode);

  final String name;
  final JsonDocumentController document;
  final JsonEditorController editor;
}

class _TwoPanelPageState extends State<TwoPanelPage> {
  final _leftDocument = JsonDocumentController();
  final _rightDocument = JsonDocumentController();
  late final _left = _Panel('Left', _leftDocument, mode: JsonEditorMode.code);
  late final _right = _Panel(
    'Right',
    _rightDocument,
    mode: JsonEditorMode.tree,
  );

  /// The right panel while both show the left document.
  late final _mirror = _Panel(
    'Right',
    _leftDocument,
    mode: JsonEditorMode.tree,
  );

  /// Marks the differences while "Compare" is on.
  JsonCompareController? _compare;

  bool _sameDocument = false;
  bool _showRight = false;
  double _split = 0.5;

  _Panel get _second => _sameDocument ? _mirror : _right;

  @override
  void initState() {
    super.initState();
    if (widget.initialJson.trim().isNotEmpty) {
      _leftDocument.load(widget.initialJson);
    }
  }

  @override
  void dispose() {
    // The comparison and the editors borrow the documents, so they go first.
    _compare?.dispose();
    _left.editor.dispose();
    _right.editor.dispose();
    _mirror.editor.dispose();
    _leftDocument.dispose();
    _rightDocument.dispose();
    super.dispose();
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Finishes open edits in [panel], or tells the user what is in the way.
  bool _finishEdits(_Panel panel) {
    if (panel.editor.commitEdits()) return true;
    _say('Finish or revert the text in ${panel.name.toLowerCase()} first');
    return false;
  }

  /// Replaces the document of [to] with the one of [from], as one step that
  /// can be undone there.
  void _copyOver(_Panel from, _Panel to) {
    if (!_finishEdits(from) || !_finishEdits(to)) return;
    if (from.document.document.isEmpty) return;
    final result = to.document.setRoot(
      from.document.toJson(exactNumbers: true),
    );
    if (!result.applied) return;
    _say('Copied ${from.name.toLowerCase()} to ${to.name.toLowerCase()}');
    if (!_showRight == identical(to, _right)) {
      setState(() => _showRight = identical(to, _right));
    }
  }

  /// Opens the clipboard, also when it holds broken JSON.
  Future<void> _paste(_Panel panel) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      _say('The clipboard is empty');
    } else if (!panel.editor.openText(text)) {
      _say('Not valid JSON yet: fix it here, or press Repair');
    }
  }

  Future<void> _importCsv(_Panel panel) async {
    if (!_finishEdits(panel)) return;
    final rows = await showJsonCsvImportDialog(context);
    if (rows == null || !mounted) return;
    // One step for undo, unlike loading a new document.
    panel.document.setRoot(rows);
  }

  Future<void> _exportCsv(_Panel panel) async {
    if (!_finishEdits(panel)) return;
    final csv = await showJsonCsvExportDialog(
      context,
      document: panel.document.document,
    );
    if (csv == null) return;
    await Clipboard.setData(ClipboardData(text: csv));
    if (mounted) _say('Copied to the clipboard');
  }

  Future<void> _copyText(_Panel panel) async {
    if (!_finishEdits(panel)) return;
    final text = panel.document.encode(indent: '  ');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _say('Copied to the clipboard');
  }

  void _setSameDocument(bool value) {
    if (!_finishEdits(_left) || !_finishEdits(_second)) return;
    if (value) _setCompare(false);
    setState(() => _sameDocument = value);
  }

  void _setCompare(bool value) {
    if (value == (_compare != null)) return;
    if (value && !(_finishEdits(_left) && _finishEdits(_right))) return;
    setState(() {
      _compare?.dispose();
      _compare = value
          ? (JsonCompareController(left: _leftDocument, right: _rightDocument)
              ..addListener(_showCurrentSide))
          : null;
    });
    _compare?.next();
  }

  /// With one panel on screen, shows the one that has the difference.
  void _showCurrentSide() {
    final current = _compare?.current;
    if (current == null || current.left != null && current.right != null) {
      return;
    }
    final showRight = current.right != null;
    if (showRight != _showRight) setState(() => _showRight = showRight);
  }

  Widget _panel(_Panel panel) => _PanelView(
    panel: panel,
    style: widget.style,
    onCopyText: () => unawaited(_copyText(panel)),
    onPaste: () => unawaited(_paste(panel)),
    onImportCsv: () => unawaited(_importCsv(panel)),
    onExportCsv: () => unawaited(_exportCsv(panel)),
    onSave: (document) => _say('${panel.name} saved'),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      scrolledUnderElevation: 0,
      // The two switches need the room on a phone.
      title: MediaQuery.sizeOf(context).width < 480
          ? null
          : const Text('Two panels'),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, thickness: 1),
      ),
      actions: [
        // Large text still fits, as small as it needs to be.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(
            children: [
              FilterChip(
                label: const Text('Compare'),
                tooltip: 'Mark the differences between the two documents',
                showCheckmark: false,
                selected: _compare != null,
                onSelected: _sameDocument ? null : _setCompare,
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Same document'),
                tooltip: 'Show the left document in both panels',
                showCheckmark: false,
                selected: _sameDocument,
                onSelected: _setSameDocument,
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (_compare case final compare?)
            JsonCompareBar(
              controller: compare,
              style: widget.style,
              onClose: () => _setCompare(false),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => constraints.maxWidth >= 760
                  ? _wide(constraints.maxWidth)
                  : _narrow(),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _copyButtons({required Axis direction}) => ListenableBuilder(
    listenable: Listenable.merge([_leftDocument, _rightDocument]),
    builder: (context, _) => Flex(
      direction: direction,
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_forward_rounded),
          tooltip: 'Copy left to right',
          onPressed: _sameDocument || _leftDocument.document.isEmpty
              ? null
              : () => _copyOver(_left, _right),
        ),
        IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Copy right to left',
          onPressed: _sameDocument || _rightDocument.document.isEmpty
              ? null
              : () => _copyOver(_right, _left),
        ),
      ],
    ),
  );

  Widget _wide(double width) {
    const barWidth = 48.0;
    final space = width - barWidth;
    final leftWidth = (space * _split).clamp(320.0, space - 320);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: leftWidth, child: _panel(_left)),
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (details) =>
                setState(() => _split = (leftWidth + details.delta.dx) / space),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                border: Border.symmetric(
                  vertical: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: SizedBox(
                width: barWidth,
                child: Center(child: _copyButtons(direction: Axis.vertical)),
              ),
            ),
          ),
        ),
        Expanded(child: _panel(_second)),
      ],
    );
  }

  Widget _narrow() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
        child: Row(
          children: [
            Expanded(
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Left')),
                  ButtonSegment(value: true, label: Text('Right')),
                ],
                selected: {_showRight},
                onSelectionChanged: (value) =>
                    setState(() => _showRight = value.single),
              ),
            ),
            _copyButtons(direction: Axis.horizontal),
          ],
        ),
      ),
      Expanded(
        child: IndexedStack(
          index: _showRight ? 1 : 0,
          sizing: StackFit.expand,
          children: [_panel(_left), _panel(_second)],
        ),
      ),
    ],
  );
}

class _PanelView extends StatelessWidget {
  const _PanelView({
    required this.panel,
    required this.style,
    required this.onCopyText,
    required this.onPaste,
    required this.onImportCsv,
    required this.onExportCsv,
    required this.onSave,
  });

  final _Panel panel;
  final JsonEditorStyle? style;
  final VoidCallback onCopyText;
  final VoidCallback onPaste;
  final VoidCallback onImportCsv;
  final VoidCallback onExportCsv;
  final JsonEditorSaveCallback onSave;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: JsonModeToggle.controlled(controller: panel.editor),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: '${panel.name} document',
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: () => panel.document.setDocument(JsonDocument.empty()),
                  child: const Text('New'),
                ),
                PopupMenuItem(
                  value: onPaste,
                  child: const Text('Paste document'),
                ),
                PopupMenuItem(
                  value: onCopyText,
                  child: const Text('Copy document'),
                ),
                PopupMenuItem(
                  value: onImportCsv,
                  child: const Text('Import CSV'),
                ),
                PopupMenuItem(
                  value: onExportCsv,
                  child: const Text('Export CSV'),
                ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: JsonEditor.controlled(
          controller: panel.editor,
          readOnly: false,
          style: style,
          showModeToggle: false,
          codeOptions: const JsonCodeOptions(autoApply: true),
          onSave: onSave,
        ),
      ),
    ],
  );
}
