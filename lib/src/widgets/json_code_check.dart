part of 'json_code.dart';

/// Longer drafts are checked once typing pauses: reading all of one with
/// every key would hold the keys up.
const int _largeDraft = 256 * 1024;

const Duration _checkDelay = Duration(milliseconds: 400);

/// Whether a draft is JSON, its value if so, and where it is wrong if not.
typedef _Syntax = ({
  bool valid,
  Object? value,
  JsonSyntaxError? error,
  int? duplicateKeyOffset,
});

/// The first mistake and the first repeated key in [draft].
({JsonSyntaxError? error, int? duplicateKeyOffset}) _findMistakes(
  String draft,
) {
  final duplicateKeys = <JsonDuplicateKey>[];
  try {
    decodeJson(draft, duplicateKeys: duplicateKeys);
  } on JsonSyntaxError catch (error) {
    return (error: error, duplicateKeyOffset: null);
  }
  return (error: null, duplicateKeyOffset: duplicateKeys.firstOrNull?.offset);
}

extension on _JsonCodeState {
  /// What is known of the draft, or `null` while a large one is not checked
  /// yet.
  _Syntax? get _shownSyntax {
    final draft = _text.text;
    if (draft.length <= _largeDraft || identical(_syntaxCache?.draft, draft)) {
      return _syntaxFor(draft);
    }
    if (!_isChecking && !(_checkTimer?.isActive ?? false)) _checkSoon();
    return null;
  }

  /// Checks a large draft after a pause, beside the user interface.
  void _checkSoon() {
    _checkTimer?.cancel();
    _checkTimer = Timer(_checkDelay, () {
      // The check that is still at work asks for the next one.
      if (!_isChecking) unawaited(_check());
    });
  }

  Future<void> _check() async {
    final draft = _text.text;
    _isChecking = true;
    final ({JsonSyntaxError? error, int? duplicateKeyOffset}) found;
    try {
      found = await compute(_findMistakes, draft);
    } finally {
      _isChecking = false;
    }
    if (!mounted || identical(_syntaxCache?.draft, _text.text)) return;
    if (!identical(draft, _text.text)) {
      // What was typed meanwhile waits for its own pause.
      if (!(_checkTimer?.isActive ?? false)) _checkSoon();
      return;
    }
    _syntaxCache = (
      draft: draft,
      valid: found.error == null,
      hasValue: false,
      value: null,
      error: found.error,
      duplicateKeyOffset: found.duplicateKeyOffset,
    );
    _showChecked();
  }
}
