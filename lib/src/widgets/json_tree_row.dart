import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_editing_target.dart';
import '../controller/json_tree_session.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../core/json_schema.dart';
import '../core/json_tree_format.dart';
import '../l10n/json_tree_strings.dart';
import '../painters/indent_guide_painter.dart';
import '../painters/selection_highlight_painter.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_editor_guide_style.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_inline_editor.dart';
import 'json_tree_row_data.dart';
import 'json_editor_value_display.dart';
import 'json_value_typing.dart';
import 'row_actions.dart';
import 'row_text_builder.dart';

/// Opens a row's context menu at [position].
///
/// [kind] is the pointer that triggered it for taps and long presses, or
/// `null` for keyboard and row-action invocations.
typedef JsonTreeRowContextMenu = void Function(
  JsonNode node,
  Offset? position, {
  PointerDeviceKind? kind,
});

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
    this.isContextMenuTarget = false,
    this.showFocusRing = true,
    this.onKeyboardActivity,
    this.isRowSelected = false,
    this.mergeSelectionTop = false,
    this.mergeSelectionBottom = false,
    required this.rowHeight,
    required this.fontSize,
    required this.style,
    required this.strings,
    this.format = JsonTreeFormat.defaults,
    required this.session,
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
    this.rowActionsVisibility = JsonEditorRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.enableTextSelection = false,
    this.readOnly = true,
    this.enableEditShortcuts = true,
    this.isEditable = false,
    this.canEditKey = false,
    this.canEditValue = false,
    this.narrowLayoutBreakpoint = 520,
    this.onEdit,
    this.onInsert,
    this.onMore,
    this.onDuplicate,
    this.onRemove,
    this.onEditKey,
    this.onDismissContextMenu,
    this.isEditingRow = false,
    this.inlineField = JsonTreeEditField.value,
    this.inlineEnumValues,
    this.onInlineEnumMenuOpen,
    this.inlineController,
    this.inlineFocusNode,
    this.inlineError,
    this.inlineProvisional = false,
    this.valueTyping = JsonValueTyping.preserve,
    this.onInlineChanged,
    this.onInlineSubmitted,
    this.onBeginInlineEdit,
    this.onToggleBoolean,
    this.horizontalController,
    this.viewportWidth,
    this.rowWidth,
    this.activeTransition,
    this.activeIdListenable,
  });

  /// The row's node.
  final JsonNode node;

  /// Index within visible rows.
  final int visibleIndex;

  /// Whether this is the roving-tabindex active row.
  final bool isActive;

  /// Whether this is the active search match.
  final bool isCurrentMatch;

  /// Whether a context menu or action sheet is currently open for this row.
  final bool isContextMenuTarget;

  /// Whether keyboard focus rings should be drawn when this row has focus.
  final bool showFocusRing;

  /// Called when a keyboard interaction occurs on this row so the tree can
  /// enable keyboard focus visuals.
  final VoidCallback? onKeyboardActivity;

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
  final JsonEditorStyle style;

  /// Localized strings.
  final JsonEditorStrings strings;

  /// Tree label formatting (brackets, indices, quoted keys, root label).
  final JsonTreeFormat format;

  /// Tree session supplying expansion, selection, and search state.
  final JsonTreeSession session;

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
  final JsonTreeRowContextMenu onContextMenu;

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
  final JsonEditorValueBuilder? valueBuilder;

  /// Whether context menus are enabled.
  final bool enableContextMenu;

  /// Whether selection is enabled.
  final bool enableSelection;

  /// Whether tapping anywhere on a collection row toggles expansion.
  final bool expandOnRowTap;

  /// When the row's overlay action bar is shown.
  final JsonEditorRowActionsVisibility rowActionsVisibility;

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

  /// Whether the row's object property key may be edited.
  final bool canEditKey;

  /// Whether the row's value may be edited.
  final bool canEditValue;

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

  /// Whether this row hosts the tree's active inline edit session.
  ///
  /// Editing rows are kept alive while virtualized so scrolling never discards
  /// the draft text or focus.
  final bool isEditingRow;

  /// The field the inline editor edits: the key or the value.
  final JsonTreeEditField inlineField;

  /// Schema `enum` values offered by the inline editor for this row.
  final List<Object?>? inlineEnumValues;

  /// Notified while the inline editor's enum menu is open.
  final ValueChanged<bool>? onInlineEnumMenuOpen;

  /// Text controller of the tree's edit session.
  final TextEditingController? inlineController;

  /// Focus node of the tree's edit session.
  final FocusNode? inlineFocusNode;

  /// Localized validation message shown by the inline editor, or `null`.
  final String? inlineError;

  /// Whether the edited node is an uncommitted provisional insert.
  final bool inlineProvisional;

  /// How inline drafts are converted to JSON values.
  final JsonValueTyping valueTyping;

  /// Called on every inline text change.
  final ValueChanged<String>? onInlineChanged;

  /// Called when the inline field reports a submit action.
  final VoidCallback? onInlineSubmitted;

  /// Starts an inline edit session for [node] on the given field.
  ///
  /// `kind` is the pointer that started the edit when it came from a tap, or
  /// `null` for keyboard and row-action invocations.
  final void Function(
    JsonNode node,
    JsonTreeEditField field, {
    PointerDeviceKind? kind,
  })?
  onBeginInlineEdit;

  /// Toggles a boolean node's value.
  final ValueChanged<JsonNode>? onToggleBoolean;

  /// Optional horizontal scroll controller used to keep overlay actions pinned
  /// to the visible viewport edge.
  final ScrollController? horizontalController;

  /// Bounded viewport width for positioning pinned row actions.
  final double? viewportWidth;

  /// Total horizontal content width for positioning pinned row actions.
  final double? rowWidth;

  /// Optional targeted transition notifier for roving-tabindex focus moves.
  ///
  /// When provided by `JsonTree`, focus moves rebuild only the two rows whose
  /// active state flipped rather than the whole tree.
  @internal
  final ValueListenable<({JsonNodeId? prev, JsonNodeId? next})?>?
  activeTransition;

  /// Optional source of truth for the current roving-tabindex active node id.
  @internal
  final ValueListenable<JsonNodeId?>? activeIdListenable;

  @override
  State<JsonTreeRow> createState() => _JsonTreeRowState();
}

