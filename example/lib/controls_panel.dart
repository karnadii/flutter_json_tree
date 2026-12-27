import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

import 'sample_datasets.dart';

/// Immutable configuration state for the example app.
class ExampleConfig {
  /// Creates a configuration snapshot.
  const ExampleConfig({
    this.datasetIndex = 0,
    this.themeName = 'System (Adaptive)',
    this.size = JsonEditorSize.adaptive,
    this.fontSize = 14,
    this.guidePattern = JsonEditorGuidePattern.dashed,
    this.guideLayout = JsonEditorGuideLayout.code,
    this.selectionIndicator = JsonEditorSelectionIndicator.highlight,
    this.selectionBarPlacement = JsonEditorSelectionBarPlacement.toolbar,
    this.showGuides = true,
    this.showBrackets = true,
    this.showArrayIndices = true,
    this.quoteKeys = false,
    this.showRootLabel = false,
    this.rtl = false,
    this.useBuiltInSearchBar = true,
    this.enableSelection = true,
    this.enableTextSelection = false,
    this.showStatusBar = true,
    this.showMarkers = true,
    this.prettyPrintCopy = true,
    this.enableValueDisplay = true,
    this.boldKeys = false,
    this.parseInIsolate = false,
    this.rowActionsVisibility = JsonEditorRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.copyPathJavaScript = false,
    this.copyPathJq = false,
    this.showStickyParents = false,
    this.scrollValues = false,
    this.editable = false,
    this.valueTyping = JsonValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.nestedJsonStrings = false,
    this.chunkedRows = false,
    this.validateSchema = false,
    this.codeIndentSpaces = 2,
    this.codeShowGuides = true,
    this.codeAutoIndent = true,
    this.codeTabIndents = false,
    this.codeLineNumbers = true,
    this.codeFolding = true,
    this.codeAutoApply = false,
    this.flattenNested = true,
    this.enableTableRowSelection = true,
    this.tableColumnWidth = 160,
    this.treeIndentWidth = 0,
    this.customChrome = false,
  });

  /// Selected index in [exampleDatasets].
  final int datasetIndex;

  /// Selected palette preset name.
  final String themeName;

  /// Overall size preset.
  final JsonEditorSize size;

  /// Base tree font size.
  final double fontSize;

  /// Active indent guide line pattern.
  final JsonEditorGuidePattern guidePattern;

  /// Structural indentation guide layout (`code` scope vs folder `tree`).
  final JsonEditorGuideLayout guideLayout;

  /// Visual indicator style used for selected rows.
  final JsonEditorSelectionIndicator selectionIndicator;

  /// Placement of the built-in selection action bar.
  final JsonEditorSelectionBarPlacement selectionBarPlacement;

  /// Whether indent guides are painted.
  final bool showGuides;

  /// Whether `{}` and `[]` brackets are shown.
  final bool showBrackets;

  /// Whether `[index]` labels are shown on array items.
  final bool showArrayIndices;

  /// Whether object keys are wrapped in double quotes.
  final bool quoteKeys;

  /// Whether the root node displays a `'root'` label prefix.
  final bool showRootLabel;

  /// Whether the tree is previewed in RTL direction.
  final bool rtl;

  /// Whether the built-in `JsonTreeSearchBar` is shown instead of a custom bar.
  final bool useBuiltInSearchBar;

  /// Whether multi-row selection is enabled.
  final bool enableSelection;

  /// Whether keys and values support freeform text selection.
  final bool enableTextSelection;

  /// Whether the breadcrumb footer is shown.
  final bool showStatusBar;

  /// Whether scrollbar search markers are shown.
  final bool showMarkers;

  /// Whether copied JSON uses two-space indentation.
  final bool prettyPrintCopy;

  /// Whether `#RRGGBB` strings and booleans render decorated values via
  /// `valueBuilder`.
  final bool enableValueDisplay;

  /// Whether object keys render in bold via `JsonEditorTokenStyles`.
  final bool boldKeys;

  /// Whether dataset loads run in a background isolate.
  final bool parseInIsolate;

  /// When row overlay actions are shown.
  final JsonEditorRowActionsVisibility rowActionsVisibility;

  /// Whether tapping a row toggles selection instead of expanding.
  final bool selectOnRowTap;

  /// Whether the JavaScript accessor format is offered when copying a path.
  final bool copyPathJavaScript;

