import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_session.dart';
import '../core/json_node.dart';
import '../core/json_tree_format.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Interactive breadcrumb footer showing the focused node's JSONPath and
/// optional multi-selection controls.
class JsonTreeFooter extends StatefulWidget {
  /// Creates an interactive breadcrumb footer bound to [session].
  const JsonTreeFooter({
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
  State<JsonTreeFooter> createState() => _JsonTreeFooterState();
}

class _JsonTreeFooterState extends State<JsonTreeFooter> {
  final ScrollController _breadcrumbScroll = ScrollController();
  bool _copied = false;

  @override
  void didUpdateWidget(covariant JsonTreeFooter old) {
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
    _breadcrumbScroll.dispose();
    super.dispose();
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
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final actionExtent = math.max(style.metrics.actionExtent, 18.0);
    final actionIconSize = JsonEditorChromeMetrics.rowActionIconSizeFor(
      actionExtent,
    ).clamp(13.0, 20.0).toDouble();
    final strings =
        widget.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final baseColor = style.palette.foreground ?? style.palette.bracket;
    final textColor = baseColor.withValues(alpha: 0.8);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final node = widget.node;
    final document = widget.session.document;

    final ancestors = <JsonNode>[];
    // A closing bracket represents the end of its parent collection; its own
    // breadcrumb would render as a spurious trailing root segment.
    var current = node != null && node.isClosingBracket
        ? document.parentOf(node)
        : node;
    while (current != null) {
      ancestors.insert(0, current);
      current = document.parentOf(current);
    }
    if (ancestors.isEmpty && document.root != null) {
      ancestors.add(document.root!);
    }

    Widget separator = ExcludeSemantics(
      child: Icon(
        style.icons.breadcrumbSeparator,
        size: chrome.separatorIconSize,
        color: baseColor.withValues(alpha: 0.5),
      ),
    );
    if (rtl) {
      separator = Transform.flip(flipX: true, child: separator);
    }

    return Container(
      width: double.infinity,
      padding: widget.padding ?? chrome.barPadding,
      decoration: BoxDecoration(
        color: style.palette.background,
        border: Border(
          top: BorderSide(color: baseColor.withValues(alpha: 0.3)),
        ),
      ),
      child: Row(
        children: [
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
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => widget.session.revealNode(ancestors[i]),
                        child: Padding(
                          padding: chrome.breadcrumbItemPadding,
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
                              color: textColor,
                              fontSize: chrome.fontSize,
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
                        strings.selectedCount(count),
                        style: TextStyle(
                          fontSize: chrome.secondaryFontSize,
                          color: baseColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (widget.onCopySelection != null)
                      IconButton(
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: Icon(
                          style.icons.copySelected,
                          size: actionIconSize,
                          color: textColor,
                        ),
                        tooltip: strings.copySelected,
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints.tightFor(
                          width: actionExtent,
                          height: actionExtent,
                        ),
                        onPressed: widget.onCopySelection,
                      ),
                    if (widget.onClearSelection != null)
                      IconButton(
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: Icon(
                          style.icons.clearSelection,
                          size: actionIconSize,
                          color: textColor,
                        ),
                        tooltip: strings.clearSelection,
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints.tightFor(
                          width: actionExtent,
                          height: actionExtent,
                        ),
                        onPressed: widget.onClearSelection,
                      ),
                  ],
                );
              },
            ),
          if (node != null)
            IconButton(
              style: const ButtonStyle(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(
                _copied ? style.icons.copied : style.icons.copyPath,
                size: actionIconSize,
                color: textColor,
              ),
              tooltip: strings.copyPath,
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(
                width: actionExtent,
                height: actionExtent,
              ),
              onPressed: () {
                unawaited(_copyPath());
              },
            ),
        ],
      ),
    );
  }
}
