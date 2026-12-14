import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/atom-one-light.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';
import 'package:re_highlight/styles/monokai.dart';
import 'package:re_highlight/styles/nord.dart';
import 'package:re_highlight/styles/vs2015.dart';

import 'controls_panel.dart';
import 'sample_datasets.dart';

/// Demo schema for the Validate toggle. The showcase dataset intentionally
/// violates it in a few places (missing `email`, low scores) so badges,
/// enum chips, and required-property hints have something to show.
const Map<String, Object?> _demoSchema = {
  'type': 'object',
  'required': ['metadata', 'contributors', 'email'],
  'properties': {
    'metadata': {
      'type': 'object',
      'properties': {
        'status': {
          'enum': ['active', 'archived', 'suspended'],
        },
        'id': {'type': 'string', 'minLength': 5},
      },
    },
    'contributors': {
      'type': 'array',
      'items': {
        'type': 'object',
        'required': ['name', 'email'],
        'properties': {
          'name': {'type': 'string', 'minLength': 1},
          'role': {
            'enum': ['Maintainer', 'Design Systems', 'Contributor'],
          },
          'id': {'type': 'number', 'minimum': 1},
        },
      },
    },
    'items': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'metrics': {
            'type': 'object',
            'properties': {
              'score': {'type': 'number', 'minimum': 100},
            },
          },
        },
      },
    },
  },
};

