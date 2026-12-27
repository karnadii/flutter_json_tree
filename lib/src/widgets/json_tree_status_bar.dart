import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_session.dart';
import '../core/json_node.dart';
import '../core/json_tree_format.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_status_bar.dart';

/// Interactive breadcrumb footer showing the focused node's JSONPath and
/// optional multi-selection controls.
///
/// This is the Tree pane's content for the shared status bar
/// ([JsonEditorStatusBar] is internal); every pane renders the same
/// status-bar shell at the bottom of its layout.
class JsonTreeStatusBar extends StatefulWidget {
  /// Creates an interactive breadcrumb footer bound to [session].
  const JsonTreeStatusBar({
    super.key,
    required this.session,
    this.node,
    this.style,
    this.strings,
    this.format = JsonTreeFormat.defaults,
    this.onCopyPath,
    this.enableSelection = false,
    this.onCopySelection,
    this.onClearSelection,
    this.padding,
    this.trailing = const [],
  });

  /// Session used to resolve ancestors, reveal nodes, and read selection
  /// state.
  final JsonTreeSession session;

  /// Node whose path is shown.
  final JsonNode? node;

  /// Visual style override; resolves via [JsonEditorTheme.resolve] when omitted.
  final JsonEditorStyle? style;

  /// Localized labels override.
  final JsonEditorStrings? strings;

  /// Tree label formatting (root label).
  final JsonTreeFormat format;

  /// Copies [node]'s path through the tree's shared clipboard/callback path.
  ///
  /// When omitted, copies `node.path` directly to the system clipboard.
  final void Function(JsonNode node)? onCopyPath;

  /// Whether selection status and actions are shown in the footer.
  final bool enableSelection;

  /// Optional callback to copy the current selection.
  final VoidCallback? onCopySelection;

  /// Optional callback to clear the current selection.
  final VoidCallback? onClearSelection;

  /// Optional padding around the footer strip; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Extra widgets appended to the strip.
  ///
  /// They sit after the breadcrumb and before the selection controls, follow
  /// the ambient [Directionality], and should stay compact so the strip does
  /// not overflow.
  final List<Widget> trailing;

  @override
  State<JsonTreeStatusBar> createState() => _JsonTreeStatusBarState();
}

class _JsonTreeStatusBarState extends State<JsonTreeStatusBar> {
  final ScrollController _breadcrumbScroll = ScrollController();
  bool _copied = false;
  bool _selectionCopied = false;
  Timer? _copyTimer;
  Timer? _selectionCopyTimer;

  @override
  void didUpdateWidget(covariant JsonTreeStatusBar old) {
    super.didUpdateWidget(old);
    if (widget.node != old.node) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_breadcrumbScroll.hasClients) return;
        final position = _breadcrumbScroll.position;
        if (!position.hasContentDimensions) return;
        _breadcrumbScroll.jumpTo(position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _selectionCopyTimer?.cancel();
    _breadcrumbScroll.dispose();
    super.dispose();
  }

