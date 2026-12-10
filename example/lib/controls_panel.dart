import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

import 'sample_datasets.dart';

/// Immutable configuration state for the example app.
class ExampleConfig {
  /// Creates a configuration snapshot.
  const ExampleConfig({
    this.datasetIndex = 0,
    this.themeName = 'System (Adaptive)',
    this.size = JsonTreeSize.adaptive,
    this.fontSize = 14,
    this.guidePattern = JsonTreeGuidePattern.dashed,
    this.guideLayout = JsonTreeGuideLayout.code,
    this.selectionIndicator = JsonTreeSelectionIndicator.highlight,
    this.selectionBarPlacement = JsonTreeSelectionBarPlacement.docked,
    this.showGuides = true,
    this.showBrackets = true,
    this.showArrayIndices = true,
    this.quoteKeys = false,
    this.showRootLabel = false,
    this.rtl = false,
    this.useBuiltInSearchBar = true,
    this.enableSelection = true,
    this.enableTextSelection = false,
    this.showFooter = true,
    this.showMarkers = true,
    this.prettyPrintCopy = true,
    this.enableValueDisplay = true,
    this.boldKeys = false,
    this.parseInIsolate = false,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.copyPathJavaScript = false,
    this.copyPathJq = false,
    this.showStickyParents = false,
    this.scrollValues = false,
    this.editable = false,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.nestedJsonStrings = false,
    this.chunkedRows = false,
    this.validateSchema = false,
  });

  /// Selected index in [exampleDatasets].
  final int datasetIndex;

  /// Selected palette preset name.
  final String themeName;

  /// Overall size preset.
  final JsonTreeSize size;

  /// Base tree font size.
  final double fontSize;

  /// Active indent guide line pattern.
  final JsonTreeGuidePattern guidePattern;

  /// Structural indentation guide layout (`code` scope vs folder `tree`).
  final JsonTreeGuideLayout guideLayout;

  /// Visual indicator style used for selected rows.
  final JsonTreeSelectionIndicator selectionIndicator;

  /// Placement of the built-in selection action bar.
  final JsonTreeSelectionBarPlacement selectionBarPlacement;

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
  final bool showFooter;

  /// Whether scrollbar search markers are shown.
  final bool showMarkers;

  /// Whether copied JSON uses two-space indentation.
  final bool prettyPrintCopy;

  /// Whether `#RRGGBB` strings and booleans render decorated values via
  /// `valueBuilder`.
  final bool enableValueDisplay;

  /// Whether object keys render in bold via `JsonTreeTokenStyles`.
  final bool boldKeys;

  /// Whether dataset loads run in a background isolate.
  final bool parseInIsolate;

  /// When row overlay actions are shown.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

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
  final JsonTreeValueTyping valueTyping;

  /// Where edits are presented (inline, modal, or auto).
  final JsonTreeEditorPresentation editorPresentation;

  /// Whether JSON-encoded strings expand into nested-JSON children.
  final bool nestedJsonStrings;

  /// Whether large collections render chunked range rows.
  final bool chunkedRows;

  /// Whether the document is validated against the demo schema.
  final bool validateSchema;

  /// Path formats passed to `JsonTree.copyPathFormats`.
  ///
  /// JSONPath is always first, so it stays the default copy format.
  List<JsonTreePathFormat> get copyPathFormats => [
    JsonTreePathFormat.jsonPath,
    if (copyPathJavaScript) JsonTreePathFormat.javaScript,
    if (copyPathJq) JsonTreePathFormat.jq,
  ];

  /// Returns a copy with selected properties replaced.
  ExampleConfig copyWith({
    int? datasetIndex,
    String? themeName,
    JsonTreeSize? size,
    double? fontSize,
    JsonTreeGuidePattern? guidePattern,
    JsonTreeGuideLayout? guideLayout,
    JsonTreeSelectionIndicator? selectionIndicator,
    JsonTreeSelectionBarPlacement? selectionBarPlacement,
    bool? showGuides,
    bool? showBrackets,
    bool? showArrayIndices,
    bool? quoteKeys,
    bool? showRootLabel,
    bool? rtl,
    bool? useBuiltInSearchBar,
    bool? enableSelection,
    bool? enableTextSelection,
    bool? showFooter,
    bool? showMarkers,
    bool? prettyPrintCopy,
    bool? enableValueDisplay,
    bool? boldKeys,
    bool? parseInIsolate,
    JsonTreeRowActionsVisibility? rowActionsVisibility,
    bool? selectOnRowTap,
    bool? copyPathJavaScript,
    bool? copyPathJq,
    bool? showStickyParents,
    bool? scrollValues,
    bool? editable,
    JsonTreeValueTyping? valueTyping,
    JsonTreeEditorPresentation? editorPresentation,
    bool? nestedJsonStrings,
    bool? chunkedRows,
    bool? validateSchema,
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
      showFooter: showFooter ?? this.showFooter,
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
    this.scrollController,
  });