/// Main responsive showcase page for `flutter_json_tree`.
class JsonTreeShowcasePage extends StatefulWidget {
  /// Creates the showcase page.
  const JsonTreeShowcasePage({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  /// Active Material theme mode.
  final ThemeMode themeMode;

  /// Called when the user cycles light/dark mode.
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<JsonTreeShowcasePage> createState() => _JsonTreeShowcasePageState();
}

class _JsonTreeShowcasePageState extends State<JsonTreeShowcasePage> {
  static const Map<String, Map<String, TextStyle>> _highlightThemes = {
    'Atom One Dark': atomOneDarkTheme,
    'Atom One Light': atomOneLightTheme,
    'GitHub Dark': githubDarkTheme,
    'GitHub Light': githubTheme,
    'Monokai': monokaiTheme,
    'Nord': nordTheme,
    'VS2015': vs2015Theme,
  };

  static final RegExp _hexColorPattern = RegExp(
    r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$',
  );

  final _controllerDocument = JsonDocumentController();
  late final _editor = JsonEditorController(document: _controllerDocument);
  late final _controller = _editor.treeSession;
  final _customSearchController = TextEditingController();
  final _jsonPathController = TextEditingController(
    text: r'$.contributors[*].name',
  );

  ExampleConfig _config = const ExampleConfig();
  bool _sidebarVisible = true;
  bool _showSearchBar = true;
  bool _customCase = false;
  bool _customRegex = false;
  bool _customWholeWord = false;

  int _datasetRequest = 0;
  Object? _activeData;
  String _customJsonText = defaultCustomJsonText;
  bool _remoteLoading = false;
  String? _remoteError;
  String? _remoteStat;
  String? _jsonPathStatus;

  List<String> get _themeNames => [
    'System (Adaptive)',
    ..._highlightThemes.keys,
  ];

  @override
  void initState() {
    super.initState();
    _loadLocalDataset(0);
  }

  @override
  void dispose() {
    _editor.dispose();
    _controllerDocument.dispose();
    _customSearchController.dispose();
    _jsonPathController.dispose();
    super.dispose();
  }

  Future<void> _installData(Object? data) async {
    _activeData = data;
    if (_config.parseInIsolate) {
      await _controllerDocument.loadAsync(
        data,
        parseNestedJsonStrings: _config.nestedJsonStrings,
      );
    } else {
      _controllerDocument.load(
        data,
        parseNestedJsonStrings: _config.nestedJsonStrings,
      );
    }
  }

  void _loadLocalDataset(int index) {
    final dataset = exampleDatasets[index];
    final Object? data;
    if (dataset.isCustom) {
      data = jsonDecode(_customJsonText);
    } else {
      data = dataset.localBuilder?.call();
    }
    unawaited(_installData(data));
  }

  Future<void> _selectDataset(int index) async {
    final request = ++_datasetRequest;
    _customSearchController.clear();
    _controller.clearSearch();
    setState(() {
      _config = _config.copyWith(datasetIndex: index);
      _remoteError = null;
      _remoteStat = null;
      _jsonPathStatus = null;
    });

    final dataset = exampleDatasets[index];
    if (dataset.url == null) {
      setState(() => _remoteLoading = false);
      _loadLocalDataset(index);
      return;
    }

    setState(() => _remoteLoading = true);
    final watch = Stopwatch()..start();
    try {
      final response = await http
          .get(Uri.parse(dataset.url!))
          .timeout(const Duration(seconds: 25));
      if (!mounted || request != _datasetRequest) return;
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      watch.stop();
      final kb = response.bodyBytes.length / 1024;
      setState(() {
        _remoteLoading = false;
        _remoteStat =
            '${kb.toStringAsFixed(1)} KB in ${watch.elapsedMilliseconds} ms';
      });
      await _installData(decoded);
    } catch (error) {
      if (!mounted || request != _datasetRequest) return;
      setState(() {
        _remoteLoading = false;
        _remoteError = error.toString();
      });
    }
  }

  void _updateConfig(ExampleConfig next) {
    final reloadIsolate = next.parseInIsolate != _config.parseInIsolate;
    final reloadNested = next.nestedJsonStrings != _config.nestedJsonStrings;
    if (next.chunkedRows != _config.chunkedRows) {
      _controller.chunkSize = next.chunkedRows ? 100 : null;
    }
    if (next.validateSchema != _config.validateSchema) {
      _controllerDocument.schema = next.validateSchema ? _demoSchema : null;
    }
    setState(() => _config = next);
    if ((reloadIsolate || reloadNested) && _activeData != null) {
      unawaited(_installData(_activeData));
    }
  }

  void _runJsonPath(String expression) {
    final query = expression.trim();
    if (query.isEmpty) return;
    try {
      final matches = _controller.queryJsonPath(query);
      if (matches.isNotEmpty) {
        if (_editor.mode != JsonEditorMode.tree) {
          _editor.requestMode(JsonEditorMode.tree);
        }
        _controller.revealNode(matches.first);
      }
      setState(() {
        _jsonPathStatus = matches.isEmpty
            ? 'No nodes matched "$query"'
            : 'Matched ${matches.length} node(s); revealed ${matches.first.path}';
      });
    } on FormatException catch (error) {
      setState(() => _jsonPathStatus = 'Error: ${error.message}');
    }
  }

  Future<void> _openCustomJsonEditor() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _CustomJsonDialog(initialText: _customJsonText),
    );

    if (result == null || !mounted) return;
    _customJsonText = result;
    final customIndex = exampleDatasets.indexWhere((d) => d.isCustom);
    setState(() {
      _config = _config.copyWith(datasetIndex: customIndex);
      _remoteError = null;
      _remoteStat = null;
    });
    await _installData(jsonDecode(result));
  }

  JsonTreeFormat get _treeFormat => JsonTreeFormat(
    showBrackets: _config.showBrackets,
    showArrayIndices: _config.showArrayIndices,
    quoteKeys: _config.quoteKeys,
    rootLabel: _config.showRootLabel ? 'root' : null,
  );

