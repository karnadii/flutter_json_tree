import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_theme.dart';
import 'json_tree_mode_viewport.dart';

part 'json_tree_code_editor.dart';

/// Indentation code mode uses wherever it pretty-prints by default: the
/// viewer, the opening draft, **Format**, and **Copy JSON**.
const _codeIndent = '    ';

/// Code mode presentation of a [JsonTreeController]'s document.
///
/// Shows pretty-printed, syntax-highlighted JSON. With editing enabled the
/// view opens directly in the editor — entering code mode is the single
/// activation needed to start typing — while keeping token colors and
/// folding in the draft. Format and Minify reformat the draft, Cancel
/// reverts it to the document, and Apply parses it as one undoable edit
/// (invalid JSON is reported inline and changes nothing).
class JsonTreeCodeView extends StatefulWidget {
  /// Creates a code view bound to [controller].
  const JsonTreeCodeView({
    super.key,
    required this.controller,
    this.style,
    this.strings,
    this.readOnly = false,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.onEditRejected,
  });

  /// The controller whose document is shown and edited.
  final JsonTreeController controller;

  /// Visual style override; resolved from the theme when omitted.
  final JsonTreeStyle? style;

  /// Localized labels override.
  final JsonTreeStrings? strings;

  /// Whether text editing is disabled (viewing and copying still work).
  final bool readOnly;

  /// Whether both axes can display scrollbars.
  final bool showScrollbar;

  /// Optional visibility override for the scrollbar thumbs.
  final bool? scrollbarThumbVisibility;

  /// Called when the controller rejects an applied draft.
  final ValueChanged<JsonEditResult>? onEditRejected;

  @override
  State<JsonTreeCodeView> createState() => _JsonTreeCodeViewState();
}

class _JsonTreeCodeViewState extends State<JsonTreeCodeView> {
  final _text = _CodeBuffer();
  final _editorScroll = ScrollController(keepScrollOffset: false);
  JsonDocument? _indexedDocument;
  late _CodeLines _viewer;
  int _scrollBlock = 0;
  double _lineHeight = 1;

  void _onEditorScroll() {
    if (!_editing ||
        !_editorScroll.hasClients ||
        _text.lines.starts.length < 400) {
      return;
    }
    final block = _editorScroll.offset ~/ (_lineHeight * 64);
    if (_scrollBlock != block) setState(() => _scrollBlock = block);
  }

  JsonDocument? _draftSource;
  bool get _editing => _draftSource != null;
  bool _applying = false;
  bool _draftRestartPending = false;
  String? _error;
  Timer? _copyTimer;
  bool? _copySucceeded;
  final _focus = FocusNode();

  @override
  void didUpdateWidget(JsonTreeCodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.documentListenable.removeListener(
        _onDocumentChanged,
      );
      widget.controller.documentListenable.addListener(_onDocumentChanged);
    }
    if (widget.readOnly) {
      _draftSource = null;
      _error = null;
      return;
    }
    if (widget.controller != oldWidget.controller || oldWidget.readOnly) {
      // Rebase after the frame: swapping the draft text notifies listeners.
      if (_draftRestartPending) return;
      _draftRestartPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _draftRestartPending = false;
        if (!mounted || widget.readOnly) return;
        setState(_revertDraft);
        _saveDraft();
        _focus.requestFocus();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _editorScroll.addListener(_onEditorScroll);
    widget.controller.documentListenable.addListener(_onDocumentChanged);
    _viewer = _CodeLines(_prettyText);
    _indexedDocument = widget.controller.document;
    if (widget.readOnly) return;
    final key = widget.key;
    final saved = key is PageStorageKey
        ? PageStorage.maybeOf(context)?.readState(context, identifier: key)
        : null;
    if (saved case (final JsonDocument source, final TextEditingValue value)) {
      _draftSource = source;
      _text.value = value;
    } else {
      _startDraft();
    }
  }

  void _saveDraft() {
    final key = widget.key;
    if (key is! PageStorageKey) return;
    PageStorage.maybeOf(context)?.writeState(
      context,
      _editing ? (_draftSource!, _text.value) : null,
      identifier: key,
    );
  }

