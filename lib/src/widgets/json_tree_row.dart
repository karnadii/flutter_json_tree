import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../painters/indent_guide_painter.dart';
import '../painters/selection_highlight_painter.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_guide_style.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_row_data.dart';
import 'json_tree_value_display.dart';
import 'row_actions.dart';
import 'row_text_builder.dart';

/// A single visible row in a `JsonTree`, with keyboard and accessibility
/// support.
class JsonTreeRow extends StatefulWidget {
  /// Creates a row.
  const JsonTreeRow({
    super.key,
    required this.node,
    required this.visibleIndex,
    required this.isActive,
    required this.isCurrentMatch,
    this.isRowSelected = false,
    this.mergeSelectionTop = false,
    this.mergeSelectionBottom = false,
    required this.rowHeight,
    required this.fontSize,
    required this.style,
    required this.strings,
    required this.controller,
    required this.document,
    this.focusNode,
    required this.onFocused,
    required this.onNavigate,
    required this.onToggle,
    required this.onCopyValue,
    required this.onCopyPath,
    required this.onCopySelection,
    required this.onToggleSelection,
    required this.onSelectAll,
    required this.onContextMenu,
    required this.onNextMatch,
    required this.onPreviousMatch,
    required this.onClearSearch,
    this.onLinkTap,
    this.onNodeTap,
    this.onRowDisposed,
    this.isSticky = false,
    this.onStickyTap,
    this.allowValueTooltip = true,
    this.showDefaultRowActions = true,
    this.rowActionsBuilder,
    this.rowBuilder,
    this.valueBuilder,
    this.enableContextMenu = true,
    this.enableSelection = false,
    this.expandOnRowTap = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.enableTextSelection = false,
    this.readOnly = true,
    this.enableEditShortcuts = true,
    this.isEditable = false,
    this.narrowLayoutBreakpoint = 520,
    this.onEdit,
    this.onInsert,
    this.onMore,
    this.onDuplicate,
    this.onRemove,
    this.onEditKey,
    this.onDismissContextMenu,
    this.horizontalController,
    this.viewportWidth,
    this.rowWidth,
  });

  /// The row's node.
  final JsonNode node;

  /// Index within visible rows.
  final int visibleIndex;

  /// Whether this is the roving-tabindex active row.
  final bool isActive;

  /// Whether this is the active search match.
  final bool isCurrentMatch;

  /// Whether this row should appear highlighted as selected (including a
  /// closing bracket row of a selected collection).
  final bool isRowSelected;

  /// Whether the row immediately above is also selected.
  final bool mergeSelectionTop;

  /// Whether the row immediately below is also selected.
  final bool mergeSelectionBottom;

  /// Fixed row height.
  final double rowHeight;

  /// Scaled font size.
  final double fontSize;

  /// Resolved style.
  final JsonTreeStyle style;

  /// Localized strings.
  final JsonTreeStrings strings;

  /// Tree controller.
  final JsonTreeController controller;

  /// Parsed document (for ancestor lookup).
  final JsonDocument document;

  /// Focus node managed by the tree.
  ///
  /// Sticky copies do not participate in focus traversal and may leave this
  /// `null`.
  final FocusNode? focusNode;

  /// Called when the row gains or loses focus.
  final ValueChanged<JsonNodeId?> onFocused;

  /// Requests focus movement.
  final void Function(JsonNode node, LogicalKeyboardKey key, {bool shift})
  onNavigate;

  /// Toggles a collection.
  final ValueChanged<JsonNode> onToggle;

  /// Copies a node's value/subtree.
  final ValueChanged<JsonNode> onCopyValue;

  /// Copies a node's path.
  final ValueChanged<JsonNode> onCopyPath;

  /// Copies the current selection.
  final VoidCallback onCopySelection;

  /// Toggles or range-selects a node.
  final void Function(JsonNode node, {bool range, bool replace})
  onToggleSelection;

  /// Selects all rows.
  final VoidCallback onSelectAll;

  /// Opens the context menu.
  final void Function(JsonNode node, Offset? position) onContextMenu;

  /// Moves to the next match.
  final VoidCallback onNextMatch;

  /// Moves to the previous match.
  final VoidCallback onPreviousMatch;

  /// Clears the search query.
  final VoidCallback onClearSearch;

  /// URL tap callback.
  final void Function(String)? onLinkTap;

  /// Called when a row is tapped.
  final ValueChanged<JsonNode>? onNodeTap;

  /// Called when the row state is disposed so the tree can release this row's
  /// focus node.
  final void Function(JsonNodeId id, FocusNode focusNode)? onRowDisposed;