  void _copySelection() {
    widget.onCopySelection?.call();
    _selectionCopyTimer?.cancel();
    if (!mounted) return;
    setState(() => _selectionCopied = true);
    _selectionCopyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _selectionCopied = false);
    });
  }

  Future<void> _copyPath() async {
    final node = widget.node;
    if (node == null) return;
    if (widget.onCopyPath != null) {
      widget.onCopyPath!(node);
    } else {
      try {
        await Clipboard.setData(ClipboardData(text: node.path));
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        widget.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final baseColor = style.palette.foreground ?? style.palette.bracket;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final node = widget.node;
    final document = widget.session.document;

    final reversedAncestors = <JsonNode>[];
    // A closing bracket represents the end of its parent collection; its own
    // breadcrumb would render as a spurious trailing root segment.
    var current = node != null && node.isClosingBracket
        ? document.parentOf(node)
        : node;
    while (current != null) {
      reversedAncestors.add(current);
      current = document.parentOf(current);
    }
    if (reversedAncestors.isEmpty && document.root != null) {
      reversedAncestors.add(document.root!);
    }
    final ancestors = [
      for (var i = reversedAncestors.length - 1; i >= 0; i--)
        reversedAncestors[i],
    ];

    Widget separator = ExcludeSemantics(
      child: Icon(
        style.icons.breadcrumbSeparator,
        size: chrome.separatorIconSize,
        color: baseColor.withValues(alpha: 0.6),
      ),
    );
    if (rtl) {
      separator = Transform.flip(flipX: true, child: separator);
    }

    final barMetrics = JsonEditorButtonSize.forBar(
      context,
      style: style,
    ).metrics;
    final touch = barMetrics.tapInset > 0;
    final crumbConstraints = touch
        ? BoxConstraints(minWidth: 40, minHeight: barMetrics.tapExtent)
        : const BoxConstraints();

    return LayoutBuilder(
      builder: (context, constraints) {
        // In a narrow pane the buttons need the room of the word beside the
        // count.
        final showsCountOnly =
            touch &&
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(600);
        return JsonEditorStatusBar(
          style: style,
          padding: widget.padding,
          content: [
            Expanded(
              child: SingleChildScrollView(
                controller: _breadcrumbScroll,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < ancestors.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: separator,
                        ),
                      Semantics(
                        button: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            chrome.buttonRadius,
                          ),
                          onTap: () => widget.session.revealNode(ancestors[i]),
                          child: Container(
                            constraints: crumbConstraints,
                            padding: chrome.breadcrumbItemPadding,
                            alignment: touch ? Alignment.center : null,
                            child: Text(
                              ancestors[i].key ??
                                  (ancestors[i].arrayIndex != null
                                      ? '[${ancestors[i].arrayIndex}]'
                                      : (widget.format.rootLabel != null &&
                                                widget
                                                    .format
                                                    .rootLabel!
                                                    .isNotEmpty
                                            ? widget.format.rootLabel!
                                            : r'$')),
                              style: TextStyle(
                                color: i == ancestors.length - 1
                                    ? baseColor
                                    : baseColor.withValues(alpha: 0.8),
                                fontWeight: i == ancestors.length - 1
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                fontSize: chrome.secondaryFontSize,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.trailing.isNotEmpty) ...[
              const SizedBox(width: 2),
              ...widget.trailing,
            ],
          ],
          trailing: [
            if (widget.enableSelection)
              ListenableBuilder(
                listenable: widget.session.selectionListenable,
                builder: (context, _) {
                  if (!widget.session.hasSelection) {
                    return const SizedBox.shrink();
                  }
                  final count = widget.session.selectionCount;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        margin: const EdgeInsetsDirectional.only(end: 4),
                        padding: chrome.pillPadding,
                        decoration: BoxDecoration(
                          color: style.palette.selectionFill,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          showsCountOnly
                              ? '$count'
                              : strings.selectedCount(count),
                          semanticsLabel: strings.selectedCount(count),
                          style: TextStyle(
                            fontSize: chrome.secondaryFontSize,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: baseColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (widget.onCopySelection != null)
                        JsonEditorStatusBarButton(
                          icon: _selectionCopied
                              ? style.icons.copied
                              : style.icons.copySelected,
                          tooltip: _selectionCopied
                              ? strings.copied
                              : strings.copySelected,
                          onPressed: _copySelection,
                          style: style,
                        ),
                      if (widget.onClearSelection != null)
                        JsonEditorStatusBarButton(
                          icon: style.icons.clearSelection,
                          tooltip: strings.clearSelection,
                          onPressed: widget.onClearSelection,
                          style: style,
                        ),
                    ],
                  );
                },
              ),
            if (node != null)
              JsonEditorStatusBarButton(
                icon: _copied ? style.icons.copied : style.icons.copyPath,
                tooltip: _copied ? strings.copied : strings.copyPath,
                onPressed: () {
                  unawaited(_copyPath());
                },
                style: style,
              ),
          ],
        );
      },
    );
  }
}