  /// Whether the jq filter format is offered when copying a path.
  final bool copyPathJq;

  /// Whether ancestor collection rows stay pinned while scrolling.
  final bool showStickyParents;

  /// Whether long values scroll horizontally instead of ellipsizing.
  final bool scrollValues;

  /// Whether the tree is editable instead of read-only.
  final bool editable;

  /// How inline editor drafts are converted to JSON values.
  final JsonValueTyping valueTyping;

  /// Where edits are presented (inline, modal, or auto).
  final JsonTreeEditorPresentation editorPresentation;

  /// Whether JSON-encoded strings expand into nested-JSON children.
  final bool nestedJsonStrings;

  /// Whether large collections render chunked range rows.
  final bool chunkedRows;

  /// Whether the document is validated against the demo schema.
  final bool validateSchema;

  /// Spaces per indent level in Code mode (2 or 4 quick choices).
  final int codeIndentSpaces;

  /// Whether Code mode paints vertical indent guides.
  final bool codeShowGuides;

  /// Whether Enter auto-indents in Code mode.
  final bool codeAutoIndent;

  /// Whether Tab/Shift+Tab indent and outdent in Code mode.
  final bool codeTabIndents;

  /// Whether whole-row selection is enabled in Table mode.
  final bool enableTableRowSelection;

  /// Whether nested objects/arrays flatten into leaf columns in Table mode.
  final bool flattenNested;

  /// Whether Code shows line numbers.
  final bool codeLineNumbers;

  /// Whether objects and arrays can be folded in Code.
  final bool codeFolding;

  /// Whether typing in Code reaches the document without Apply.
  final bool codeAutoApply;

  /// Width of each Table column in logical pixels.
  final double tableColumnWidth;

  /// Tree indent width in logical pixels; 0 means the size preset.
  final double treeIndentWidth;

  /// Whether every built-in bar is hidden and the showcase drives the
  /// editor through the public session/controller API instead.
  final bool customChrome;

  /// Path formats passed to `JsonTree.copyPathFormats`.
  ///
  /// JSONPath is always first, so it stays the default copy format.
  List<JsonPathFormat> get copyPathFormats => [
    JsonPathFormat.jsonPath,
    if (copyPathJavaScript) JsonPathFormat.javaScript,
    if (copyPathJq) JsonPathFormat.jq,
  ];

