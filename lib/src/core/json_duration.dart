import 'package:meta/meta.dart';

import 'json_number.dart';

/// How JSON stores a length of time.
///
/// JSON has no type for it, so `5400` can mean seconds or minutes. Tell Tree
/// and Table with `JsonTreeOptions.durationFormat` and
/// `JsonTableOptions.durationFormat`; text such as `PT1H30M` says it itself.
enum JsonDurationFormat {
  /// Text as in ISO 8601, for example `P1DT2H30M`.
  iso8601(0),

  /// A number of days.
  days(Duration.microsecondsPerDay),

  /// A number of hours.
  hours(Duration.microsecondsPerHour),

  /// A number of minutes.
  minutes(Duration.microsecondsPerMinute),

  /// A number of seconds.
  seconds(Duration.microsecondsPerSecond),

  /// A number of milliseconds.
  milliseconds(Duration.microsecondsPerMillisecond),

  /// A number of microseconds.
  microseconds(1);

  const JsonDurationFormat(this._unit);

  /// Microseconds in one unit, or `0` for text.
  final int _unit;

  /// Largest number of microseconds that is exact on every platform, about
  /// 285 years.
  static const int _max = 0x1FFFFFFFFFFFFF;

  static final RegExp _words = RegExp('[A-Z]+(?![a-z])|[A-Z]?[a-z]+');

  /// The unit in the name of a key, or `null` when there is none.
  ///
  /// It is the last word, in any spelling: `timeoutMs`, `ttl_seconds`,
  /// `delay-min`, `DURATION_HOURS`. An app whose keys follow such a rule can
  /// use it as it is:
  ///
  /// ```dart
  /// JsonTreeOptions(
  ///   durationFormat: (node) => JsonDurationFormat.ofKey(node.key),
  /// )
  /// ```
  static JsonDurationFormat? ofKey(String? key) {
    if (key == null) return null;
    final words = _words.allMatches(key);
    if (words.isEmpty || words.last.end != key.length) return null;
    return switch (words.last[0]!.toLowerCase()) {
      'days' => days,
      'hours' || 'hrs' => hours,
      'minutes' || 'mins' => minutes,
      'seconds' || 'secs' || 'sec' => seconds,
      'milliseconds' || 'millis' || 'msec' || 'ms' => milliseconds,
      'microseconds' || 'micros' || 'usec' || 'us' => microseconds,
      _ => null,
    };
  }

  /// Reads [value] as stored in this format, or returns `null` when it is
  /// something else.
  ///
  /// Text with years or months gives `null`, because these have no fixed
  /// length. Parts of a microsecond are dropped.
  Duration? decode(Object? value) {
    if (this == iso8601) {
      return value is String
          ? JsonDurationParts.tryParse(value)?.toDuration()
          : null;
    }
    final number = plainScalar(value);
    if (number is! num || !number.isFinite) return null;
    final microseconds = number * _unit;
    if (microseconds.abs() > _max) return null;
    return Duration(microseconds: microseconds.round());
  }

  /// [duration] as this format stores it: a [String] for [iso8601], and a
  /// number otherwise.
  Object encode(Duration duration) {
    if (this == iso8601) {
      return JsonDurationParts.fromDuration(duration).toIso8601();
    }
    final microseconds = duration.inMicroseconds;
    return microseconds % _unit == 0
        ? microseconds ~/ _unit
        : microseconds / _unit;
  }
}

/// A duration as it is written, unit by unit.
///
/// Keeps years and months, which have no fixed length, `90` minutes as they
/// are, and every digit of the seconds.
@internal
@immutable
final class JsonDurationParts {
  /// Creates the parts.
  const JsonDurationParts({
    this.isNegative = false,
    this.years = 0,
    this.months = 0,
    this.days = 0,
    this.hours = 0,
    this.minutes = 0,
    this.seconds = '0',
  });

