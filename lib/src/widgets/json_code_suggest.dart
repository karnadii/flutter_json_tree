part of 'json_code.dart';

/// The suggestions on screen, if any, and which one is marked.
class _SuggestionPopup extends ChangeNotifier {
  final OverlayPortalController portal = OverlayPortalController();

  JsonSuggestions? _suggestions;
  int _selected = 0;

  JsonSuggestions? get suggestions => _suggestions;
  int get selected => _selected;
  bool get isOpen => _suggestions != null;

  void show(JsonSuggestions? suggestions) {
    if (suggestions == null) return close();
    _suggestions = suggestions;
    _selected = 0;
    if (!portal.isShowing) portal.show();
    notifyListeners();
  }

  void close() {
    if (_suggestions == null) return;
    _suggestions = null;
    // The text can be replaced while widgets build, where nothing may hide.
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => _hide());
    } else {
      _hide();
    }
  }

  void _hide() {
    if (_isDisposed || isOpen) return;
    portal.hide();
    notifyListeners();
  }

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  /// Marks the next or the previous suggestion, round the end.
  void move(int by) {
    _selected = (_selected + by) % _suggestions!.items.length;
    notifyListeners();
  }
}

extension on _JsonCodeState {
  /// Offers what fits the text at the caret, or closes the list.
  ///
  /// [always] offers something for an empty place too.
  void _suggest({bool always = false}) {
    final value = _text.value;
    final composing = value.composing;
    final isComposing = composing.isValid && !composing.isCollapsed;
    if (!widget.options.showSuggestions ||
        !_editing ||
        _locked ||
        !value.selection.isValid ||
        !value.selection.isCollapsed ||
        // An input method has a list of its own at the caret.
        isComposing && !_isTouch) {
      return _suggestions.close();
    }
    _suggestions.show(
      jsonSuggestionsAt(
        value.text,
        value.selection.start,
        document: _draftSource,
        schema: _doc.schema,
        always: always,
        closePairs: widget.options.autoClosePairs,
      ),
    );
  }

  bool get _isTouch =>
      JsonEditorButtonSize.forBar(
        context,
        style: widget.style,
      ).metrics.tapInset >
      0;

  void _acceptSuggestion(JsonSuggestion suggestion) {
    final (:start, :end, isKey: _, items: _) = _suggestions.suggestions!;
    _suggestions.close();
    if (end > _text.text.length) return;
    _replaceRange(start, end, suggestion.insertion, caret: suggestion.caret);
    // A key may have a few allowed values to choose from.
    _suggest();
  }

  /// Handles [key] while the list is open.
  bool _onSuggestionKey(LogicalKeyboardKey key) {
    if (!_suggestions.isOpen) return false;
    switch (key) {
      case LogicalKeyboardKey.arrowDown:
        _suggestions.move(1);
      case LogicalKeyboardKey.arrowUp:
        _suggestions.move(-1);
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.tab:
        _acceptSuggestion(
          _suggestions.suggestions!.items[_suggestions.selected],
        );
      case LogicalKeyboardKey.escape:
        _suggestions.close();
      default:
        return false;
    }
    return true;
  }

  Widget _buildSuggestions(
    OverlayChildLayoutInfo info,
    JsonEditorStyle style,
    JsonEditorStrings strings,
  ) => ListenableBuilder(
    listenable: _suggestions,
    builder: (context, _) {
      final suggestions = _suggestions.suggestions;
      final anchor = suggestions == null
          ? null
          : _suggestionAnchor(suggestions.start);
      if (anchor == null) return const SizedBox.shrink();
      final screen = MediaQueryData.fromView(View.of(context));
      return JsonCodeSuggestionList(
        suggestions: suggestions!.items,
        selected: _suggestions.selected,
        anchor: MatrixUtils.transformRect(info.childPaintTransform, anchor),
        bounds: EdgeInsets.fromLTRB(
          8,
          8 + screen.viewPadding.top,
          8,
          8 + math.max(screen.viewInsets.bottom, screen.viewPadding.bottom),
        ).deflateRect(Offset.zero & info.overlaySize),
        onSelected: _acceptSuggestion,
        style: style,
        strings: strings,
      );
    },
  );

  /// Where [offset] is in the field, or `null` when it is scrolled away.
  Rect? _suggestionAnchor(int offset) {
    final editable = _focus.context
        ?.findAncestorStateOfType<EditableTextState>()
        ?.renderEditable;
    final field = _fieldKey.currentContext?.findRenderObject();
    final pane = context.findRenderObject();
    if (editable == null ||
        !editable.attached ||
        field == null ||
        pane is! RenderBox ||
        offset < _winStart ||
        offset > _winEnd) {
      return null;
    }
    final caret = MatrixUtils.transformRect(
      editable.getTransformTo(field),
      editable.getLocalRectForCaret(TextPosition(offset: offset - _winStart)),
    );
    final visible = Offset.zero & pane.size;
    final inPane = MatrixUtils.transformRect(field.getTransformTo(pane), caret);
    return visible.contains(inPane.center) ? caret : null;
  }
}