class _JsonTreeRowState extends State<JsonTreeRow>
    with AutomaticKeepAliveClientMixin<JsonTreeRow> {
  bool _isHovered = false;

  /// Whether the pointer is over the schema badge, whose own tooltip owns
  /// the hover then (the row tooltip must not double up).
  bool _badgeHovered = false;

  /// Last known pointer position inside the row, for re-arming the tooltip
  /// when the pointer slides between the badge and the row text.
  Offset? _hoverPosition;
  bool _hasKeyboardFocus = false;
  TapGestureRecognizer? _linkRecognizer;
  String? _currentLinkUrl;
  String? _copiedKind;
  Timer? _copyTimer;
  static const _feedbackDuration = Duration(milliseconds: 1500);

  /// Diagnostic codes that describe the row's own value token and render
  /// as a wavy underline on it instead of a badge.
  static const Set<String> _leafDiagnosticCodes = {
    'type',
    'enum',
    'const',
    'minimum',
    'maximum',
    'exclusiveMinimum',
    'exclusiveMaximum',
    'multipleOf',
    'minLength',
    'maxLength',
    'pattern',
    'falseSchema',
    'anyOf',
    'oneOf',
    'not',
  };

  static const int _tooltipMaxChars = 2000;
  static const Duration _tooltipDelay = Duration(milliseconds: 500);

  final OverlayPortalController _valueTooltip = OverlayPortalController();
  final LayerLink _tooltipLink = LayerLink();
  Timer? _tooltipTimer;
  String? _tooltipMessage;
  bool _tooltipAbove = false;
  bool _tooltipAlignEnd = false;
  double? _availableTextWidth;

  void _recordAvailableTextWidth(double width) => _availableTextWidth = width;

  // Manual double-tap detection: InkWell.onDoubleTap would delay every single
  // tap by the double-tap timeout, so taps stay immediate and the second tap is
  // recognized here instead.
  // Populated via a lightweight Builder only on editable rows: read-only rows
  // never need it for double-tap hit testing or the empty-string affordance,
  // avoiding per-row GlobalKey registrations in BuildOwner.
  BuildContext? _rowTextContext;
  JsonNodeId? _lastTapNodeId;
  int _lastTapMicros = 0;
  Offset? _lastTapPosition;
  Offset? _currentTapPosition;
  PointerDeviceKind? _lastPointerKind;
  JsonTreeEditField? _hoveredField;
  JsonTreeEditField? _focusedField;
  int _keyPrefixEndOffset = 0;

  static const int _semanticValueMaxChars = 512;
  static final List<List<bool>> _allTrueGuideCache = List<List<bool>>.generate(
    65,
    (d) => List<bool>.filled(d, true),
  );

  bool get _resolvedIsActive => widget.activeIdListenable != null
      ? widget.activeIdListenable!.value == widget.node.id
      : widget.isActive;

  void _onActiveTransition() {
    final change = widget.activeTransition?.value;
    if (change == null || !mounted) return;
    final id = widget.node.id;
    if (id == change.prev || id == change.next) {
      setState(() {});
    }
  }

  @override
  bool get wantKeepAlive => widget.isEditingRow;

  @override
  void initState() {
    super.initState();
    widget.activeTransition?.addListener(_onActiveTransition);
    _syncLink();
  }

  @override
  void didUpdateWidget(covariant JsonTreeRow old) {
    super.didUpdateWidget(old);
    if (widget.activeTransition != old.activeTransition) {
      old.activeTransition?.removeListener(_onActiveTransition);
      widget.activeTransition?.addListener(_onActiveTransition);
    }
    if (old.node.id != widget.node.id) {
      _hideValueTooltip();
      _focusedField = null;
      _availableTextWidth = null;
    }
    if (old.isEditingRow != widget.isEditingRow) {
      _lastTapNodeId = null;
      if (widget.isEditingRow) _focusedField = null;
      updateKeepAlive();
    }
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
    widget.activeTransition?.removeListener(_onActiveTransition);
    _rowTextContext = null;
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
    // A key press ends any pending double-click pair.
    _lastTapNodeId = null;
    _lastTapPosition = null;
    // While the inline editor owns focus, every key belongs to its text field.
    // Its own focus node handles Enter, Escape, Tab, and Shift+Tab first; the
    // remaining keys (Delete, Ctrl+Z, Space, arrows, ...) must reach the field
    // untouched instead of triggering tree shortcuts.
    if (!widget.readOnly && widget.session.isEditing) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;

    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      widget.onKeyboardActivity?.call();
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
        !widget.session.isEditing) {
      final result = widget.onEditKey!(widget.node, event);
      if (result == KeyEventResult.handled) return result;
    }

    if (!widget.readOnly && widget.enableEditShortcuts && !ctrl) {
      if (key == LogicalKeyboardKey.f2) {
        if (widget.canEditKey &&
            widget.node.key != null &&
            widget.onBeginInlineEdit != null) {
          widget.onBeginInlineEdit!(widget.node, JsonTreeEditField.key);
          return KeyEventResult.handled;
        }
        if (widget.canEditValue &&
            !widget.node.isCollection &&
            !widget.node.isClosingBracket &&
            widget.onBeginInlineEdit != null) {
          widget.onBeginInlineEdit!(widget.node, JsonTreeEditField.value);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      }
      if (key == LogicalKeyboardKey.enter && !widget.node.isCollection) {
        if (_focusedField == JsonTreeEditField.key &&
            widget.canEditKey &&
            widget.node.key != null &&
            widget.onBeginInlineEdit != null) {
          widget.onBeginInlineEdit!(widget.node, JsonTreeEditField.key);
          return KeyEventResult.handled;
        }
        if (widget.node.kind == JsonNodeKind.boolean) {
          if (widget.onToggleBoolean == null) return KeyEventResult.ignored;
          widget.onToggleBoolean!(widget.node);
          return KeyEventResult.handled;
        }
        if (widget.canEditValue &&
            !widget.node.isClosingBracket &&
            widget.onBeginInlineEdit != null) {
          widget.onBeginInlineEdit!(widget.node, JsonTreeEditField.value);
          return KeyEventResult.handled;
        }
      }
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
      if (_focusedField != null) {
        setState(() => _focusedField = null);
        return KeyEventResult.handled;
      }
      if (widget.onDismissContextMenu?.call() ?? false) {
        return KeyEventResult.handled;
      }
      if (widget.session.hasSearchQuery) {
        widget.onClearSearch();
        return KeyEventResult.handled;
      }
      if (widget.enableSelection && widget.session.hasSelection) {
        widget.session.clearSelection();
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (widget.node.isCollection) {
        if (!widget.session.isExpanded(widget.node)) {
          widget.session.setExpanded(widget.node, true);
        } else {
          widget.onNavigate(widget.node, LogicalKeyboardKey.arrowRight);
        }
        return KeyEventResult.handled;
      }
      if (!widget.readOnly && !widget.node.isClosingBracket) {
        final nextField = switch (_focusedField) {
          null =>
            widget.canEditKey && widget.node.key != null
                ? JsonTreeEditField.key
                : (widget.canEditValue ? JsonTreeEditField.value : null),
          JsonTreeEditField.key =>
            widget.canEditValue
                ? JsonTreeEditField.value
                : JsonTreeEditField.key,
          JsonTreeEditField.value => JsonTreeEditField.value,
        };
        if (nextField != null) {
          if (_focusedField != nextField) {
            setState(() => _focusedField = nextField);
          }
          return KeyEventResult.handled;
        }
      }
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (!widget.node.isCollection && _focusedField != null) {
        final prevField = switch (_focusedField!) {
          JsonTreeEditField.value =>
            widget.canEditKey && widget.node.key != null
                ? JsonTreeEditField.key
                : null,
          JsonTreeEditField.key => null,
        };
        setState(() => _focusedField = prevField);
        return KeyEventResult.handled;
      }
      if (widget.node.isCollection && widget.session.isExpanded(widget.node)) {
        widget.session.setExpanded(widget.node, false);
      } else {
        widget.onNavigate(widget.node, LogicalKeyboardKey.arrowLeft);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.asterisk ||
        key == LogicalKeyboardKey.numpadMultiply) {
      if (widget.node.isCollection) {
        widget.session.expandSubtree(widget.node);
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
    _hoverPosition = event.position;
    _scheduleValueTooltip(event.position);
  }

  void _onHoverExit(PointerExitEvent event) {
    setState(() => _isHovered = false);
    _badgeHovered = false;
    _hoverPosition = null;
    _hideValueTooltip();
  }

  /// Arms the full-value tooltip after a short hover delay.
  ///
  /// Truncation is only measured once the delay elapses, so hovering never
  /// costs a text layout per row.
  void _scheduleValueTooltip(Offset position) {
    _tooltipTimer?.cancel();
    _tooltipTimer = null;
    if (!widget.allowValueTooltip || widget.isEditingRow) return;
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
    final node = widget.node;
    final problems = widget.isSticky
        ? const <JsonSchemaDiagnostic>[]
        : widget.session.diagnosticsForNode(node);
    // One tooltip system, partitioned by hover target: the badge shows
    // badge-rendered problems; the row shows squiggle-rendered problems
    // plus any truncated full value. The two never stack.
    final isLeafValue =
        node.kind == JsonNodeKind.string ||
        node.kind == JsonNodeKind.number ||
        node.kind == JsonNodeKind.boolean ||
        node.kind == JsonNodeKind.nullValue;
    bool isSquiggled(JsonSchemaDiagnostic d) =>
        isLeafValue && _leafDiagnosticCodes.contains(d.code);
    final String message;
    if (_badgeHovered) {
      message = [
        for (final d in problems)
          if (!isSquiggled(d)) d.message,
      ].join('\n');
      if (message.isEmpty) return;
    } else {
      final problemText = [
        for (final d in problems)
          if (isSquiggled(d)) d.message,
      ].join('\n');
      var available = _availableTextWidth;
      if (available == null) {
        final box = context.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          final iconSize = widget.fontSize * 1.4;
          final leading =
              widget.node.depth * widget.style.metrics.indentWidth +
              widget.style.metrics.horizontalPadding +
              iconSize +
              8;
          available = math.max(0.0, box.size.width - leading);
        }
      }
      final fullValue = _fullValueText();
      final truncatedText =
          fullValue != null &&
              fullValue.isNotEmpty &&
              available != null &&
              _isRowTruncated(available)
          ? (fullValue.length > _tooltipMaxChars
                ? '${fullValue.substring(0, _tooltipMaxChars)}…'
                : fullValue)
          : null;
      if (problemText.isEmpty && truncatedText == null) return;
      message = [
        ?(problemText.isEmpty ? null : problemText),
        ?truncatedText,
      ].join('\n\n');
    }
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
    final expanded = widget.session.isExpanded(node);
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
      format: widget.format,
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

  String _semanticLabel(List<JsonSchemaDiagnostic> diagnostics) {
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
        widget.format.rootLabel != null &&
        widget.format.rootLabel!.isNotEmpty) {
      parts.add(widget.format.rootLabel!);
    }
    switch (node.kind) {
      case JsonNodeKind.circularReference:
        parts.add(strings.circularReference);
      case JsonNodeKind.string:
        final s = node.value as String;
        if (s.length > _semanticValueMaxChars) {
          parts.add('"${s.substring(0, _semanticValueMaxChars)}…"');
        } else {
          parts.add('"$s"');
        }
      case JsonNodeKind.number:
      case JsonNodeKind.boolean:
      case JsonNodeKind.nullValue:
        parts.add('${node.value}');
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        final kind = node.isObject ? strings.object : strings.array;
        final state = widget.session.isExpanded(node)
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
    for (final diagnostic in diagnostics) {
      parts.add(diagnostic.message);
    }
    return parts.join(', ');
  }

  /// Resolves the custom value display for this row.
  ///
  /// Only primitive values and collapsed collections qualify; expanded
  /// collections, closing brackets, and circular references keep the default
  /// rendering.
  JsonEditorValueDisplay? _resolveValueDisplay(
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
      JsonEditorValueDetails(
        node: node,
        isExpanded: expanded,
        defaultText: defaultRowValueText(
          node: node,
          style: widget.style,
          format: widget.format,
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
    if (widget.style.guides.layout == JsonEditorGuideLayout.code ||
        widget.format.showBrackets) {
      // In code-guide layout every expanded ancestor scope encloses this row;
      // when closing brackets are shown every expanded ancestor also closes
      // strictly below this row.
      return node.depth < _allTrueGuideCache.length
          ? _allTrueGuideCache[node.depth]
          : List<bool>.filled(node.depth, true);
    }
    return widget.session.treeGuideFlagsAt(widget.visibleIndex);
  }

  Color _guideColor(Color rowSurface) {
    if (!widget.style.guides.visible) return Colors.transparent;
    if (widget.style.guides.color != null) return widget.style.guides.color!;
    final base = widget.style.palette.bracket;
    final dark = relativeLuminance(rowSurface) < 0.2;
    return base.withValues(alpha: dark ? 0.35 : 0.5);
  }

  Widget _buildRowActions(
    ColorScheme scheme, {
    required bool visuallySelected,
    required Color hoverColor,
  }) {
    final paletteBg = widget.style.palette.background;
    final baseBg = paletteBg != null && paletteBg.a > 0
        ? paletteBg
        : scheme.surface;
    final Color effectiveBg;
    if (visuallySelected) {
      final selectedBg = Color.alphaBlend(
        widget.style.palette.selectionFill,
        baseBg,
      );
      effectiveBg = _isHovered || widget.isContextMenuTarget
          ? Color.alphaBlend(hoverColor, selectedBg)
          : selectedBg;
    } else if (widget.isContextMenuTarget) {
      effectiveBg = Color.alphaBlend(
        widget.style.palette.focusRing.withValues(alpha: 0.12),
        baseBg,
      );
    } else if (_isHovered) {
      effectiveBg = Color.alphaBlend(hoverColor, baseBg);
    } else {
      effectiveBg = baseBg;
    }
    final isNarrow =
        (widget.viewportWidth ?? MediaQuery.sizeOf(context).width) <
        widget.narrowLayoutBreakpoint;
    final actions = SelectionContainer.disabled(
      child: JsonTreeRowActions(
        node: widget.node,
        style: widget.style,
        strings: widget.strings,
        backgroundColor: effectiveBg,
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
    super.build(context);
    final node = widget.node;
    final scheme = Theme.of(context).colorScheme;
    final rowTextDirection = Directionality.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final selectionExtent = JsonEditorChromeMetrics.selectionExtentFor(
      widget.style.metrics,
    );
    final hasCheckbox =
        widget.enableSelection &&
        widget.style.selectionIndicator ==
            JsonEditorSelectionIndicator.checkbox;
    final diagnostics = widget.isSticky
        ? const <JsonSchemaDiagnostic>[]
        : widget.session.diagnosticsForNode(node);
    final rowBg = widget.style.palette.background ?? scheme.surface;
    final errorColor = widget.style.palette.error ?? scheme.error;
    Color warningColor = const Color(0xFFB45309);
    var hasDiagnosticError = false;
    Color? squiggleColor;
    var badgeDiagnosticsEmpty = true;
    if (diagnostics.isNotEmpty) {
      final isDark =
          ThemeData.estimateBrightnessForColor(rowBg) == Brightness.dark;
      if (isDark) warningColor = const Color(0xFFFBBF24);
      final isLeafValue =
          node.kind == JsonNodeKind.string ||
          node.kind == JsonNodeKind.number ||
          node.kind == JsonNodeKind.boolean ||
          node.kind == JsonNodeKind.nullValue;
      var hasSquiggle = false;
      var hasSquiggleError = false;
      for (final d in diagnostics) {
        if (isLeafValue && _leafDiagnosticCodes.contains(d.code)) {
          hasSquiggle = true;
          if (d.severity == JsonSchemaDiagnosticSeverity.error) {
            hasSquiggleError = true;
          }
        } else {
          badgeDiagnosticsEmpty = false;
          if (d.severity == JsonSchemaDiagnosticSeverity.error) {
            hasDiagnosticError = true;
          }
        }
      }
      if (hasSquiggle) {
        squiggleColor = hasSquiggleError ? errorColor : warningColor;
      }
    }
    final contentGap = widget.style.metrics.verticalPadding <= 0 ? 2.0 : 4.0;
    final iconSize = widget.fontSize * 1.4;
    final matchColor = widget.isCurrentMatch
        ? (widget.style.palette.currentMatchFill ?? scheme.primary)
        : (widget.style.palette.matchFill ?? scheme.primaryContainer);
    final matchTextColor = widget.isCurrentMatch
        ? widget.style.palette.currentMatchText
        : widget.style.palette.matchText;
    final isSelected = widget.session.isSelected(node);
    final isPartiallySelected =
        !isSelected && widget.session.isPartiallySelected(node);
    final visuallySelected = widget.isRowSelected || isSelected;
    final showRowActions =
        !widget.isEditingRow &&
        (_isHovered ||
            _hasKeyboardFocus ||
            widget.rowActionsVisibility ==
                JsonEditorRowActionsVisibility.always);
    final expanded = widget.session.isExpanded(node);
    final valueDisplay = _resolveValueDisplay(context, node, expanded);
    final leadingOffset = widget.style.metrics.horizontalPadding;
    final checkboxInactiveColor =
        widget.style.palette.actionIcon ??
        widget.style.palette.foreground ??
        widget.style.palette.bracket;

    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    final hoverColor =
        widget.style.palette.hoverFill ?? foreground.withValues(alpha: 0.05);
    final tokenHoverFill = foreground.withValues(alpha: 0.10);
    final editingInlineRequested =
        widget.isEditingRow &&
        widget.inlineController != null &&
        widget.inlineFocusNode != null;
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
        hasSearchQuery: widget.session.hasSearchQuery,
        searchRegExp: widget.session.searchRegExp,
        matchColor: matchColor,
        matchTextColor: matchTextColor,
        style: widget.style,
        strings: widget.strings,
        valueDisplay: valueDisplay,
      ),
    );
    final needDefaultSpans =
        editingInlineRequested || customContent == null || !widget.readOnly;
    final RowSpanDetails? spanDetails = !widget.readOnly && needDefaultSpans
        ? buildRowSpansDetailed(
            node: node,
            style: widget.style,
            format: widget.format,
            strings: widget.strings,
            isExpanded: expanded,
            searchRegExp: widget.session.searchRegExp,
            matchColor: matchColor,
            matchTextColor: matchTextColor,
            linkUrl: _currentLinkUrl,
            linkRecognizer: _linkRecognizer,
            valueDisplay: valueDisplay,
            textDirection: rowTextDirection,
            hoveredField: widget.isEditingRow ? null : _hoveredField,
            hoverFill: tokenHoverFill,
            focusedField:
                !widget.isEditingRow &&
                    _hasKeyboardFocus &&
                    widget.showFocusRing
                ? _focusedField
                : null,
            focusFill: widget.style.palette.focusRing.withValues(alpha: 0.22),
            focusUnderlineColor: widget.style.palette.focusRing,
            errorDecorationColor: squiggleColor,
          )
        : null;
    _keyPrefixEndOffset = spanDetails?.keyPrefixEndOffset ?? 0;
    final bool editing = editingInlineRequested && spanDetails != null;
    final Widget rowContent;
    if (editing) {
      rowContent = JsonTreeInlineEditor(
        node: node,
        field: widget.inlineField,
        controller: widget.inlineController!,
        focusNode: widget.inlineFocusNode!,
        error: widget.inlineError,
        isProvisional: widget.inlineProvisional,
        style: widget.style,
        strings: widget.strings,
        valueTyping: widget.valueTyping,
        rowHeight: widget.rowHeight,
        spans: spanDetails,
        enumValues: widget.inlineEnumValues,
        onEnumMenuOpen: widget.onInlineEnumMenuOpen,
        onChanged: widget.onInlineChanged ?? (_) {},
        onSubmitted: widget.onInlineSubmitted ?? () {},
      );
    } else if (customContent != null) {
      rowContent = customContent;
    } else if (spanDetails != null && _showsEmptyStringAffordance(node)) {
      rowContent = _buildEmptyStringAffordance(spanDetails.keySpans);
    } else {
      final List<InlineSpan> rowSpans =
          spanDetails?.spans ??
          buildRowSpans(
            node: node,
            style: widget.style,
            format: widget.format,
            strings: widget.strings,
            isExpanded: expanded,
            searchRegExp: widget.session.searchRegExp,
            matchColor: matchColor,
            matchTextColor: matchTextColor,
            linkUrl: _currentLinkUrl,
            linkRecognizer: _linkRecognizer,
            valueDisplay: valueDisplay,
            textDirection: rowTextDirection,
            errorDecorationColor: squiggleColor,
          );
      if (widget.readOnly) {
        _rowTextContext = null;
        rowContent = Text.rich(
          TextSpan(children: rowSpans),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      } else {
        rowContent = Builder(
          builder: (textContext) {
            _rowTextContext = textContext;
            return Text.rich(
              TextSpan(children: rowSpans),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
          },
        );
      }
    }
    // Mount the hover-truncation width probe and OverlayPortal lazily only while
    // hovered or displaying a tooltip so unhovered scroll rows pay zero overhead.
    final Widget content =
        !editing &&
            widget.allowValueTooltip &&
            (_isHovered || _tooltipMessage != null)
        ? _MaxWidthProbe(
            onLayout: _recordAvailableTextWidth,
            child: _buildTooltipAnchor(context, rowContent),
          )
        : rowContent;

    final Widget interactiveTextArea =
        !widget.readOnly &&
            !widget.isEditingRow &&
            !node.isClosingBracket &&
            widget.onEdit != null
        ? MouseRegion(
            cursor:
                _hoveredField == JsonTreeEditField.value &&
                    node.kind == JsonNodeKind.boolean
                ? SystemMouseCursors.click
                : (_hoveredField != null
                      ? SystemMouseCursors.text
                      : MouseCursor.defer),
            onHover: (event) {
              final hit = _hitTestHoverField(event.position);
              final JsonTreeEditField? next;
              if (hit == JsonTreeEditField.key) {
                next = node.key != null ? JsonTreeEditField.key : null;
              } else if (hit == JsonTreeEditField.value) {
                next = !node.isCollection ? JsonTreeEditField.value : null;
              } else {
                next = null;
              }
              if (next != _hoveredField) {
                setState(() => _hoveredField = next);
              }
            },
            onExit: (_) {
              if (_hoveredField != null) {
                setState(() => _hoveredField = null);
              }
            },
            child: content,
          )
        : content;

    final chevron = _buildChevron(
      expanded,
      iconSize,
      rtl: rowTextDirection == TextDirection.rtl,
      disableAnimations: disableAnimations,
    );
    final Widget leadingChevron = widget.enableTextSelection
        ? SelectionContainer.disabled(child: chevron)
        : chevron;
    final Widget? leadingCheckbox =
        hasCheckbox && !node.isClosingBracket && !node.isRangeChunk
        ? (widget.enableTextSelection
              ? SelectionContainer.disabled(
                  child: _buildCheckbox(
                    selectionExtent: selectionExtent,
                    isSelected: isSelected,
                    isPartiallySelected: isPartiallySelected,
                    inactiveColor: checkboxInactiveColor,
                  ),
                )
              : _buildCheckbox(
                  selectionExtent: selectionExtent,
                  isSelected: isSelected,
                  isPartiallySelected: isPartiallySelected,
                  inactiveColor: checkboxInactiveColor,
                ))
        : null;

    final Widget middleContent;
    if (!badgeDiagnosticsEmpty && !widget.isEditingRow) {
      middleContent = Row(
        children: [
          Flexible(child: interactiveTextArea),
          const SizedBox(width: 6),
          MouseRegion(
            onEnter: (event) {
              _badgeHovered = true;
              _hoverPosition = event.position;
              _hideValueTooltip();
              _scheduleValueTooltip(event.position);
            },
            onExit: (_) {
              _badgeHovered = false;
              _hideValueTooltip();
              final position = _hoverPosition;
              if (_isHovered && position != null) {
                _scheduleValueTooltip(position);
              }
            },
            child: Icon(
              hasDiagnosticError
                  ? widget.style.icons.error
                  : widget.style.icons.warning,
              size: iconSize * 0.9,
              color: hasDiagnosticError ? errorColor : warningColor,
            ),
          ),
        ],
      );
    } else if (widget.readOnly && customContent == null) {
      middleContent = interactiveTextArea;
    } else {
      middleContent = Align(
        alignment: AlignmentDirectional.centerStart,
        child: interactiveTextArea,
      );
    }

    final Widget paddedRow = Padding(
      padding: EdgeInsetsDirectional.only(
        start: node.depth * widget.style.metrics.indentWidth + leadingOffset,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          leadingChevron,
          if (leadingCheckbox != null) ...[
            SizedBox(width: contentGap),
            leadingCheckbox,
          ],
          SizedBox(width: contentGap),
          Expanded(child: middleContent),
        ],
      ),
    );

    final showGuides =
        widget.style.guides.visible &&
        (node.depth > 0 || node.isClosingBracket);
    final Widget guidedRow = showGuides
        ? CustomPaint(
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
              color: _guideColor(rowBg),
              width: widget.style.guides.width,
              textDirection: rowTextDirection,
              rowOffset: widget.visibleIndex * widget.rowHeight,
            ),
            child: paddedRow,
          )
        : paddedRow;

    final body = MouseRegion(
      cursor: widget.isEditingRow || widget.isSticky
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: _onHoverEnter,
      onHover: (event) => _hoverPosition = event.position,
      onExit: _onHoverExit,
      child: Stack(
        fit: StackFit.expand,
        alignment: AlignmentDirectional.centerStart,
        children: [
          guidedRow,
          if (showRowActions &&
              (!node.isClosingBracket ||
                  (!widget.readOnly && widget.onInsert != null)))
            _buildRowActions(
              scheme,
              visuallySelected: visuallySelected,
              hoverColor: hoverColor,
            ),
        ],
      ),
    );

    final showRowFocusRing = _hasKeyboardFocus && widget.showFocusRing;
    final decorated = <Widget>[
      if (visuallySelected)
        Positioned.fill(
          child: CustomPaint(
            painter: SelectionHighlightPainter(
              fillColor: _isHovered || widget.isContextMenuTarget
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
              showAccentStripe: !hasCheckbox && !showRowFocusRing,
              showBorder: !hasCheckbox && !showRowFocusRing,
              mergeTop: widget.mergeSelectionTop,
              mergeBottom: widget.mergeSelectionBottom,
              textDirection: rowTextDirection,
            ),
          ),
        )
      else if (_isHovered || widget.isContextMenuTarget)
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 0.5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.isContextMenuTarget
                    ? widget.style.palette.focusRing.withValues(alpha: 0.12)
                    : hoverColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      body,
    ];

    final BoxDecoration? ring = showRowFocusRing
        ? BoxDecoration(
            border: Border.all(color: widget.style.palette.focusRing, width: 2),
            borderRadius: BorderRadius.circular(4),
          )
        : widget.isContextMenuTarget
        ? BoxDecoration(
            border: Border.all(
              color: widget.style.palette.focusRing.withValues(alpha: 0.75),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(4),
          )
        : null;

    final Widget surface = Stack(
      fit: StackFit.expand,
      children: [
        ...decorated,
        if (ring != null)
          Positioned.fill(
            child: IgnorePointer(child: DecoratedBox(decoration: ring)),
          ),
      ],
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
        canRequestFocus: _resolvedIsActive,
        onKeyEvent: _onKey,
        onFocusChange: (hasFocus) {
          setState(() {
            _hasKeyboardFocus = hasFocus;
            if (!hasFocus) _focusedField = null;
          });
          widget.onFocused(hasFocus ? node.id : null);
        },
        child: Semantics(
          container: true,
          button: node.isCollection,
          expanded: node.isCollection ? expanded : null,
          selected: widget.enableSelection && !node.isClosingBracket
              ? isSelected
              : null,
          label: _semanticLabel(diagnostics),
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
          child: Listener(
            onPointerDown: (event) => _lastPointerKind = event.kind,
            // One plain detector per row: an invisible InkWell here built a
            // focus node, actions, hover region, and a second detector for
            // every row on every scroll frame.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onLongPressStart: widget.enableContextMenu
                  ? (details) => widget.onContextMenu(
                      node,
                      details.globalPosition,
                      kind: _lastPointerKind,
                    )
                  : null,
              onTapDown: editing
                  ? null
                  : (details) => _currentTapPosition = details.globalPosition,
              onTap: editing ? null : () => _handleTap(node),
              onSecondaryTapDown: widget.enableContextMenu
                  ? (details) => widget.onContextMenu(
                      node,
                      details.globalPosition,
                      kind: details.kind,
                    )
                  : null,
              child: surface,
            ),
          ),
        ),
      ),
    );
  }

  /// Whether an empty string value should render as a clickable affordance.
  bool _showsEmptyStringAffordance(JsonNode node) =>
      !widget.readOnly &&
      !widget.isEditingRow &&
      widget.onEdit != null &&
      widget.valueBuilder == null &&
      node.kind == JsonNodeKind.string &&
      node.value == '';

  /// Renders an empty string as a muted dashed-box `""` chip that starts
  /// editing when tapped, so empty strings are easy to spot.
  Widget _buildEmptyStringAffordance(List<InlineSpan> keySpans) {
    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.45);
    final spansWidget = Text.rich(
      TextSpan(
        children: [
          ...keySpans,
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: widget.onEdit,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    border: Border.all(color: muted.withValues(alpha: 0.6)),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '""',
                    style: widget.style.stringTextStyle.copyWith(color: muted),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Builder(
      builder: (textContext) {
        _rowTextContext = textContext;
        return spansWidget;
      },
    );
  }

  JsonTreeEditField? _hitTestHoverField(Offset globalPosition) {
    if (widget.rowBuilder != null) return null;
    final ctx = _rowTextContext;
    if (ctx == null || !ctx.mounted) return null;
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderParagraph) return null;
    final local = renderObject.globalToLocal(globalPosition);
    if (local.dx < 0 || local.dx > renderObject.size.width) return null;
    if (_keyPrefixEndOffset <= 0) return JsonTreeEditField.value;
    final position = renderObject.getPositionForOffset(local);
    return position.offset < _keyPrefixEndOffset
        ? JsonTreeEditField.key
        : JsonTreeEditField.value;
  }

  /// Resolves whether a double-tap landed on the key or the value.
  ///
  /// Uses the rendered `RenderParagraph` so RTL, BiDi isolates, and text
  /// scaling map the pointer to the same logical offset the span builder used
  /// for [_keyPrefixEndOffset]. Custom row builders fall back to the value.
  JsonTreeEditField _hitTestField(Offset globalPosition) {
    if (widget.rowBuilder != null || _keyPrefixEndOffset <= 0) {
      return JsonTreeEditField.value;
    }
    final ctx = _rowTextContext;
    if (ctx == null || !ctx.mounted) return JsonTreeEditField.value;
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderParagraph) return JsonTreeEditField.value;
    final position = renderObject.getPositionForOffset(
      renderObject.globalToLocal(globalPosition),
    );
    return position.offset < _keyPrefixEndOffset
        ? JsonTreeEditField.key
        : JsonTreeEditField.value;
  }

  /// Handles the second tap of a manual double-click.
  void _handleDoubleTap(JsonNode node, Offset globalPosition) {
    if (widget.readOnly) return;
    final selectOnTap =
        widget.selectOnRowTap &&
        widget.enableSelection &&
        !node.isClosingBracket;
    if (node.isCollection) {
      // The first tap toggled expansion; undo it so a double-click leaves the
      // collection exactly as it was.
      if (widget.expandOnRowTap && !selectOnTap) widget.onToggle(node);
      if (node.key != null) {
        widget.onBeginInlineEdit?.call(
          node,
          JsonTreeEditField.key,
          kind: _lastPointerKind,
        );
      }
      return;
    }
    if (node.isClosingBracket) return;
    final field = _hitTestField(globalPosition);
    if (node.kind == JsonNodeKind.boolean && field == JsonTreeEditField.value) {
      widget.onToggleBoolean?.call(node);
      return;
    }
    widget.onBeginInlineEdit?.call(node, field, kind: _lastPointerKind);
  }

  /// Single-tap handler that also recognizes the second tap of a manual
  /// double-click.
  ///
  /// `InkWell.onDoubleTap` would delay every single tap by the double-tap
  /// timeout, so the pair is detected here from the tap timestamps and
  /// positions while single taps keep responding immediately.
  void _handleTap(JsonNode node) {
    widget.onFocused(node.id);
    widget.focusNode?.requestFocus();
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;
    final position = _currentTapPosition;
    final now = DateTime.now().microsecondsSinceEpoch;
    final isDoubleTap =
        !widget.readOnly &&
        !widget.enableTextSelection &&
        !ctrl &&
        !shift &&
        position != null &&
        _lastTapNodeId == node.id &&
        _lastTapPosition != null &&
        now - _lastTapMicros < kDoubleTapTimeout.inMicroseconds &&
        (_lastTapPosition! - position).distance < kDoubleTapSlop;
    if (isDoubleTap) {
      _lastTapNodeId = null;
      _lastTapPosition = null;
      _lastTapMicros = 0;
      _handleDoubleTap(node, position);
      return;
    }
    _lastTapNodeId = node.id;
    _lastTapPosition = position;
    _lastTapMicros = now;
    if (widget.enableSelection && (ctrl || shift)) {
      // Modifier clicks never toggle collections; they only change
      // selection (range selection when Shift is held).
      widget.onToggleSelection(node, range: shift, replace: shift && !ctrl);
      return;
    }
    final selectOnTap =
        widget.selectOnRowTap &&
        widget.enableSelection &&
        !node.isClosingBracket;
    if (widget.enableSelection && !node.isClosingBracket && !selectOnTap) {
      widget.session.setSelectionAnchor(node);
    }
    if (selectOnTap) {
      widget.onToggleSelection(node, range: false, replace: false);
    }
    if (node.isCollection && widget.expandOnRowTap && !selectOnTap) {
      widget.onToggle(node);
    }
    widget.onNodeTap?.call(node);
  }

  Widget _buildChevron(
    bool expanded,
    double iconSize, {
    required bool rtl,
    required bool disableAnimations,
  }) {
    if (!widget.node.isCollection) return SizedBox(width: iconSize);
    final color = widget.style.palette.bracket.withValues(alpha: 0.7);
    final Widget icon;
    if (widget.style.icons.expanded == Icons.expand_more &&
        widget.style.icons.collapsed == Icons.chevron_right) {
      final turns = expanded ? (rtl ? -0.25 : 0.25) : 0.0;
      final duration = disableAnimations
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
    final label = isSelected ? widget.strings.deselect : widget.strings.select;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        checked: isSelected,
        label: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => widget.onToggleSelection(
              widget.node,
              range: HardwareKeyboard.instance.isShiftPressed,
              replace: false,
            ),
            child: SizedBox(
              width: selectionExtent,
              height: selectionExtent,
              child: Center(
                child: Icon(
                  isSelected
                      ? widget.style.icons.checkboxChecked
                      : isPartiallySelected
                      ? widget.style.icons.checkboxIndeterminate
                      : widget.style.icons.checkboxUnchecked,
                  size: JsonEditorChromeMetrics.checkboxIconSizeFor(
                    scaledFontSize: widget.fontSize,
                    selectionExtent: selectionExtent,
                  ),
                  color: isSelected || isPartiallySelected
                      ? widget.style.palette.focusRing
                      : inactiveColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Records the maximum width its child is laid out with, without the
/// build-during-layout cost of a `LayoutBuilder` in every row.
class _MaxWidthProbe extends SingleChildRenderObjectWidget {
  const _MaxWidthProbe({required this.onLayout, required super.child});

  final ValueChanged<double> onLayout;

  @override
  _RenderMaxWidthProbe createRenderObject(BuildContext context) =>
      _RenderMaxWidthProbe(onLayout);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMaxWidthProbe renderObject,
  ) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderMaxWidthProbe extends RenderProxyBox {
  _RenderMaxWidthProbe(this.onLayout);

  ValueChanged<double> onLayout;

  @override
  void performLayout() {
    onLayout(constraints.maxWidth);
    super.performLayout();
  }
}