  /// Splits [duration] into days and smaller.
  factory JsonDurationParts.fromDuration(Duration duration) {
    final value = duration.abs();
    final fraction = (value.inMicroseconds % Duration.microsecondsPerSecond)
        .toString()
        .padLeft(6, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    final seconds = value.inSeconds % 60;
    return JsonDurationParts(
      isNegative: duration.isNegative,
      days: value.inDays,
      hours: value.inHours % 24,
      minutes: value.inMinutes % 60,
      seconds: fraction.isEmpty ? '$seconds' : '$seconds.$fraction',
    );
  }

  static final RegExp _pattern = RegExp(
    r'^([+-])?P(?=[\dT])(?:(\d{1,9})Y)?(?:(\d{1,9})M)?(?:(\d{1,9})W)?'
    r'(?:(\d{1,9})D)?'
    r'(?:T(?=\d)(?:(\d{1,9})H)?(?:(\d{1,9})M)?'
    r'(?:(\d{1,9}(?:[.,]\d{1,30})?)S)?)?$',
  );

  /// Reads text such as `P1Y2M3DT4H5M6.7S`, or returns `null`.
  static JsonDurationParts? tryParse(String text) {
    if (text.length < 3 || text.length > 120) return null;
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    int part(int group) => int.parse(match[group] ?? '0');
    return JsonDurationParts(
      isNegative: match[1] == '-',
      years: part(2),
      months: part(3),
      days: part(4) * 7 + part(5),
      hours: part(6),
      minutes: part(7),
      seconds: cleanSeconds(match[8] ?? '0'),
    );
  }

  /// [text] without needless zeros, with a point.
  static String cleanSeconds(String text) {
    final [whole, ...rest] = text.replaceFirst(',', '.').split('.');
    final fraction = rest.isEmpty
        ? ''
        : rest.first.replaceFirst(RegExp(r'0+$'), '');
    final digits = whole.replaceFirst(RegExp('^0+(?=.)'), '');
    return '${digits.isEmpty ? '0' : digits}'
        '${fraction.isEmpty ? '' : '.$fraction'}';
  }

  /// Whether time goes backwards.
  final bool isNegative;

  /// Whole years.
  final int years;

  /// Whole months.
  final int months;

  /// Whole days.
  final int days;

  /// Whole hours.
  final int hours;

  /// Whole minutes.
  final int minutes;

  /// Seconds as a decimal number.
  final String seconds;

  bool get _hasTime => hours > 0 || minutes > 0 || seconds != '0';

  bool get _isZero => years == 0 && months == 0 && days == 0 && !_hasTime;

  /// The shortest ISO 8601 text.
  String toIso8601() {
    if (_isZero) return 'PT0S';
    return '${isNegative ? '-' : ''}P'
        '${years > 0 ? '${years}Y' : ''}'
        '${months > 0 ? '${months}M' : ''}'
        '${days > 0 ? '${days}D' : ''}'
        '${_hasTime ? 'T' : ''}'
        '${hours > 0 ? '${hours}H' : ''}'
        '${minutes > 0 ? '${minutes}M' : ''}'
        '${seconds != '0' ? '${seconds}S' : ''}';
  }

  /// A short text for people, such as `1d 2h 30m`.
  String get label => _isZero
      ? '0s'
      : '${isNegative ? '-' : ''}${[if (years > 0) '${years}y', if (months > 0) '${months}mo', if (days > 0) '${days}d', if (hours > 0) '${hours}h', if (minutes > 0) '${minutes}m', if (seconds != '0') '${seconds}s'].join(' ')}';

  /// The duration, or `null` with years or months or when it is too long.
  Duration? toDuration() {
    if (years > 0 || months > 0) return null;
    final [whole, ...fraction] = seconds.split('.');
    final micros = fraction.isEmpty
        ? 0
        : int.parse(fraction.first.padRight(6, '0').substring(0, 6));
    final total =
        days * 86400.0 + hours * 3600.0 + minutes * 60.0 + int.parse(whole);
    if (total * 1e6 > JsonDurationFormat._max) return null;
    final duration = Duration(
      days: days,
      hours: hours,
      minutes: minutes,
      seconds: int.parse(whole),
      microseconds: micros,
    );
    return isNegative ? -duration : duration;
  }
}