  /// Whether this row is a pinned ancestor copy above the viewport.
  ///
  /// Sticky copies are excluded from semantics, never take focus, and only
  /// respond to taps through [onStickyTap] and their chevron.
  final bool isSticky;

  /// Called when a sticky row's body is tapped.
  final ValueChanged<JsonNode>? onStickyTap;

  /// Whether hovering this row may reveal the full value in a tooltip.
  ///
  /// The tree disables this when horizontal scrolling already exposes the
  /// whole row.
  final bool allowValueTooltip;

  /// Whether default copy actions are shown.
  final bool showDefaultRowActions;

  /// Extra row actions.
  final List<Widget> Function(BuildContext, JsonNode, Color)? rowActionsBuilder;

  /// Custom row content.
  final JsonTreeRowBuilder? rowBuilder;

  /// Custom value display for primitives and collapsed collections.
  final JsonTreeValueBuilder? valueBuilder;

  /// Whether context menus are enabled.
  final bool enableContextMenu;

  /// Whether selection is enabled.
  final bool enableSelection;

  /// Whether tapping anywhere on a collection row toggles expansion.
  final bool expandOnRowTap;

  /// When the row's overlay action bar is shown.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

  /// Whether a plain tap toggles selection instead of expanding.
  final bool selectOnRowTap;

  /// Whether selectable text is enabled in the enclosing tree.
  final bool enableTextSelection;

  /// Whether the row is read-only (the default) and shows only viewer actions.
  final bool readOnly;

  /// Whether editing keyboard shortcuts are enabled.
  final bool enableEditShortcuts;

  /// Whether this row exposes an edit affordance.
  final bool isEditable;

  /// Width below which row actions collapse to the more-actions button.
  final double narrowLayoutBreakpoint;

  /// Opens the inline editor for this row.
  final VoidCallback? onEdit;

  /// Inserts a child or sibling for this row.
  final VoidCallback? onInsert;

  /// Opens the context menu for this row at the given global position.
  final ValueChanged<Offset?>? onMore;

  /// Duplicates this row.
  final VoidCallback? onDuplicate;

  /// Removes this row.
  final VoidCallback? onRemove;

  /// Handles editing shortcuts for this row.
  ///
  /// Called only when [readOnly] and [enableEditShortcuts] allow it and no
  /// inline editor is active.
  final KeyEventResult Function(JsonNode node, KeyEvent event)? onEditKey;

  /// Closes an open context menu.
  ///
  /// Returns whether a menu was open and got closed, so `Escape` can dismiss
  /// the menu without also clearing the selection.
  final bool Function()? onDismissContextMenu;

  /// Optional horizontal scroll controller used to keep overlay actions pinned
  /// to the visible viewport edge.
  final ScrollController? horizontalController;

  /// Bounded viewport width for positioning pinned row actions.
  final double? viewportWidth;

  /// Total horizontal content width for positioning pinned row actions.
  final double? rowWidth;

  @override
  State<JsonTreeRow> createState() => _JsonTreeRowState();
}

class _JsonTreeRowState extends State<JsonTreeRow> {
  bool _isHovered = false;
  bool _hasKeyboardFocus = false;
  TapGestureRecognizer? _linkRecognizer;
  String? _currentLinkUrl;
  String? _copiedKind;
  Timer? _copyTimer;
  static const _feedbackDuration = Duration(milliseconds: 1500);

  static const int _tooltipMaxChars = 2000;
  static const Duration _tooltipDelay = Duration(milliseconds: 500);

  final OverlayPortalController _valueTooltip = OverlayPortalController();
  final LayerLink _tooltipLink = LayerLink();
  Timer? _tooltipTimer;
  String? _tooltipMessage;
  bool _tooltipAbove = false;
  bool _tooltipAlignEnd = false;
  double? _availableTextWidth;

  @override
  void initState() {
    super.initState();
    _syncLink();
  }

  @override
  void didUpdateWidget(covariant JsonTreeRow old) {
    super.didUpdateWidget(old);
    if (old.node.id != widget.node.id) _hideValueTooltip();
    _syncLink();
  }

  void _syncLink() {
    final url = widget.onLinkTap == null
        ? null
        : validatedLink(
            widget.node.kind == JsonNodeKind.string
                ? widget.node.value as String?
                : null,
          );
    if (url == _currentLinkUrl) return;
    _linkRecognizer?.dispose();
    if (url == null) {
      _linkRecognizer = null;
    } else {
      final linkUrl = url;
      _linkRecognizer = TapGestureRecognizer()
        ..onTap = () => widget.onLinkTap!(linkUrl);
    }
    _currentLinkUrl = url;
  }

