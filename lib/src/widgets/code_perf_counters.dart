/// Internal counters for Code performance tests and benchmarks.
///
/// Not exported from the package barrels. Each counter is incremented only
/// when the corresponding derived value is actually computed, so a test can
/// prove that a scroll or caret move with unchanged folds does no work, and
/// the optional Stopwatch table attributes one keystroke's synchronous steps.
class JsonCodePerfCounters {
  JsonCodePerfCounters._();

  /// Full JSON decodes for draft syntax (validity / status / pristine).
  static int syntaxDecodes = 0;

  /// Full document encodes for Code baseline text.
  static int documentEncodes = 0;

  /// Visible-line list builds (one per text or fold revision).
  static int visibleLineBuilds = 0;

  /// Longest-visible-line scans (one per text or fold revision).
  static int longestLineScans = 0;

  /// Line-index updates that reused the previous scan.
  static int incrementalIndexUpdates = 0;

  /// Line-index updates that rescanned the whole source.
  static int fullIndexScans = 0;

  /// Individual line starts or fold offsets rebased after an edit.
  static int suffixOffsetUpdates = 0;

  /// Draft value updates that changed the text.
  static int textChanges = 0;

  /// Draft value updates that only moved the selection.
  static int selectionChanges = 0;

  /// Draft value updates that changed the composing range.
  static int compositionChanges = 0;

  /// Edit-window slices written from the draft.
  static int windowSyncs = 0;

  /// Draft snapshots mirrored into the session.
  static int draftSaves = 0;

  /// Test override for the edit-window UTF-16 budget (see `JsonCode`).
  static int? windowMaxCharsOverride;

  /// Test override for the per-row rendered character cap.
  static int? renderedLineMaxCharsOverride;

  /// Test override for the rendered-slice quantization block.
  static int? renderedLineBlockOverride;

  /// Whether per-step Stopwatch timings are recorded.
  ///
  /// Off by default (and in normal app runs): every timed site then costs one
  /// static read and the Stopwatch is never allocated. Tests and profile
  /// benchmarks turn it on around the Code workload they want attributed.
  static bool timingEnabled = false;

  /// Accumulated microseconds per step name while [timingEnabled].
  static final Map<String, int> timings = <String, int>{};

  /// Number of timed calls per step name.
  static final Map<String, int> timingCalls = <String, int>{};

  /// Runs [action], adding its elapsed time to [name] when timing is on.
  static T time<T>(String name, T Function() action) {
    if (!timingEnabled) return action();
    final watch = Stopwatch()..start();
    try {
      return action();
    } finally {
      watch.stop();
      timings[name] = (timings[name] ?? 0) + watch.elapsedMicroseconds;
      timingCalls[name] = (timingCalls[name] ?? 0) + 1;
    }
  }

  /// Clears the timing table (counters are reset by [reset]).
  static void resetTimings() {
    timings.clear();
    timingCalls.clear();
  }

  /// Resets every counter.
  static void reset() {
    syntaxDecodes = 0;
    documentEncodes = 0;
    visibleLineBuilds = 0;
    longestLineScans = 0;
    incrementalIndexUpdates = 0;
    fullIndexScans = 0;
    suffixOffsetUpdates = 0;
    textChanges = 0;
    selectionChanges = 0;
    compositionChanges = 0;
    windowSyncs = 0;
    draftSaves = 0;
    resetTimings();
  }
}