  /// Current showcase settings.
  final ExampleConfig config;

  /// Available theme preset names.
  final List<String> themeNames;

  /// Tree controller for expansion and node counts.
  final JsonTreeController controller;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dataset = exampleDatasets[config.datasetIndex];

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _SectionTitle(label: 'Dataset', icon: Icons.data_object_rounded),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: config.datasetIndex,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                      if (!remoteLoading) '${controller.allNodes.length} rows',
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
        _SectionTitle(label: 'Theme & Size', icon: Icons.palette_outlined),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: config.themeName,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
            for (final option in const <(JsonTreeSize, String)>[
              (JsonTreeSize.adaptive, 'Auto'),
              (JsonTreeSize.xs, 'XS'),
              (JsonTreeSize.sm, 'SM'),
              (JsonTreeSize.md, 'MD'),
              (JsonTreeSize.lg, 'LG'),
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
        SegmentedButton<JsonTreeGuidePattern>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          segments: const [
            ButtonSegment(
              value: JsonTreeGuidePattern.solid,
              label: Text(
                'Solid',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ButtonSegment(
              value: JsonTreeGuidePattern.dashed,
              label: Text('Dash', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ButtonSegment(
              value: JsonTreeGuidePattern.dotted,
              label: Text('Dot', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
          selected: {config.guidePattern},
          onSelectionChanged: (value) =>
              onConfigChanged(config.copyWith(guidePattern: value.first)),
        ),
        const SizedBox(height: 10),
        SegmentedButton<JsonTreeGuideLayout>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          segments: const [
            ButtonSegment(
              value: JsonTreeGuideLayout.code,
              label: Text(
                'Code Guides',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ButtonSegment(
              value: JsonTreeGuideLayout.tree,
              label: Text(
                'Folder Tree',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          selected: {config.guideLayout},
          onSelectionChanged: (value) =>
              onConfigChanged(config.copyWith(guideLayout: value.first)),
        ),
        if (config.enableSelection) ...[
          const SizedBox(height: 10),
          SegmentedButton<JsonTreeSelectionIndicator>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: JsonTreeSelectionIndicator.highlight,
                label: Text(
                  'Highlight',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: JsonTreeSelectionIndicator.checkbox,
                label: Text(
                  'Checkbox',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {config.selectionIndicator},
            onSelectionChanged: (value) => onConfigChanged(
              config.copyWith(selectionIndicator: value.first),
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<JsonTreeSelectionBarPlacement>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: JsonTreeSelectionBarPlacement.docked,
                label: Text(
                  'Docked Bar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: JsonTreeSelectionBarPlacement.floating,
                label: Text(
                  'Floating Bar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {config.selectionBarPlacement},
            onSelectionChanged: (value) => onConfigChanged(
              config.copyWith(selectionBarPlacement: value.first),
            ),
          ),
        ],
        const Divider(height: 24),
        _SectionTitle(
          label: 'Expansion Depth',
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
        const Divider(height: 24),
        _SectionTitle(label: 'Options', icon: Icons.tune_rounded),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _toggleChip(
              'Editable',
              config.editable,
              (v) => onConfigChanged(config.copyWith(editable: v)),
            ),
            _toggleChip(
              'Guides',
              config.showGuides,
              (v) => onConfigChanged(config.copyWith(showGuides: v)),
            ),
            _toggleChip(
              'Brackets',
              config.showBrackets,
              (v) => onConfigChanged(config.copyWith(showBrackets: v)),
            ),
            _toggleChip(
              'Array [i]',
              config.showArrayIndices,
              (v) => onConfigChanged(config.copyWith(showArrayIndices: v)),
            ),
            _toggleChip(
              '"Keys"',
              config.quoteKeys,
              (v) => onConfigChanged(config.copyWith(quoteKeys: v)),
            ),
            _toggleChip(
              'Root Label',
              config.showRootLabel,
              (v) => onConfigChanged(config.copyWith(showRootLabel: v)),
            ),
            _toggleChip(
              'RTL',
              config.rtl,
              (v) => onConfigChanged(config.copyWith(rtl: v)),
            ),
            _toggleChip(
              'Built-in Search',
              config.useBuiltInSearchBar,
              (v) => onConfigChanged(config.copyWith(useBuiltInSearchBar: v)),
            ),
            _toggleChip(
              'Selection',
              config.enableSelection,
              (v) => onConfigChanged(config.copyWith(enableSelection: v)),
            ),
            _toggleChip(
              'Text Select',
              config.enableTextSelection,
              (v) => onConfigChanged(config.copyWith(enableTextSelection: v)),
            ),
            _toggleChip(
              'Footer',
              config.showFooter,
              (v) => onConfigChanged(config.copyWith(showFooter: v)),
            ),
            _toggleChip(
              'Markers',
              config.showMarkers,
              (v) => onConfigChanged(config.copyWith(showMarkers: v)),
            ),
            _toggleChip(
              'Pretty Copy',
              config.prettyPrintCopy,
              (v) => onConfigChanged(config.copyWith(prettyPrintCopy: v)),
            ),
            _toggleChip(
              'Value Display',
              config.enableValueDisplay,
              (v) => onConfigChanged(config.copyWith(enableValueDisplay: v)),
            ),
            _toggleChip(
              'Bold Keys',
              config.boldKeys,
              (v) => onConfigChanged(config.copyWith(boldKeys: v)),
            ),
            _toggleChip(
              'Isolate Parse',
              config.parseInIsolate,
              (v) => onConfigChanged(config.copyWith(parseInIsolate: v)),
            ),
            _toggleChip(
              'Nested JSON',
              config.nestedJsonStrings,
              (v) => onConfigChanged(config.copyWith(nestedJsonStrings: v)),
            ),
            _toggleChip(
              'Chunked Rows',
              config.chunkedRows,
              (v) => onConfigChanged(config.copyWith(chunkedRows: v)),
            ),
            _toggleChip(
              'Validate',
              config.validateSchema,
              (v) => onConfigChanged(config.copyWith(validateSchema: v)),
            ),
            _toggleChip(
              'Always Actions',
              config.rowActionsVisibility ==
                  JsonTreeRowActionsVisibility.always,
              (v) => onConfigChanged(
                config.copyWith(
                  rowActionsVisibility: v
                      ? JsonTreeRowActionsVisibility.always
                      : JsonTreeRowActionsVisibility.hoverOrFocus,
                ),
              ),
            ),
            _toggleChip(
              'Tap Selects',
              config.selectOnRowTap,
              (v) => onConfigChanged(config.copyWith(selectOnRowTap: v)),
            ),
            _toggleChip(
              'JS Path',
              config.copyPathJavaScript,
              (v) => onConfigChanged(config.copyWith(copyPathJavaScript: v)),
            ),
            _toggleChip(
              'jq Path',
              config.copyPathJq,
              (v) => onConfigChanged(config.copyWith(copyPathJq: v)),
            ),
            _toggleChip(
              'Sticky Parents',
              config.showStickyParents,
              (v) => onConfigChanged(config.copyWith(showStickyParents: v)),
            ),
            _toggleChip(
              'Scroll Values',
              config.scrollValues,
              (v) => onConfigChanged(config.copyWith(scrollValues: v)),
            ),
          ],
        ),
        if (config.editable) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.find_replace_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Find & Replace is available in the search bar '
                  '(Ctrl+H / Cmd+Option+F).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<JsonTreeValueTyping>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: JsonTreeValueTyping.preserve,
                label: Text(
                  'Preserve',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: JsonTreeValueTyping.infer,
                label: Text(
                  'Infer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {config.valueTyping},
            onSelectionChanged: (value) =>
                onConfigChanged(config.copyWith(valueTyping: value.first)),
          ),
          const SizedBox(height: 10),
          SegmentedButton<JsonTreeEditorPresentation>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: JsonTreeEditorPresentation.auto,
                label: Text(
                  'Auto',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: JsonTreeEditorPresentation.inline,
                label: Text(
                  'Inline',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: JsonTreeEditorPresentation.modal,
                label: Text(
                  'Modal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {config.editorPresentation},
            onSelectionChanged: (value) => onConfigChanged(
              config.copyWith(editorPresentation: value.first),
            ),
          ),
        ],
      ],
    );
  }

  Widget _toggleChip(
    String label,
    bool selected,
    ValueChanged<bool> onSelected,
  ) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: onSelected,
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