  /// Returns a copy with selected properties replaced.
  ExampleConfig copyWith({
    int? datasetIndex,
    String? themeName,
    JsonEditorSize? size,
    double? fontSize,
    JsonEditorGuidePattern? guidePattern,
    JsonEditorGuideLayout? guideLayout,
    JsonEditorSelectionIndicator? selectionIndicator,
    JsonEditorSelectionBarPlacement? selectionBarPlacement,
    bool? showGuides,
    bool? showBrackets,
    bool? showArrayIndices,
    bool? quoteKeys,
    bool? showRootLabel,
    bool? rtl,
    bool? useBuiltInSearchBar,
    bool? enableSelection,
    bool? enableTextSelection,
    bool? showStatusBar,
    bool? showMarkers,
    bool? prettyPrintCopy,
    bool? enableValueDisplay,
    bool? boldKeys,
    bool? parseInIsolate,
    JsonEditorRowActionsVisibility? rowActionsVisibility,
    bool? selectOnRowTap,
    bool? copyPathJavaScript,
    bool? copyPathJq,
    bool? showStickyParents,
    bool? scrollValues,
    bool? editable,
    JsonValueTyping? valueTyping,
    JsonTreeEditorPresentation? editorPresentation,
    bool? nestedJsonStrings,
    bool? chunkedRows,
    bool? validateSchema,
    int? codeIndentSpaces,
    bool? codeShowGuides,
    bool? codeAutoIndent,
    bool? codeTabIndents,
    bool? codeLineNumbers,
    bool? codeFolding,
    bool? codeAutoApply,
    bool? enableTableRowSelection,
    double? tableColumnWidth,
    bool? flattenNested,
    double? treeIndentWidth,
    bool? customChrome,
  }) {
    return ExampleConfig(
      datasetIndex: datasetIndex ?? this.datasetIndex,
      themeName: themeName ?? this.themeName,
      size: size ?? this.size,
      fontSize: fontSize ?? this.fontSize,
      guidePattern: guidePattern ?? this.guidePattern,
      guideLayout: guideLayout ?? this.guideLayout,
      selectionIndicator: selectionIndicator ?? this.selectionIndicator,
      selectionBarPlacement:
          selectionBarPlacement ?? this.selectionBarPlacement,
      showGuides: showGuides ?? this.showGuides,
      showBrackets: showBrackets ?? this.showBrackets,
      showArrayIndices: showArrayIndices ?? this.showArrayIndices,
      quoteKeys: quoteKeys ?? this.quoteKeys,
      showRootLabel: showRootLabel ?? this.showRootLabel,
      rtl: rtl ?? this.rtl,
      useBuiltInSearchBar: useBuiltInSearchBar ?? this.useBuiltInSearchBar,
      enableSelection: enableSelection ?? this.enableSelection,
      enableTextSelection: enableTextSelection ?? this.enableTextSelection,
      showStatusBar: showStatusBar ?? this.showStatusBar,
      showMarkers: showMarkers ?? this.showMarkers,
      prettyPrintCopy: prettyPrintCopy ?? this.prettyPrintCopy,
      enableValueDisplay: enableValueDisplay ?? this.enableValueDisplay,
      boldKeys: boldKeys ?? this.boldKeys,
      parseInIsolate: parseInIsolate ?? this.parseInIsolate,
      rowActionsVisibility: rowActionsVisibility ?? this.rowActionsVisibility,
      selectOnRowTap: selectOnRowTap ?? this.selectOnRowTap,
      copyPathJavaScript: copyPathJavaScript ?? this.copyPathJavaScript,
      copyPathJq: copyPathJq ?? this.copyPathJq,
      showStickyParents: showStickyParents ?? this.showStickyParents,
      scrollValues: scrollValues ?? this.scrollValues,
      editable: editable ?? this.editable,
      valueTyping: valueTyping ?? this.valueTyping,
      editorPresentation: editorPresentation ?? this.editorPresentation,
      nestedJsonStrings: nestedJsonStrings ?? this.nestedJsonStrings,
      chunkedRows: chunkedRows ?? this.chunkedRows,
      validateSchema: validateSchema ?? this.validateSchema,
      codeIndentSpaces: codeIndentSpaces ?? this.codeIndentSpaces,
      codeShowGuides: codeShowGuides ?? this.codeShowGuides,
      codeAutoIndent: codeAutoIndent ?? this.codeAutoIndent,
      codeTabIndents: codeTabIndents ?? this.codeTabIndents,
      codeLineNumbers: codeLineNumbers ?? this.codeLineNumbers,
      codeFolding: codeFolding ?? this.codeFolding,
      codeAutoApply: codeAutoApply ?? this.codeAutoApply,
      tableColumnWidth: tableColumnWidth ?? this.tableColumnWidth,
      enableTableRowSelection:
          enableTableRowSelection ?? this.enableTableRowSelection,
      flattenNested: flattenNested ?? this.flattenNested,
      treeIndentWidth: treeIndentWidth ?? this.treeIndentWidth,
      customChrome: customChrome ?? this.customChrome,
    );
  }
}

/// Interactive controls sidebar / bottom-sheet content for customizing the
/// showcase `JsonTree`.
class ControlsPanel extends StatelessWidget {
  /// Creates a controls panel.
  const ControlsPanel({
    super.key,
    required this.config,
    required this.themeNames,
    required this.controller,
    required this.jsonPathController,
    required this.jsonPathStatus,
    required this.remoteLoading,
    required this.remoteError,
    required this.remoteStat,
    required this.onConfigChanged,
    required this.onDatasetSelected,
    required this.onEditCustomJson,
    required this.onRunJsonPath,
    required this.mode,
    this.scrollController,
  });

  /// Current showcase settings.
  final ExampleConfig config;

  /// Available theme preset names.
  final List<String> themeNames;

  /// Tree controller for expansion and node counts.
  final JsonTreeSession controller;

  /// Text controller for JSONPath input.
  final TextEditingController jsonPathController;

  /// Result summary for the latest JSONPath query.
  final String? jsonPathStatus;

  /// Whether a remote dataset fetch is in progress.
  final bool remoteLoading;

  /// Latest remote fetch error, if any.
  final String? remoteError;

  /// Latest remote fetch size/latency summary.
  final String? remoteStat;