  @override
  void dispose() {
    widget.controller.documentListenable.removeListener(_onDocumentChanged);
    _editorScroll.dispose();
    _focus.dispose();
    _copyTimer?.cancel();
    _text.dispose();
    super.dispose();
  }

  JsonTreeStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  String get _prettyText => widget.controller.encode(indent: _codeIndent);

  /// Points the draft at the controller's current document, with the
  /// selection at the start and every fold expanded. Plain field writes
  /// only; callers wrap it in [setState] when a rebuild is needed.
  void _startDraft() {
    final document = widget.controller.document;
    _scrollBlock = 0;
    _text.value = TextEditingValue(
      text: document.encode(indent: _codeIndent),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _text.lines.collapsed.clear();
    _draftSource = document;
  }

  void _revertDraft() {
    _startDraft();
    _error = null;
  }

  /// A draft still carrying the source document's JSON (formatting aside)
  /// has no unsaved changes, so it may silently follow external edits
  /// instead of going stale.
  bool _isPristine(JsonDocument source) {
    final draft = _text.text;
    if (draft == source.encode(indent: _codeIndent)) return true;
    try {
      return jsonEncode(jsonDecode(draft)) == source.encode();
    } on FormatException {
      return false;
    }
  }

  void _onDocumentChanged() {
    if (!mounted || _applying || widget.readOnly) return;
    final draftSource = _draftSource;
    final document = widget.controller.document;
    if (draftSource == null || draftSource == document) return;
    // A diverged draft stays stale (see build); Cancel reverts it.
    if (!_isPristine(draftSource)) return;
    setState(_revertDraft);
    _saveDraft();
  }

  void _processDraft({bool? pretty}) {
    final strings = _resolveStrings(context);
    final controller = widget.controller;
    if (widget.readOnly || _draftSource != controller.document) return;
    final Object? decoded;
    final String encoded;
    try {
      decoded = jsonDecode(_text.text);
      encoded = pretty == true
          ? const JsonEncoder.withIndent(_codeIndent).convert(decoded)
          : jsonEncode(decoded);
    } on FormatException catch (error) {
      final offset = error.offset ?? 0;
      final before = _text.text.substring(0, offset);
      final line = '\n'.allMatches(before).length + 1;
      final column = offset - before.lastIndexOf('\n');
      _text.selection = TextSelection.collapsed(offset: offset);
      _focus.requestFocus();
      setState(() => _error = '${strings.invalidJson} ($line:$column)');
      return;
    } on JsonUnsupportedObjectError {
      setState(() => _error = strings.edit.invalidNumber);
      return;
    }
    if (pretty != null) {
      _scrollBlock = 0;
      _text.lines.collapsed.clear();
      _text.value = TextEditingValue(
        text: encoded,
        selection: const TextSelection.collapsed(offset: 0),
      );
      _saveDraft();
      setState(() => _error = null);
      _focus.requestFocus();
      return;
    }
    final root = controller.document.root;
    if (root == null) return;
    if (controller.encode() == encoded) {
      _cancel();
      return;
    }
    _applying = true;
    final JsonEditResult result;
    try {
      result = controller.applyEdit(
        JsonSetValueEdit(targetId: root.id, value: decoded),
      );
    } finally {
      _applying = false;
    }
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      setState(
        () => _error =
            result.validation.message ?? strings.edit.errorInvalidValue,
      );
      return;
    }
    // Stay in the editor on the applied document, draft text as typed.
    setState(() {
      _draftSource = controller.document;
      _error = null;
    });
    _saveDraft();
    _focus.requestFocus();
  }

  /// Discards draft changes and reverts to the current document, staying
  /// in the editor.
  void _cancel() {
    setState(_revertDraft);
    _saveDraft();
    _focus.requestFocus();
  }

