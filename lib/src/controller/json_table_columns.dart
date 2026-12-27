import 'package:meta/meta.dart';

/// Narrowest a table column gets by hand.
@internal
const double kMinJsonTableColumnWidth = 48;

/// Widest a table column gets by hand.
@internal
const double kMaxJsonTableColumnWidth = 2000;

/// Where the columns of a table are.
@internal
class JsonTableColumnLayout {
  /// Places columns of [widths] side by side.
  JsonTableColumnLayout(this.widths)
    : starts = List.filled(widths.length + 1, 0) {
    for (var i = 0; i < widths.length; i++) {
      starts[i + 1] = starts[i] + widths[i];
    }
  }

  /// Width of each column.
  final List<double> widths;

  /// Start of each column, and the end of the last one.
  final List<double> starts;

  /// Number of columns.
  int get count => widths.length;

  /// Width of all columns.
  double get total => starts.last;

  /// Width of the columns from [start] up to [end].
  double span(int start, int end) => starts[end] - starts[start];

  /// The column at [x], or `null` beside the columns.
  int? indexAt(double x) {
    if (x < 0 || x >= total) return null;
    var low = 0;
    var high = count - 1;
    while (low < high) {
      final middle = (low + high + 1) >> 1;
      if (starts[middle] <= x) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }
}