  @override
  void dispose() {
    final focusNode = widget.focusNode;
    if (!widget.isSticky && focusNode != null) {
      widget.onRowDisposed?.call(widget.node.id, focusNode);
    }
    _tooltipTimer?.cancel();
    _linkRecognizer?.dispose();
    _copyTimer?.cancel();
    super.dispose();
  }

  bool _isCopyShortcut(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.keyC) return false;
    final keyboard = HardwareKeyboard.instance;
    final modifier = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!modifier) return false;
    return keyboard.isShiftPressed || !widget.enableTextSelection;
  }

  Offset? _rowMenuPosition() {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.localToGlobal(
      Offset(
        math.min(renderObject.size.width * 0.25, 160),
        renderObject.size.height,
      ),
    );
  }

  /// Global position just below the row actions at the trailing edge.
  Offset? _rowActionsMenuPosition() {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    return Offset(
      Directionality.of(context) == TextDirection.rtl
          ? rect.left + 8
          : rect.right - 8,
      rect.bottom,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;

    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final navigation =
          key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.arrowUp ||
          key == LogicalKeyboardKey.home ||
          key == LogicalKeyboardKey.end ||
          key == LogicalKeyboardKey.pageUp ||
          key == LogicalKeyboardKey.pageDown;
      if (navigation) {
        widget.onNavigate(widget.node, key, shift: shift);
        return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (!widget.readOnly &&
        widget.enableEditShortcuts &&
        widget.onEditKey != null &&
        !widget.controller.isEditing) {
      final result = widget.onEditKey!(widget.node, event);
      if (result == KeyEventResult.handled) return result;
    }

    if (ctrl && key == LogicalKeyboardKey.keyA && widget.enableSelection) {
      widget.onSelectAll();
      return KeyEventResult.handled;
    }
    if (_isCopyShortcut(event)) {
      widget.onCopySelection();
      return KeyEventResult.handled;
    }
    if (widget.enableSelection && key == LogicalKeyboardKey.space && ctrl) {
      widget.onToggleSelection(widget.node, range: shift, replace: false);
      return KeyEventResult.handled;
    }
    if (widget.enableSelection && key == LogicalKeyboardKey.space && shift) {
      widget.onToggleSelection(widget.node, range: true, replace: true);
      return KeyEventResult.handled;
    }
    if (widget.enableContextMenu &&
        (key == LogicalKeyboardKey.contextMenu ||
            (key == LogicalKeyboardKey.f10 && shift))) {
      widget.onContextMenu(widget.node, _rowMenuPosition());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f3) {
      shift ? widget.onPreviousMatch() : widget.onNextMatch();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (widget.onDismissContextMenu?.call() ?? false) {
        return KeyEventResult.handled;
      }
      if (widget.controller.hasSearchQuery) {
        widget.onClearSearch();
        return KeyEventResult.handled;
      }
      if (widget.enableSelection && widget.controller.hasSelection) {
        widget.controller.clearSelection();
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowRight && widget.node.isCollection) {
      if (!widget.controller.isExpanded(widget.node)) {
        widget.controller.setExpanded(widget.node, true);
      } else {
        widget.onNavigate(widget.node, LogicalKeyboardKey.arrowRight);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (widget.node.isCollection &&
          widget.controller.isExpanded(widget.node)) {
        widget.controller.setExpanded(widget.node, false);
      } else {
        widget.onNavigate(widget.node, LogicalKeyboardKey.arrowLeft);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.asterisk ||
        key == LogicalKeyboardKey.numpadMultiply) {
      if (widget.node.isCollection) {
        widget.controller.expandSubtree(widget.node);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) &&
        widget.node.isCollection) {
      widget.onToggle(widget.node);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _flash(String kind) {
    _copyTimer?.cancel();
    if (!mounted) return;
    setState(() => _copiedKind = kind);
    _copyTimer = Timer(_feedbackDuration, () {
      if (mounted) setState(() => _copiedKind = null);
    });
  }

  void _copyValue() {
    widget.onCopyValue(widget.node);
    _flash('value');
  }

  void _copyPath() {
    widget.onCopyPath(widget.node);
    _flash('path');
  }

  void _onHoverEnter(PointerEnterEvent event) {
    setState(() => _isHovered = true);
    _scheduleValueTooltip(event.position);
  }

  void _onHoverExit(PointerExitEvent event) {
    setState(() => _isHovered = false);
    _hideValueTooltip();
  }

  /// Arms the full-value tooltip after a short hover delay.
  ///
  /// Truncation is only measured once the delay elapses, so hovering never
  /// costs a text layout per row.
  void _scheduleValueTooltip(Offset position) {
    _tooltipTimer?.cancel();
    _tooltipTimer = null;
    if (!widget.allowValueTooltip) return;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    _tooltipTimer = Timer(reducedMotion ? Duration.zero : _tooltipDelay, () {
      _tooltipTimer = null;
      _showValueTooltip(position);
    });
  }

  void _hideValueTooltip() {
    _tooltipTimer?.cancel();
    _tooltipTimer = null;
    if (_valueTooltip.isShowing) _valueTooltip.hide();
    if (_tooltipMessage != null && mounted) {
      setState(() => _tooltipMessage = null);
    }
  }

  /// The complete value text for primitive rows, or `null` for rows that
  /// do not show a single value.
  String? _fullValueText() {
    final node = widget.node;
    if (node.isCollection ||
        node.isClosingBracket ||
        node.isCircularReference) {
      return null;
    }
    final value = node.value;
    return value is String ? value : '$value';
  }

  void _showValueTooltip(Offset position) {
    if (!mounted || !_isHovered || !widget.allowValueTooltip) return;
    final fullValue = _fullValueText();
    if (fullValue == null || fullValue.isEmpty) return;
    final available = _availableTextWidth;
    if (available == null || !_isRowTruncated(available)) return;
    final message = fullValue.length > _tooltipMaxChars
        ? '${fullValue.substring(0, _tooltipMaxChars)}…'
        : fullValue;
    final size = MediaQuery.sizeOf(context);
    setState(() {
      _tooltipMessage = message;
      _tooltipAbove = position.dy > size.height / 2;
      _tooltipAlignEnd = position.dx > size.width / 2;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isHovered || _tooltipMessage == null) return;
      _valueTooltip.show();
    });
  }

  /// Estimates whether the row text exceeds [available] width.
  ///
  /// The monospace advance is measured once for the base text style, then
  /// multiplied by the row's character count, mirroring the widest-row
  /// estimate used for horizontal scrolling. Large primitive values are
  /// short-circuited in O(1) so hovering never lays out a multi-megabyte span
  /// list just to decide whether a tooltip is needed.
  bool _isRowTruncated(double available) {
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: widget.style.measurementTextStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final advance = painter.width;
    painter.dispose();
    if (advance <= 0) return false;
    final node = widget.node;
    final expanded = widget.controller.isExpanded(node);
    final valueDisplay = _resolveValueDisplay(context, node, expanded);
    final displayText = valueDisplay?.text;
    if (displayText != null && displayText.length * advance > available + 1) {
      return true;
    }
    if (displayText == null &&
        node.kind == JsonNodeKind.string &&
        ((node.value as String).length + 2) * advance > available + 1) {
      return true;
    }
    final spans = buildRowSpans(
      node: node,
      style: widget.style,
      strings: widget.strings,
      isExpanded: expanded,
      searchRegExp: null,
      matchColor: const Color(0x00000000),
      valueDisplay: valueDisplay,
    );
    final length = TextSpan(children: spans).toPlainText().length;
    return length * advance > available + 1;
  }

  Widget _buildTooltipAnchor(BuildContext context, Widget child) {
    return CompositedTransformTarget(
      link: _tooltipLink,
      child: OverlayPortal(
        controller: _valueTooltip,
        overlayChildBuilder: _buildValueTooltipOverlay,
        child: child,
      ),
    );
  }

  Widget _buildValueTooltipOverlay(BuildContext context) {
    final message = _tooltipMessage;
    if (message == null) return const SizedBox.shrink();
    final style = widget.style;
    final metrics = style.metrics;
    final palette = style.palette;
    final scheme = Theme.of(context).colorScheme;
    final background = palette.background ?? scheme.surface;
    final foreground = palette.foreground ?? palette.bracket;
    final maxWidth = math.min(480.0, MediaQuery.sizeOf(context).width - 32);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _tooltipLink,
        showWhenUnlinked: false,
        targetAnchor: _tooltipAbove
            ? (_tooltipAlignEnd ? Alignment.topRight : Alignment.topLeft)
            : (_tooltipAlignEnd ? Alignment.bottomRight : Alignment.bottomLeft),
        followerAnchor: _tooltipAbove
            ? (_tooltipAlignEnd ? Alignment.bottomRight : Alignment.bottomLeft)
            : (_tooltipAlignEnd ? Alignment.topRight : Alignment.topLeft),
        offset: Offset(0, _tooltipAbove ? -4 : 4),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: foreground.withValues(alpha: 0.2)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    message,
                    style: TextStyle(
                      fontFamily: metrics.fontFamily,
                      fontFamilyFallback: metrics.fontFamilyFallback,
                      fontSize: metrics.fontSize,
                      height: 1.35,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _semanticLabel() {
    final node = widget.node;
    final strings = widget.strings;
    final parts = <String>[];
    if (node.depth > 0) parts.add('${strings.depth} ${node.depth}');
    if (node.key != null) {
      parts.add(node.key!);
    } else if (node.arrayIndex != null) {
      parts.add('[${node.arrayIndex}]');
    } else if (node.depth == 0 &&
        !node.isClosingBracket &&
        widget.style.format.rootLabel != null &&
        widget.style.format.rootLabel!.isNotEmpty) {
      parts.add(widget.style.format.rootLabel!);
    }
    switch (node.kind) {
      case JsonNodeKind.circularReference:
        parts.add(strings.circularReference);
      case JsonNodeKind.string:
        parts.add('"${node.value}"');
      case JsonNodeKind.number:
      case JsonNodeKind.boolean:
      case JsonNodeKind.nullValue:
        parts.add('${node.value}');
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        final kind = node.isObject ? strings.object : strings.array;
        final state = widget.controller.isExpanded(node)
            ? strings.expanded
            : strings.collapsed;
        final label = strings.childrenLabel(
          isObject: node.isObject,
          count: node.childCount,
        );
        parts.add('$kind, $state, ${node.childCount} $label');
      case JsonNodeKind.closingBracket:
        parts.add('${strings.closingBracket} ${node.closeBracket}');
    }
    return parts.join(', ');
  }

  /// Resolves the custom value display for this row.
  ///
  /// Only primitive values and collapsed collections qualify; expanded
  /// collections, closing brackets, and circular references keep the default
  /// rendering.
  JsonTreeValueDisplay? _resolveValueDisplay(
    BuildContext context,
    JsonNode node,
    bool expanded,
  ) {
    final builder = widget.valueBuilder;
    if (builder == null) return null;
    if (node.isCircularReference || node.isClosingBracket) return null;
    if (node.isCollection && expanded) return null;
    return builder(
      context,
      JsonTreeValueDetails(
        node: node,
        isExpanded: expanded,
        defaultText: defaultRowValueText(
          node: node,
          style: widget.style,
          strings: widget.strings,
          isExpanded: expanded,
        ),
        style: widget.style,
        strings: widget.strings,
        fontSize: widget.fontSize,
        rowHeight: widget.rowHeight,
      ),
    );
  }

  List<bool> _guideFlags() {
    final node = widget.node;
    if (node.depth == 0) return const [];
    if (widget.style.guides.layout == JsonTreeGuideLayout.code ||
        widget.style.format.showBrackets) {
      // In code-guide layout every expanded ancestor scope encloses this row;
      // when closing brackets are shown every expanded ancestor also closes
      // strictly below this row.
      return List<bool>.filled(node.depth, true);
    }
    return widget.controller.treeGuideFlagsAt(widget.visibleIndex);
  }

  Color _guideColor(BuildContext context) {
    if (!widget.style.guides.visible) return Colors.transparent;
    if (widget.style.guides.color != null) return widget.style.guides.color!;
    final base = widget.style.palette.bracket;
    final surface =
        widget.style.palette.background ??
        Theme.of(context).colorScheme.surface;
    final dark = relativeLuminance(surface) < 0.2;
    return base.withValues(alpha: dark ? 0.35 : 0.5);
  }

  Widget _buildRowActions(ColorScheme scheme) {
    final paletteBg = widget.style.palette.background;
    final baseBg = paletteBg != null && paletteBg.a > 0
        ? paletteBg
        : scheme.surface;
    final isNarrow =
        (widget.viewportWidth ?? MediaQuery.sizeOf(context).width) <
        widget.narrowLayoutBreakpoint;
    final actions = SelectionContainer.disabled(
      child: JsonTreeRowActions(
        node: widget.node,
        style: widget.style,
        strings: widget.strings,
        backgroundColor: baseBg,
        height: widget.rowHeight,
        onCopyValue: _copyValue,
        onCopyPath: _copyPath,
        showDefaultRowActions: widget.showDefaultRowActions,
        rowActionsBuilder: widget.rowActionsBuilder,
        copiedKind: _copiedKind,
        isEditable: widget.isEditable,
        isNarrow: isNarrow,
        onEdit: widget.onEdit,
        onInsert: widget.onInsert,
        onMore: widget.onMore == null
            ? null
            : () => widget.onMore!(_rowActionsMenuPosition()),
      ),
    );

    final horizontal = widget.horizontalController;
    final viewportWidth = widget.viewportWidth;
    final rowWidth = widget.rowWidth;
    if (horizontal != null &&
        viewportWidth != null &&
        rowWidth != null &&
        rowWidth > viewportWidth) {
      final maxOffset = math.max(0.0, rowWidth - viewportWidth);
      return Positioned.fill(
        child: ListenableBuilder(
          listenable: horizontal,
          builder: (context, child) {
            final offset =
                horizontal.hasClients && horizontal.positions.length == 1
                ? horizontal.offset
                : 0.0;
            final endInset = (maxOffset - offset).clamp(0.0, maxOffset);
            return Stack(
              children: [
                PositionedDirectional(
                  end: endInset,
                  top: 0,
                  bottom: 0,
                  child: child!,
                ),
              ],
            );
          },
          child: actions,
        ),
      );
    }

    return PositionedDirectional(end: 0, top: 0, bottom: 0, child: actions);
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final scheme = Theme.of(context).colorScheme;
    final selectionExtent = JsonTreeChromeMetrics.selectionExtentFor(
      widget.style.metrics,
    );
    final hasCheckbox =
        widget.enableSelection &&
        widget.style.selectionIndicator == JsonTreeSelectionIndicator.checkbox;
    final contentGap = widget.style.metrics.verticalPadding <= 0 ? 2.0 : 4.0;
    final iconSize = widget.fontSize * 1.4;
    final matchColor = widget.isCurrentMatch
        ? (widget.style.palette.currentMatchFill ?? scheme.primary)
        : (widget.style.palette.matchFill ?? scheme.primaryContainer);
    final matchTextColor = widget.isCurrentMatch
        ? widget.style.palette.currentMatchText
        : widget.style.palette.matchText;
    final isSelected = widget.controller.isSelected(node);
    final isPartiallySelected =
        !isSelected && widget.controller.isPartiallySelected(node);
    final visuallySelected = widget.isRowSelected || isSelected;
    final showRowActions =
        _isHovered ||
        _hasKeyboardFocus ||
        widget.rowActionsVisibility == JsonTreeRowActionsVisibility.always;
    final expanded = widget.controller.isExpanded(node);
    final valueDisplay = _resolveValueDisplay(context, node, expanded);
    final leadingOffset = widget.style.metrics.horizontalPadding;
    final checkboxInactiveColor =
        widget.style.palette.actionIcon ??
        widget.style.palette.foreground ??
        widget.style.palette.bracket;

    final Widget? customContent = widget.rowBuilder?.call(
      context,
      node,
      JsonTreeRowData(
        node: node,
        isExpanded: expanded,
        isCurrentMatch: widget.isCurrentMatch,
        isSelected: isSelected,
        isPartiallySelected: isPartiallySelected,
        hasKeyboardFocus: _hasKeyboardFocus,
        isHovered: _isHovered,
        hasSearchQuery: widget.controller.hasSearchQuery,
        searchRegExp: widget.controller.searchRegExp,
        matchColor: matchColor,
        matchTextColor: matchTextColor,
        style: widget.style,
        strings: widget.strings,
        valueDisplay: valueDisplay,
      ),
    );
    final Widget rowContent =
        customContent ??
        Text.rich(
          TextSpan(
            children: buildRowSpans(
              node: node,
              style: widget.style,
              strings: widget.strings,
              isExpanded: expanded,
              searchRegExp: widget.controller.searchRegExp,
              matchColor: matchColor,
              matchTextColor: matchTextColor,
              linkUrl: _currentLinkUrl,
              linkRecognizer: _linkRecognizer,
              valueDisplay: valueDisplay,
              textDirection: Directionality.of(context),
            ),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
    // Capture the text area's available width for the hover truncation check.
    // Only the cheap constraint read happens per build; the text measurement
    // itself runs once per hovered row after the tooltip delay.
    final Widget content = widget.allowValueTooltip
        ? LayoutBuilder(
            builder: (context, constraints) {
              _availableTextWidth = constraints.maxWidth;
              return _buildTooltipAnchor(context, rowContent);
            },
          )
        : rowContent;

    final body = MouseRegion(
      onEnter: _onHoverEnter,
      onExit: _onHoverExit,
      child: Stack(
        fit: StackFit.expand,
        alignment: AlignmentDirectional.centerStart,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: CustomPaint(
                  painter: IndentGuidePainter(
                    depth: node.depth,
                    indentWidth: widget.style.metrics.indentWidth,
                    leadingOffset: leadingOffset,
                    iconSize: iconSize,
                    guideContinues: _guideFlags(),
                    isClosingBracket: node.isClosingBracket,
                    pattern: widget.style.guides.pattern,
                    layout: widget.style.guides.layout,
                    hasChevron: node.isCollection,
                    color: _guideColor(context),
                    width: widget.style.guides.width,
                    textDirection: Directionality.of(context),
                    rowOffset: widget.visibleIndex * widget.rowHeight,
                  ),
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start:
                          node.depth * widget.style.metrics.indentWidth +
                          leadingOffset,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SelectionContainer.disabled(
                          child: _buildChevron(expanded, iconSize),
                        ),
                        if (hasCheckbox && !node.isClosingBracket) ...[
                          SizedBox(width: contentGap),
                          SelectionContainer.disabled(
                            child: _buildCheckbox(
                              selectionExtent: selectionExtent,
                              isSelected: isSelected,
                              isPartiallySelected: isPartiallySelected,
                              inactiveColor: checkboxInactiveColor,
                            ),
                          ),
                        ],
                        SizedBox(width: contentGap),
                        Expanded(child: content),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (showRowActions &&
              (!node.isClosingBracket ||
                  (!widget.readOnly && widget.onInsert != null)))
            _buildRowActions(scheme),
        ],
      ),
    );

    final hoverColor =
        widget.style.palette.hoverFill ??
        (widget.style.palette.foreground ?? widget.style.palette.bracket)
            .withValues(alpha: 0.05);
    final decorated = <Widget>[
      if (visuallySelected)
        Positioned.fill(
          child: CustomPaint(
            painter: SelectionHighlightPainter(
              fillColor: _isHovered
                  ? Color.alphaBlend(
                      hoverColor,
                      widget.style.palette.selectionFill,
                    )
                  : widget.style.palette.selectionFill,
              borderColor:
                  widget.style.palette.selectionBorder ??
                  widget.style.palette.focusRing.withValues(alpha: 0.65),
              accentColor:
                  widget.style.palette.selectionBorder ??
                  widget.style.palette.focusRing,
              showAccentStripe: !hasCheckbox,
              mergeTop: widget.mergeSelectionTop,
              mergeBottom: widget.mergeSelectionBottom,
              textDirection: Directionality.of(context),
            ),
          ),
        )
      else if (_isHovered)
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 0.5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: hoverColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      body,
    ];

    final ring = _hasKeyboardFocus
        ? BoxDecoration(
            border: Border.all(color: widget.style.palette.focusRing, width: 2),
            borderRadius: BorderRadius.circular(4),
          )
        : null;

    final surface = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ring ?? const BoxDecoration(),
      child: Stack(fit: StackFit.expand, children: decorated),
    );

    if (widget.isSticky) {
      // Pinned copies never take focus or add semantics: the real row already
      // exists, and the tree scrolls to it on tap.
      return SizedBox(
        height: widget.rowHeight,
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => widget.onStickyTap?.call(node),
            child: surface,
          ),
        ),
      );
    }

    return SizedBox(
      height: widget.rowHeight,
      child: Focus(
        focusNode: widget.focusNode,
        canRequestFocus: widget.isActive,
        onKeyEvent: _onKey,
        onFocusChange: (hasFocus) {
          setState(() => _hasKeyboardFocus = hasFocus);
          widget.onFocused(hasFocus ? node.id : null);
        },
        child: Semantics(
          container: true,
          button: node.isCollection,
          expanded: node.isCollection ? expanded : null,
          selected: widget.enableSelection && !node.isClosingBracket
              ? isSelected
              : null,
          label: _semanticLabel(),
          customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
            if (!node.isClosingBracket)
              CustomSemanticsAction(
                label: node.isCollection
                    ? widget.strings.copyJson
                    : widget.strings.copyValue,
              ): _copyValue,
            CustomSemanticsAction(label: widget.strings.copyPath): _copyPath,
            if (widget.enableSelection && !node.isClosingBracket)
              CustomSemanticsAction(
                label: isSelected
                    ? widget.strings.deselect
                    : widget.strings.select,
              ): () =>
                  widget.onToggleSelection(node, range: false),
            if (widget.enableContextMenu)
              CustomSemanticsAction(label: widget.strings.openMenu): () =>
                  widget.onContextMenu(node, _rowMenuPosition()),
            if (!widget.readOnly && widget.onEdit != null)
              CustomSemanticsAction(label: widget.strings.edit.edit):
                  widget.onEdit!,
            if (!widget.readOnly && widget.onInsert != null)
              CustomSemanticsAction(label: widget.strings.edit.insert):
                  widget.onInsert!,
            if (!widget.readOnly && widget.onDuplicate != null)
              CustomSemanticsAction(label: widget.strings.edit.duplicate):
                  widget.onDuplicate!,
            if (!widget.readOnly && widget.onRemove != null)
              CustomSemanticsAction(label: widget.strings.edit.remove):
                  widget.onRemove!,
          },
          onTap: node.isCollection ? () => widget.onToggle(node) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPressStart: widget.enableContextMenu
                ? (details) =>
                      widget.onContextMenu(node, details.globalPosition)
                : null,
            child: InkWell(
              canRequestFocus: false,
              excludeFromSemantics: true,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              onTap: () {
                widget.onFocused(node.id);
                widget.focusNode?.requestFocus();
                final keyboard = HardwareKeyboard.instance;
                final ctrl =
                    keyboard.isControlPressed || keyboard.isMetaPressed;
                final shift = keyboard.isShiftPressed;
                if (widget.enableSelection && (ctrl || shift)) {
                  // Modifier clicks never toggle collections; they only change
                  // selection (range selection when Shift is held).
                  widget.onToggleSelection(
                    node,
                    range: shift,
                    replace: shift && !ctrl,
                  );
                  return;
                }
                final selectOnTap =
                    widget.selectOnRowTap &&
                    widget.enableSelection &&
                    !node.isClosingBracket;
                if (widget.enableSelection &&
                    !node.isClosingBracket &&
                    !selectOnTap) {
                  widget.controller.setSelectionAnchor(node);
                }
                if (selectOnTap) {
                  widget.onToggleSelection(node, range: false, replace: false);
                }
                if (node.isCollection &&
                    widget.expandOnRowTap &&
                    !selectOnTap) {
                  widget.onToggle(node);
                }
                widget.onNodeTap?.call(node);
              },
              onSecondaryTapDown: widget.enableContextMenu
                  ? (details) =>
                        widget.onContextMenu(node, details.globalPosition)
                  : null,
              child: surface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChevron(bool expanded, double iconSize) {
    if (!widget.node.isCollection) return SizedBox(width: iconSize);
    final color = widget.style.palette.bracket.withValues(alpha: 0.7);
    final Widget icon;
    if (widget.style.icons.expanded == Icons.expand_more &&
        widget.style.icons.collapsed == Icons.chevron_right) {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final turns = expanded ? (rtl ? -0.25 : 0.25) : 0.0;
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : widget.style.expandAnimationDuration;
      icon = AnimatedRotation(
        turns: turns,
        duration: duration,
        child: Icon(Icons.chevron_right, size: iconSize, color: color),
      );
    } else {
      icon = Icon(
        expanded ? widget.style.icons.expanded : widget.style.icons.collapsed,
        size: iconSize,
        color: color,
      );
    }
    if (!widget.isSticky &&
        widget.expandOnRowTap &&
        !(widget.selectOnRowTap && widget.enableSelection)) {
      return icon;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onToggle(widget.node),
      child: icon,
    );
  }

  Widget _buildCheckbox({
    required double selectionExtent,
    required bool isSelected,
    required bool isPartiallySelected,
    required Color inactiveColor,
  }) {
    return SizedBox(
      width: selectionExtent,
      height: selectionExtent,
      child: IconButton(
        padding: EdgeInsets.zero,
        style: const ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        constraints: BoxConstraints.tightFor(
          width: selectionExtent,
          height: selectionExtent,
        ),
        icon: Icon(
          isSelected
              ? widget.style.icons.checkboxChecked
              : isPartiallySelected
              ? widget.style.icons.checkboxIndeterminate
              : widget.style.icons.checkboxUnchecked,
          size: JsonTreeChromeMetrics.checkboxIconSizeFor(
            scaledFontSize: widget.fontSize,
            selectionExtent: selectionExtent,
          ),
          color: isSelected || isPartiallySelected
              ? widget.style.palette.focusRing
              : inactiveColor,
        ),
        tooltip: isSelected ? widget.strings.deselect : widget.strings.select,
        onPressed: () => widget.onToggleSelection(
          widget.node,
          range: HardwareKeyboard.instance.isShiftPressed,
          replace: false,
        ),
      ),
    );
  }
}