  /// Called when non-dataset settings change.
  final ValueChanged<ExampleConfig> onConfigChanged;

  /// Called when a dataset is picked.
  final ValueChanged<int> onDatasetSelected;

  /// Opens the custom JSON editor.
  final VoidCallback onEditCustomJson;

  /// Runs and reveals a JSONPath expression.
  final ValueChanged<String> onRunJsonPath;

  /// Optional scroll controller (used inside modal bottom sheets).
  final ScrollController? scrollController;

  /// The active editor mode; only controls affecting it are shown.
  final JsonEditorMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dataset = exampleDatasets[config.datasetIndex];

    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(label: 'Dataset', icon: Icons.data_object_rounded),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: config.datasetIndex,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            items: [
              for (var i = 0; i < exampleDatasets.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    exampleDatasets[i].label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) onDatasetSelected(value);
            },
          ),
          const SizedBox(height: 6),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final status = remoteError ?? remoteStat;
              return Row(
                children: [
                  if (remoteLoading) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      [
                        dataset.subtitle,
                        if (!remoteLoading)
                          '${controller.allNodes.length} rows',
                        ?status,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: remoteError != null
                            ? colors.error
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (dataset.isCustom)
                    TextButton.icon(
                      onPressed: onEditCustomJson,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                    ),
                ],
              );
            },
          ),
          const Divider(height: 24),
          _SectionTitle(label: 'JSONPath Explorer', icon: Icons.route_rounded),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: jsonPathController,
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: r'e.g. $.contributors[*].name',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                  onSubmitted: onRunJsonPath,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => onRunJsonPath(jsonPathController.text),
                child: const Text('Reveal'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final expr in sampleJsonPaths)
                ActionChip(
                  label: Text(expr, style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    jsonPathController.text = expr;
                    onRunJsonPath(expr);
                  },
                ),
            ],
          ),
          if (jsonPathStatus != null) ...[
            const SizedBox(height: 6),
            Text(
              jsonPathStatus!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: jsonPathStatus!.startsWith('Error')
                    ? colors.error
                    : colors.primary,
              ),
            ),
          ],
          const Divider(height: 24),
          _SectionTitle(label: 'Presets', icon: Icons.auto_awesome_rounded),
          const SizedBox(height: 8),
          _presetRow(theme),
          const SizedBox(height: 6),
          Text(
            _presetDescription(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const Divider(height: 24),
          _SectionTitle(label: 'Appearance', icon: Icons.palette_outlined),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: config.themeName,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            items: [
              for (final name in themeNames)
                DropdownMenuItem(
                  value: name,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                onConfigChanged(config.copyWith(themeName: value));
              }
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in const <(JsonEditorSize, String)>[
                (JsonEditorSize.adaptive, 'Auto'),
                (JsonEditorSize.xs, 'XS'),
                (JsonEditorSize.sm, 'SM'),
                (JsonEditorSize.md, 'MD'),
                (JsonEditorSize.lg, 'LG'),
              ])
                ChoiceChip(
                  label: Text(option.$2),
                  selected: config.size == option.$1,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    if (selected) {
                      onConfigChanged(config.copyWith(size: option.$1));
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('Font ${config.fontSize.toInt()}px'),
              Expanded(
                child: Slider(
                  value: config.fontSize,
                  min: 11,
                  max: 22,
                  divisions: 11,
                  onChanged: (value) =>
                      onConfigChanged(config.copyWith(fontSize: value)),
                ),
              ),
            ],
          ),
          if (mode == JsonEditorMode.tree) ...[
            const Divider(height: 24),
            _SectionTitle(
              label: 'Navigation',
              icon: Icons.account_tree_outlined,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final depth in [1, 2, 3])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => controller.collapseToDepth(depth),
                    child: Text('Depth $depth'),
                  ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: controller.expandAll,
                  child: const Text('Expand All'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: controller.collapseAll,
                  child: const Text('Collapse All'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _fieldLabel(context, 'Tree indent width'),
            _segmented<double>(
              const [(0, 'Auto'), (12, '12'), (16, '16'), (24, '24')],
              config.treeIndentWidth,
              (v) => onConfigChanged(config.copyWith(treeIndentWidth: v)),
            ),
            const SizedBox(height: 16),
          ],
          if (mode == JsonEditorMode.code) ...[
            _controlCard(
              context,
              title: 'Code',
              icon: Icons.code_rounded,
              children: [
                _fieldLabel(context, 'Indent spaces'),
                _segmented<int>(
                  const [(2, '2 spaces'), (4, '4 spaces')],
                  config.codeIndentSpaces,
                  (v) => onConfigChanged(config.copyWith(codeIndentSpaces: v)),
                ),
                const SizedBox(height: 8),
                _switchRow(
                  context,
                  'Indent guides',
                  'Vertical lines aligned with leading whitespace',
                  config.codeShowGuides,
                  (v) => onConfigChanged(config.copyWith(codeShowGuides: v)),
                ),
                _switchRow(
                  context,
                  'Line numbers',
                  'A number beside each line',
                  config.codeLineNumbers,
                  (v) => onConfigChanged(config.copyWith(codeLineNumbers: v)),
                ),
                _switchRow(
                  context,
                  'Folding',
                  'Fold objects and arrays from the gutter or the toolbar',
                  config.codeFolding,
                  (v) => onConfigChanged(config.copyWith(codeFolding: v)),
                ),
                _switchRow(
                  context,
                  'Apply while typing',
                  'Changes reach the document after a short pause',
                  config.codeAutoApply,
                  (v) => onConfigChanged(config.copyWith(codeAutoApply: v)),
                ),
                _switchRow(
                  context,
                  'Auto-indent on Enter',
                  'Carry indentation; add a level after { or [',
                  config.codeAutoIndent,
                  (v) => onConfigChanged(config.copyWith(codeAutoIndent: v)),
                ),
                _switchRow(
                  context,
                  'Tab indents',
                  'Tab/Shift+Tab indent lines instead of moving focus (Escape leaves the editor)',
                  config.codeTabIndents,
                  (v) => onConfigChanged(config.copyWith(codeTabIndents: v)),
                ),
                const SizedBox(height: 8),
                Text(
                  'Code indentation is independent of tree spacing and of '
                  'structured-copy indentation.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (mode == JsonEditorMode.table) ...[
            _controlCard(
              context,
              title: 'Table',
              icon: Icons.table_chart_outlined,
              children: [
                _switchRow(
                  context,
                  'Flatten nested values',
                  'Expand nested objects/arrays into leaf columns',
                  config.flattenNested,
                  (v) => onConfigChanged(config.copyWith(flattenNested: v)),
                ),
                const SizedBox(height: 8),
                _fieldLabel(context, 'Column width'),
                _segmented<double>(
                  const [(110, 'Narrow'), (160, 'Default'), (240, 'Wide')],
                  config.tableColumnWidth,
                  (v) => onConfigChanged(config.copyWith(tableColumnWidth: v)),
                ),
                const SizedBox(height: 4),
                _switchRow(
                  context,
                  'Row selection',
                  'Multi-row selection with copy/duplicate/remove actions',
                  config.enableTableRowSelection,
                  (v) => onConfigChanged(
                    config.copyWith(enableTableRowSelection: v),
                  ),
                ),
                if (config.enableTableRowSelection) ...[
                  const SizedBox(height: 8),
                  _fieldLabel(context, 'Selection style'),
                  _segmented<JsonEditorSelectionIndicator>(
                    const [
                      (JsonEditorSelectionIndicator.highlight, 'Highlight'),
                      (JsonEditorSelectionIndicator.checkbox, 'Checkbox'),
                    ],
                    config.selectionIndicator,
                    (v) =>
                        onConfigChanged(config.copyWith(selectionIndicator: v)),
                  ),
                  const SizedBox(height: 8),
                  _fieldLabel(context, 'Selection bar'),
                  _segmented<JsonEditorSelectionBarPlacement>(
                    const [
                      (JsonEditorSelectionBarPlacement.toolbar, 'Toolbar'),
                      (JsonEditorSelectionBarPlacement.docked, 'Docked'),
                      (JsonEditorSelectionBarPlacement.floating, 'Floating'),
                    ],
                    config.selectionBarPlacement,
                    (v) => onConfigChanged(
                      config.copyWith(selectionBarPlacement: v),
                    ),
                  ),
                  _switchRow(
                    context,
                    'Tap row to select',
                    'Tapping a row toggles selection instead of editing a cell',
                    config.selectOnRowTap,
                    (v) => onConfigChanged(config.copyWith(selectOnRowTap: v)),
                  ),
                  const SizedBox(height: 4),
                ],
                const SizedBox(height: 4),
                Text(
                  'Pick the target array in the table toolbar when a '
                  'document has several arrays of objects. Copy indentation '
                  'and path formats follow the shared Tree/Table copy '
                  'settings.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _controlCard(
            context,
            title: 'Display',
            icon: Icons.visibility_outlined,
            children: [
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Indent guides',
                  'Vertical lines showing nesting structure',
                  config.showGuides,
                  (v) => onConfigChanged(config.copyWith(showGuides: v)),
                ),
              if (config.showGuides) ...[
                _fieldLabel(context, 'Guide style'),
                _segmented<JsonEditorGuidePattern>(
                  const [
                    (JsonEditorGuidePattern.solid, 'Solid'),
                    (JsonEditorGuidePattern.dashed, 'Dash'),
                    (JsonEditorGuidePattern.dotted, 'Dot'),
                  ],
                  config.guidePattern,
                  (v) => onConfigChanged(config.copyWith(guidePattern: v)),
                ),
                const SizedBox(height: 8),
                _segmented<JsonEditorGuideLayout>(
                  const [
                    (JsonEditorGuideLayout.code, 'Code Guides'),
                    (JsonEditorGuideLayout.tree, 'Folder Tree'),
                  ],
                  config.guideLayout,
                  (v) => onConfigChanged(config.copyWith(guideLayout: v)),
                ),
              ],
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Brackets',
                  'Show { } and [ ] rows',
                  config.showBrackets,
                  (v) => onConfigChanged(config.copyWith(showBrackets: v)),
                ),
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Array indices',
                  'Prefix elements with their [i] index',
                  config.showArrayIndices,
                  (v) => onConfigChanged(config.copyWith(showArrayIndices: v)),
                ),
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Quoted keys',
                  'Wrap object keys in double quotes',
                  config.quoteKeys,
                  (v) => onConfigChanged(config.copyWith(quoteKeys: v)),
                ),
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Root label',
                  'Show a label on the root row',
                  config.showRootLabel,
                  (v) => onConfigChanged(config.copyWith(showRootLabel: v)),
                ),
              _switchRow(
                context,
                'Rich values',
                'Color swatches for hex strings, toggles for booleans',
                config.enableValueDisplay,
                (v) => onConfigChanged(config.copyWith(enableValueDisplay: v)),
              ),
              _switchRow(
                context,
                'Bold keys',
                'Emphasize object keys',
                config.boldKeys,
                (v) => onConfigChanged(config.copyWith(boldKeys: v)),
              ),
              if (mode == JsonEditorMode.tree)
                _switchRow(
                  context,
                  'Scroll long values',
                  'Let long values scroll sideways instead of truncating',
                  config.scrollValues,
                  (v) => onConfigChanged(config.copyWith(scrollValues: v)),
                ),
              _switchRow(
                context,
                'Right-to-left',
                'Mirror the layout for RTL languages',
                config.rtl,
                (v) => onConfigChanged(config.copyWith(rtl: v)),
              ),
            ],
          ),
          if (mode == JsonEditorMode.tree) ...[
            const SizedBox(height: 12),
            _controlCard(
              context,
              title: 'Selection & taps',
              icon: Icons.check_box_outlined,
              children: [
                _switchRow(
                  context,
                  'Selection',
                  'Multi-row selection with copy actions',
                  config.enableSelection,
                  (v) => onConfigChanged(config.copyWith(enableSelection: v)),
                ),
                if (config.enableSelection) ...[
                  _fieldLabel(context, 'Selection style'),
                  _segmented<JsonEditorSelectionIndicator>(
                    const [
                      (JsonEditorSelectionIndicator.highlight, 'Highlight'),
                      (JsonEditorSelectionIndicator.checkbox, 'Checkbox'),
                    ],
                    config.selectionIndicator,
                    (v) =>
                        onConfigChanged(config.copyWith(selectionIndicator: v)),
                  ),
                  const SizedBox(height: 8),
                  _fieldLabel(context, 'Selection bar'),
                  _segmented<JsonEditorSelectionBarPlacement>(
                    const [
                      (JsonEditorSelectionBarPlacement.toolbar, 'Toolbar'),
                      (JsonEditorSelectionBarPlacement.docked, 'Docked'),
                      (JsonEditorSelectionBarPlacement.floating, 'Floating'),
                    ],
                    config.selectionBarPlacement,
                    (v) => onConfigChanged(
                      config.copyWith(selectionBarPlacement: v),
                    ),
                  ),
                ],
                _switchRow(
                  context,
                  'Text selection',
                  'Allow copying partial row text',
                  config.enableTextSelection,
                  (v) =>
                      onConfigChanged(config.copyWith(enableTextSelection: v)),
                ),
                _switchRow(
                  context,
                  'Tap row to select',
                  'Tapping a row toggles selection instead of expanding it',
                  config.selectOnRowTap,
                  (v) => onConfigChanged(config.copyWith(selectOnRowTap: v)),
                ),
                _switchRow(
                  context,
                  'Always show row actions',
                  'Keep edit/more buttons visible (touch screens)',
                  config.rowActionsVisibility ==
                      JsonEditorRowActionsVisibility.always,
                  (v) => onConfigChanged(
                    config.copyWith(
                      rowActionsVisibility: v
                          ? JsonEditorRowActionsVisibility.always
                          : JsonEditorRowActionsVisibility.hoverOrFocus,
                    ),
                  ),
                ),
                _switchRow(
                  context,
                  'Sticky parents',
                  'Pin ancestor rows while scrolling deep trees',
                  config.showStickyParents,
                  (v) => onConfigChanged(config.copyWith(showStickyParents: v)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _controlCard(
            context,
            title: 'Custom chrome',
            icon: Icons.web_asset_off_outlined,
            children: [
              _switchRow(
                context,
                'Custom chrome',
                'Hide every built-in bar; drive the editor from the '
                    'showcase toolbar via the public session API',
                config.customChrome,
                (v) => onConfigChanged(config.copyWith(customChrome: v)),
              ),
            ],
          ),
          if (mode == JsonEditorMode.tree) ...[
            const SizedBox(height: 12),
            _controlCard(
              context,
              title: 'Bars, search & copying',
              icon: Icons.web_asset_outlined,
              children: [
                _switchRow(
                  context,
                  'Built-in search bar',
                  'Show the find bar inside the tree',
                  config.useBuiltInSearchBar,
                  (v) =>
                      onConfigChanged(config.copyWith(useBuiltInSearchBar: v)),
                ),
                _switchRow(
                  context,
                  'Search markers',
                  'Dots on the scrollbar for match positions',
                  config.showMarkers,
                  (v) => onConfigChanged(config.copyWith(showMarkers: v)),
                ),
                _switchRow(
                  context,
                  'Status bar',
                  'Path, counts, and position along the bottom',
                  config.showStatusBar,
                  (v) => onConfigChanged(config.copyWith(showStatusBar: v)),
                ),
                _switchRow(
                  context,
                  'Pretty-print copies',
                  'Indent copied JSON with two spaces',
                  config.prettyPrintCopy,
                  (v) => onConfigChanged(config.copyWith(prettyPrintCopy: v)),
                ),
                _switchRow(
                  context,
                  'JavaScript paths',
                  'Also offer data.user.name when copying paths',
                  config.copyPathJavaScript,
                  (v) =>
                      onConfigChanged(config.copyWith(copyPathJavaScript: v)),
                ),
                _switchRow(
                  context,
                  'jq paths',
                  'Also offer .user.name when copying paths',
                  config.copyPathJq,
                  (v) => onConfigChanged(config.copyWith(copyPathJq: v)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _controlCard(
            context,
            title: 'Editing',
            icon: Icons.edit_outlined,
            children: [
              _switchRow(
                context,
                'Editable',
                'Inline and modal editing with undo history',
                config.editable,
                (v) => onConfigChanged(config.copyWith(editable: v)),
              ),
              if (config.editable) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.find_replace_rounded,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Find & Replace lives in the search bar '
                          '(Ctrl+H / Cmd+Option+F).',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                _fieldLabel(context, 'Typed values'),
                _segmented<JsonValueTyping>(
                  const [
                    (JsonValueTyping.preserve, 'Preserve type'),
                    (JsonValueTyping.infer, 'Infer from text'),
                  ],
                  config.valueTyping,
                  (v) => onConfigChanged(config.copyWith(valueTyping: v)),
                ),
                if (mode == JsonEditorMode.tree) ...[
                  const SizedBox(height: 8),
                  _fieldLabel(context, 'Editor style'),
                  _segmented<JsonTreeEditorPresentation>(
                    const [
                      (JsonTreeEditorPresentation.auto, 'Auto'),
                      (JsonTreeEditorPresentation.inline, 'Inline'),
                      (JsonTreeEditorPresentation.modal, 'Modal'),
                    ],
                    config.editorPresentation,
                    (v) =>
                        onConfigChanged(config.copyWith(editorPresentation: v)),
                  ),
                ],
              ],
            ],
          ),
          const SizedBox(height: 12),
          _controlCard(
            context,
            title: 'Data & performance',
            icon: Icons.speed_rounded,
            children: [
              _switchRow(
                context,
                'Parse in isolate',
                'Parse big documents off the UI thread',
                config.parseInIsolate,
                (v) => onConfigChanged(config.copyWith(parseInIsolate: v)),
              ),
              _switchRow(
                context,
                'Nested JSON strings',
                'Expand strings that contain JSON objects or arrays',
                config.nestedJsonStrings,
                (v) => onConfigChanged(config.copyWith(nestedJsonStrings: v)),
              ),
              _switchRow(
                context,
                'Chunked rows',
                'Page huge collections in slices of 100 rows',
                config.chunkedRows,
                (v) => onConfigChanged(config.copyWith(chunkedRows: v)),
              ),
              _switchRow(
                context,
                'Validate with schema',
                'Flag problems from the demo schema (badges, F8)',
                config.validateSchema,
                (v) => onConfigChanged(config.copyWith(validateSchema: v)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _activePreset() {
    if (config.chunkedRows && config.parseInIsolate && !config.editable) {
      return 'Large data';
    }
    if (config.editable && config.enableSelection && !config.chunkedRows) {
      return 'Editor';
    }
    if (!config.editable &&
        !config.chunkedRows &&
        !config.validateSchema &&
        !config.nestedJsonStrings &&
        !config.parseInIsolate &&
        config.enableSelection) {
      return 'Viewer';
    }
    return null;
  }

  String _presetDescription() => switch (_activePreset()) {
    'Viewer' => 'Read-only browsing with selection — the default embed.',
    'Editor' => 'Editing on, with selection for bulk actions.',
    'Large data' => 'Chunked rows + isolate parsing on the large dataset.',
    _ => 'Custom — tweak anything below.',
  };

  void _applyPreset(String name) {
    switch (name) {
      case 'Viewer':
        onConfigChanged(
          config.copyWith(
            editable: false,
            validateSchema: false,
            chunkedRows: false,
            nestedJsonStrings: false,
            parseInIsolate: false,
            enableSelection: true,
            selectOnRowTap: false,
            showStickyParents: false,
          ),
        );
      case 'Editor':
        onConfigChanged(
          config.copyWith(
            editable: true,
            enableSelection: true,
            validateSchema: false,
            chunkedRows: false,
          ),
        );
      case 'Large data':
        onConfigChanged(
          config.copyWith(
            editable: false,
            chunkedRows: true,
            parseInIsolate: true,
            validateSchema: false,
            nestedJsonStrings: false,
          ),
        );
        final largeIndex = exampleDatasets.indexWhere((d) => d.id == 'large');
        if (largeIndex >= 0) onDatasetSelected(largeIndex);
    }
  }

  Widget _presetRow(ThemeData theme) {
    final active = _activePreset();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final preset in const [
          ('Viewer', Icons.visibility_outlined),
          ('Editor', Icons.edit_outlined),
          ('Large data', Icons.storage_rounded),
        ])
          ChoiceChip(
            avatar: Icon(preset.$2, size: 14),
            label: Text(preset.$1),
            selected: active == preset.$1,
            onSelected: (_) => _applyPreset(preset.$1),
          ),
      ],
    );
  }

  Widget _controlCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _switchRow(
    BuildContext context,
    String label,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodyMedium),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _fieldLabel(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _segmented<T>(
    List<(T, String)> options,
    T selected,
    ValueChanged<T> onChanged,
  ) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      ),
      segments: [
        for (final option in options)
          ButtonSegment<T>(
            value: option.$1,
            label: Text(
              option.$2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      selected: {selected},
      onSelectionChanged: (value) => onChanged(value.first),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(label, style: theme.textTheme.titleSmall),
      ],
    );
  }
}