  JsonEditorStyle _buildStyle(BuildContext context) {
    final baseMetrics = JsonEditorMetrics.fromSize(context, _config.size);
    final metrics = baseMetrics.copyWith(fontSize: _config.fontSize);
    final guides = JsonEditorGuideStyle(
      visible: _config.showGuides,
      pattern: _config.guidePattern,
      layout: _config.guideLayout,
    );
    final tokenStyles = JsonEditorTokenStyles(
      key: _config.boldKeys
          ? const TextStyle(fontWeight: FontWeight.bold)
          : null,
    );

    final highlight = _highlightThemes[_config.themeName];
    if (highlight != null) {
      return JsonEditorStyle.fromHighlightTheme(
        highlight,
        metrics: metrics,
        guides: guides,
        tokenStyles: tokenStyles,
        selectionIndicator: _config.selectionIndicator,
      );
    }
    return JsonEditorStyle.fromColorScheme(
      Theme.of(context).colorScheme,
      metrics: metrics,
      guides: guides,
      tokenStyles: tokenStyles,
      selectionIndicator: _config.selectionIndicator,
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1400),
        ),
      );
  }

  void _openMobileControlsSheet() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.94,
          builder: (context, scrollController) => StatefulBuilder(
            builder: (context, setModalState) => ControlsPanel(
              config: _config,
              themeNames: _themeNames,
              controller: _controller,
              mode: _editor.mode,
              jsonPathController: _jsonPathController,
              jsonPathStatus: _jsonPathStatus,
              remoteLoading: _remoteLoading,
              remoteError: _remoteError,
              remoteStat: _remoteStat,
              scrollController: scrollController,
              onConfigChanged: (next) {
                _updateConfig(next);
                setModalState(() {});
              },
              onDatasetSelected: (index) {
                unawaited(_selectDataset(index));
                setModalState(() {});
              },
              onEditCustomJson: () {
                Navigator.pop(sheetContext);
                unawaited(_openCustomJsonEditor());
              },
              onRunJsonPath: (expr) {
                _runJsonPath(expr);
                setModalState(() {});
              },
            ),
          ),
        ),
      ),
    );
  }

  JsonEditorValueDisplay? _buildValueDisplay(
    BuildContext context,
    JsonEditorValueDetails details,
  ) {
    if (!_config.enableValueDisplay) return null;
    final node = details.node;
    final style = details.style;
    final borderColor = (style.palette.foreground ?? style.palette.bracket)
        .withValues(alpha: 0.4);

    if (node.kind == JsonNodeKind.string) {
      final raw = node.value as String?;
      if (raw == null || !_hexColorPattern.hasMatch(raw)) return null;
      final parsed = _parseHexColor(raw);
      if (parsed == null) return null;
      final swatchSize = (details.fontSize * 0.85).clamp(
        10.0,
        details.rowHeight - 4,
      );
      return JsonEditorValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: swatchSize,
            height: swatchSize,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: BoxDecoration(
              color: parsed,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: borderColor),
            ),
          ),
        ),
      );
    }

    if (node.kind == JsonNodeKind.boolean) {
      final value = node.value == true;
      return JsonEditorValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Icon(
              value
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: details.fontSize,
              color: value ? style.palette.boolean : style.palette.bracket,
            ),
          ),
        ),
      );
    }

    return null;
  }

  static Color? _parseHexColor(String value) {
    final hex = value.substring(1);
    final normalized = hex.length == 6 ? 'FF$hex' : hex;
    final intValue = int.tryParse(normalized, radix: 16);
    return intValue == null ? null : Color(intValue);
  }

  Widget _buildCustomSearchBar(JsonTreeSearchBarDetails details) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final options = JsonSearchOptions(
          caseSensitive: _customCase,
          regex: _customRegex,
          wholeWord: _customWholeWord,
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _customSearchController,
                focusNode: details.focusNode,
                decoration: InputDecoration(
                  hintText: 'Custom search bar…',
                  isDense: true,
                  prefixIcon: const Icon(Icons.manage_search_rounded),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_controller.hasSearchQuery)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            _controller.visibleMatchCount == 0
                                ? '0'
                                : '${_controller.currentMatchIndex + 1}/${_controller.visibleMatchCount}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      if (_customSearchController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _customSearchController.clear();
                            _controller.clearSearch();
                          },
                        ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (value) =>
                    _controller.searchDebounced(value, options: options),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  FilterChip(
                    label: const Text('Aa'),
                    selected: _customCase,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) {
                      setState(() => _customCase = v);
                      _controller.search(
                        _customSearchController.text,
                        options: options.copyWith(caseSensitive: v),
                      );
                    },
                  ),
                  FilterChip(
                    label: const Text('.*'),
                    selected: _customRegex,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) {
                      setState(() => _customRegex = v);
                      _controller.search(
                        _customSearchController.text,
                        options: options.copyWith(regex: v),
                      );
                    },
                  ),
                  FilterChip(
                    label: const Text('Word'),
                    selected: _customWholeWord,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) {
                      setState(() => _customWholeWord = v);
                      _controller.search(
                        _customSearchController.text,
                        options: options.copyWith(wholeWord: v),
                      );
                    },
                  ),
                  FilterChip(
                    label: const Text('Filter'),
                    selected: _controller.filterToMatches,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => _controller.filterToMatches = v,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<JsonEditorMode>(
      valueListenable: _editor.modeListenable,
      builder: (context, _, _) => _buildShowcase(context),
    );
  }

  Widget _buildShowcase(BuildContext context) {
    final style = _buildStyle(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;
        final toggle = JsonModeToggle.controlled(controller: _editor);
        final inTree = _editor.mode == JsonEditorMode.tree;
        final treePane = Column(
          children: [
            if (!isWide)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: toggle,
              ),
            Expanded(
              child: Directionality(
                textDirection: _config.rtl
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: JsonEditor.controlled(
                  controller: _editor,
                  style: style,
                  readOnly: !_config.editable,
                  showModeToggle: false,
                  showSearchBar: _showSearchBar,
                  showStatusBar: _config.showStatusBar,
                  treeSearchBarBuilder: _config.useBuiltInSearchBar
                      ? null
                      : (context, details, defaultSearchBar) =>
                            _buildCustomSearchBar(details),
                  toolbarBuilder: (context, details, defaultToolbar) =>
                      JsonEditorToolbar(
                        document: details.document,
                        readOnly: details.readOnly,
                        commands: details.commands,
                        canUndo: details.canUndo,
                        canRedo: details.canRedo,
                        onUndo: details.undo,
                        onRedo: details.redo,
                        isDirty: details.isDirty,
                        statusMessage: details.statusMessage,
                        style: details.style,
                        strings: details.strings,
                        trailing: [
                          if (details.isDirty)
                            TextButton.icon(
                              onPressed: () {
                                details.markClean();
                                _showSnack('Changes saved');
                              },
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: const Text('Save'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                minimumSize: const Size(0, 28),
                              ),
                            ),
                        ],
                      ),
                  onSearchVisibilityChanged: (visible) {
                    if (!visible) _customSearchController.clear();
                    setState(() => _showSearchBar = visible);
                  },
                  treeOptions: JsonTreeOptions(
                    format: _treeFormat,
                    indentWidth: _config.treeIndentWidth == 0
                        ? null
                        : _config.treeIndentWidth,
                    valueTyping: _config.valueTyping,
                    editorPresentation: _config.editorPresentation,
                    enableSelection: _config.enableSelection,
                    selectionBarPlacement: _config.selectionBarPlacement,
                    enableTextSelection: _config.enableTextSelection,
                    showSearchMarkers: _config.showMarkers,
                    rowActionsVisibility: _config.rowActionsVisibility,
                    selectOnRowTap: _config.selectOnRowTap,
                    copyIndent: _config.prettyPrintCopy ? '  ' : null,
                    valueBuilder: _config.enableValueDisplay
                        ? _buildValueDisplay
                        : null,
                    copyPathFormats: _config.copyPathFormats,
                    showStickyParents: _config.showStickyParents,
                    valueOverflow: _config.scrollValues
                        ? JsonTreeValueOverflow.scroll
                        : JsonTreeValueOverflow.ellipsis,
                    onLinkTap: (url) => _showSnack('Link tapped: $url'),
                  ),
                  codeOptions: JsonCodeOptions(
                    indentSpaces: _config.codeIndentSpaces,
                    showIndentGuides: _config.codeShowGuides,
                    indentGuideStyle: JsonEditorGuideStyle(
                      pattern: _config.guidePattern,
                      width: 1.2,
                    ),
                    autoIndent: _config.codeAutoIndent,
                    tabIndents: _config.codeTabIndents,
                  ),
                  tableOptions: JsonTableOptions(
                    flattenNested: _config.flattenNested,
                    enableRowSelection: _config.enableTableRowSelection,
                    copyIndent: _config.prettyPrintCopy ? '  ' : null,
                    copyPathFormats: _config.copyPathFormats,
                    selectionBarPlacement: _config.selectionBarPlacement,
                    valueTyping: _config.valueTyping,
                    valueBuilder: _config.enableValueDisplay
                        ? _buildValueDisplay
                        : null,
                  ),
                ),
              ),
            ),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: isWide
                ? Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'JsonTree',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Chip(
                          label: Text(
                            exampleDatasets[_config.datasetIndex].label,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(width: 20),
                      Flexible(flex: 3, child: toggle),
                    ],
                  )
                : const Text('JsonTree', overflow: TextOverflow.ellipsis),
            actions: [
              if (inTree)
                IconButton(
                  icon: Icon(
                    _showSearchBar ? Icons.search_off_rounded : Icons.search,
                  ),
                  tooltip: _showSearchBar
                      ? 'Hide Search (Ctrl+F)'
                      : 'Show Search (Ctrl+F)',
                  onPressed: () {
                    final next = !_showSearchBar;
                    if (!next) _customSearchController.clear();
                    setState(() => _showSearchBar = next);
                  },
                ),
              IconButton(
                icon: const Icon(Icons.edit_note_rounded),
                tooltip: 'Edit Custom JSON',
                onPressed: _openCustomJsonEditor,
              ),
              if (inTree)
                ListenableBuilder(
                  listenable: _controller.expansionListenable,
                  builder: (context, _) {
                    final expanded = _controller.areAllExpanded;
                    return IconButton(
                      icon: Icon(
                        expanded ? Icons.unfold_less : Icons.unfold_more,
                      ),
                      tooltip: expanded ? 'Collapse All' : 'Expand All',
                      onPressed: _controller.toggleExpandAll,
                    );
                  },
                ),
              IconButton(
                icon: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
                tooltip: 'Toggle Light / Dark Theme',
                onPressed: () => widget.onThemeModeChanged(
                  isDark ? ThemeMode.light : ThemeMode.dark,
                ),
              ),
              IconButton(
                icon: Icon(
                  isWide
                      ? (_sidebarVisible
                            ? Icons.view_sidebar
                            : Icons.view_sidebar_outlined)
                      : Icons.tune_rounded,
                ),
                tooltip: 'Customize',
                onPressed: isWide
                    ? () => setState(() => _sidebarVisible = !_sidebarVisible)
                    : _openMobileControlsSheet,
              ),
            ],
          ),
          body: isWide
              ? Row(
                  children: [
                    Expanded(child: treePane),
                    if (_sidebarVisible) ...[
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 320,
                        child: ControlsPanel(
                          config: _config,
                          themeNames: _themeNames,
                          controller: _controller,
                          mode: _editor.mode,
                          jsonPathController: _jsonPathController,
                          jsonPathStatus: _jsonPathStatus,
                          remoteLoading: _remoteLoading,
                          remoteError: _remoteError,
                          remoteStat: _remoteStat,
                          onConfigChanged: _updateConfig,
                          onDatasetSelected: _selectDataset,
                          onEditCustomJson: _openCustomJsonEditor,
                          onRunJsonPath: _runJsonPath,
                        ),
                      ),
                    ],
                  ],
                )
              : treePane,
        );
      },
    );
  }
}

class _CustomJsonDialog extends StatefulWidget {
  const _CustomJsonDialog({required this.initialText});

  final String initialText;

  @override
  State<_CustomJsonDialog> createState() => _CustomJsonDialogState();
}

class _CustomJsonDialogState extends State<_CustomJsonDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  String? _parseError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _format() {
    try {
      final parsed = jsonDecode(_controller.text);
      _controller.text = const JsonEncoder.withIndent('  ').convert(parsed);
      setState(() => _parseError = null);
    } on FormatException catch (error) {
      setState(() => _parseError = error.message);
    }
  }

  void _apply() {
    try {
      jsonDecode(_controller.text);
      Navigator.pop(context, _controller.text);
    } on FormatException catch (error) {
      setState(() => _parseError = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit JSON Payload'),
      content: SizedBox(
        width: 520,
        height: 260,
        child: TextField(
          controller: _controller,
          expands: true,
          maxLines: null,
          minLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            errorText: _parseError,
            hintText: '{"key": "value"}',
          ),
          onChanged: (_) {
            if (_parseError != null) setState(() => _parseError = null);
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _format, child: const Text('Format')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _apply, child: const Text('Apply')),
      ],
    );
  }
}