  Future<void> _copyJson() async {
    var success = true;
    try {
      await Clipboard.setData(
        ClipboardData(text: _editing ? _text.text : _prettyText),
      );
    } on PlatformException {
      success = false;
    }
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copySucceeded = success);
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copySucceeded = null);
    });
  }

  Widget _toolbar(JsonTreeStrings strings, Color foreground, bool stale) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth <
            (_editing ? 500 : 300) *
                MediaQuery.textScalerOf(context).scale(14) /
                14;
        Widget action(
          String label,
          IconData icon,
          VoidCallback? callback, {
          bool primary = false,
        }) {
          if (compact) {
            return primary
                ? IconButton.filled(
                    tooltip: label,
                    icon: Icon(icon),
                    onPressed: callback,
                  )
                : IconButton(
                    tooltip: label,
                    icon: Icon(icon),
                    onPressed: callback,
                  );
          }
          final child = Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
          return primary
              ? FilledButton.icon(
                  onPressed: callback,
                  icon: Icon(icon, size: 16),
                  label: child,
                )
              : TextButton.icon(
                  onPressed: callback,
                  icon: Icon(icon, size: 16),
                  label: child,
                );
        }

        Widget copyAction() => action(
          switch (_copySucceeded) {
            true => strings.copied,
            false => strings.copyFailed,
            null => strings.copyJson,
          },
          switch (_copySucceeded) {
            true => Icons.check_rounded,
            false => Icons.error_outline,
            null => Icons.copy_rounded,
          },
          _copyJson,
        );

        final actions = [
          if (_editing) ...[
            action(
              strings.formatJson,
              Icons.format_align_left_rounded,
              stale ? null : () => _processDraft(pretty: true),
            ),
            action(
              strings.minifyJson,
              Icons.compress_rounded,
              stale ? null : () => _processDraft(pretty: false),
            ),
            copyAction(),
            action(strings.edit.cancel, Icons.close_rounded, _cancel),
            action(
              strings.edit.apply,
              Icons.check_rounded,
              stale ? null : () => _processDraft(),
              primary: true,
            ),
          ] else
            copyAction(),
        ];
        return DecoratedBox(
          decoration: BoxDecoration(
            color: foreground.withValues(alpha: 0.035),
            border: Border(
              bottom: BorderSide(color: foreground.withValues(alpha: 0.12)),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [for (final action in actions) Flexible(child: action)],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    return Theme(
      data: jsonTreeMaterialTheme(context, style),
      child: Builder(builder: _buildThemed),
    );
  }

  Widget _buildThemed(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final errorColor = style.palette.error ?? scheme.error;
    final baseTextStyle = TextStyle(
      fontFamily: style.metrics.fontFamily ?? 'monospace',
      fontFamilyFallback: style.metrics.fontFamilyFallback,
      fontSize: style.metrics.fontSize,
      height: 1.65,
      letterSpacing: 0,
      color: foreground,
    );

    return ListenableBuilder(
      listenable: widget.controller.documentListenable,
      builder: (context, _) {
        final document = widget.controller.document;
        if (document.root == null) {
          return Center(
            child: Text(
              strings.emptyTitle,
              style: TextStyle(color: foreground.withValues(alpha: 0.7)),
            ),
          );
        }
        _text.theme = style;
        if (!_editing && _indexedDocument != document) {
          _indexedDocument = document;
          _viewer = _CodeLines(_prettyText);
        }
        final stale = _editing && _draftSource != document;
        final error = stale ? strings.draftOutdated : _error;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(strings, foreground, stale),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    error,
                    key: const ValueKey('jsonTreeCodeViewError'),
                    style: TextStyle(color: errorColor),
                  ),
                ),
              ),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: _editing
                    ? ListenableBuilder(
                        listenable: _text,
                        builder: (context, _) => _buildLines(
                          _text.lines,
                          baseTextStyle,
                          foreground,
                          strings,
                          style,
                        ),
                      )
                    : _buildLines(
                        _viewer,
                        baseTextStyle,
                        foreground,
                        strings,
                        style,
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLines(
    _CodeLines lines,
    TextStyle base,
    Color foreground,
    JsonTreeStrings strings,
    JsonTreeStyle theme,
  ) {
    final visible = lines.visible;
    final strut = StrutStyle.fromTextStyle(base, forceStrutHeight: true);
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: base),
      strutStyle: strut,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final advance = painter.width;
    final lineHeight = painter.height;
    painter.dispose();
    final gutter = lines.starts.length.toString().length * advance + 42;
    final current = _editing ? lines.lineAt(_text.selection.extentOffset) : -1;
    final muted = foreground.withValues(alpha: 0.62);
    final border = foreground.withValues(alpha: 0.12);
    var longest = 0;
    for (final i in visible) {
      final count = lines.collapsed.contains(i)
          ? lines.lineText(i).length
          : lines.endOf(i) - lines.starts[i];
      longest = math.max(count, longest);
    }

    Widget marker(int line) {
      final collapsed = lines.collapsed.contains(line);
      final foldable = lines.folds.containsKey(line);
      final number = Text(
        '${line + 1}',
        style: base.copyWith(color: current == line ? foreground : muted),
      );
      final body = Container(
        width: gutter,
        height: lineHeight,
        decoration: BoxDecoration(
          color: current == line ? foreground.withValues(alpha: 0.09) : null,
          border: Border(right: BorderSide(color: border)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ExcludeSemantics(child: number),
            SizedBox(
              width: 29,
              child: foldable
                  ? Icon(
                      collapsed
                          ? Icons.chevron_right_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: collapsed ? foreground : muted,
                    )
                  : null,
            ),
          ],
        ),
      );
      if (!foldable) return body;
      return Tooltip(
        message:
            '${collapsed ? strings.expandSubtree : strings.collapseSubtree} · ${line + 1}',
        child: InkWell(
          key: ValueKey('jsonTreeCodeFold-$line'),
          onTap: () {
            if (_editing) {
              _text.toggle(line);
              _focus.requestFocus();
            } else {
              setState(() {
                if (!lines.collapsed.remove(line)) lines.collapsed.add(line);
              });
            }
          },
          child: body,
        ),
      );
    }

    final textWidth = longest * advance + 36;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_editing) {
          return JsonTreeModeViewport(
            width: math.max(textWidth + gutter, constraints.maxWidth),
            listKey: const ValueKey('jsonTreeCodeViewList'),
            showScrollbar: widget.showScrollbar,
            thumbVisibility: widget.scrollbarThumbVisibility,
            rowHeight: lineHeight.ceilToDouble(),
            count: visible.length,
            buildRow: (context, index) {
              final line = visible[index];
              return Row(
                children: [
                  marker(line),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: _highlight(lines.lineText(line), theme),
                        style: base,
                      ),
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ],
              );
            },
          );
        }
        _lineHeight = lineHeight;
        final first = (64 * (_scrollBlock - 1)).clamp(0, visible.length - 1);
        final last = first + 192 + (constraints.maxHeight / lineHeight).ceil();
        final windowed = visible.length >= 400;
        _text.firstColored = windowed ? lines.starts[visible[first]] : 0;
        _text.lastColored = windowed && last < visible.length
            ? lines.starts[visible[last]]
            : lines.source.length;
        final field = TextField(
          key: const ValueKey('jsonTreeCodeViewField'),
          controller: _text,
          scrollController: _editorScroll,
          focusNode: _focus,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          smartQuotesType: SmartQuotesType.disabled,
          smartDashesType: SmartDashesType.disabled,
          expands: true,
          maxLines: null,
          minLines: null,
          style: base,
          strutStyle: strut,
          keyboardType: TextInputType.multiline,
          textAlignVertical: TextAlignVertical.top,
          decoration: null,
          onChanged: (_) {
            _saveDraft();
            if (_error != null) setState(() => _error = null);
          },
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: gutter,
              child: ListenableBuilder(
                listenable: _editorScroll,
                builder: (context, _) {
                  final offset = _editorScroll.hasClients
                      ? _editorScroll.offset
                      : 0.0;
                  final first = math.max(0, (offset / lineHeight).floor());
                  final last = math.min(
                    visible.length,
                    ((offset + constraints.maxHeight) / lineHeight).ceil(),
                  );
                  return Stack(
                    children: [
                      for (var i = first; i < last; i++)
                        Positioned(
                          top: i * lineHeight - offset,
                          child: marker(visible[i]),
                        ),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: math.max(textWidth, constraints.maxWidth - gutter),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: field,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
