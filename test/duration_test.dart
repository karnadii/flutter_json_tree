import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_duration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const iso = JsonDurationFormat.iso8601;

  test('reads ISO 8601 durations', () {
    expect(iso.decode('PT1H30M'), const Duration(minutes: 90));
    expect(iso.decode('P1DT2H'), const Duration(hours: 26));
    expect(iso.decode('P2W'), const Duration(days: 14));
    expect(iso.decode('PT90M'), const Duration(minutes: 90));
    expect(iso.decode('PT0,5S'), const Duration(milliseconds: 500));
    expect(iso.decode('-PT5M'), const Duration(minutes: -5));
    expect(iso.decode('PT0.1234567891S'), const Duration(microseconds: 123456));
    expect(iso.decode('PT0S'), Duration.zero);
  });

  test('refuses what is no duration or has no fixed length', () {
    for (final text in [
      'P', 'PT', 'P1', '1H', 'PT1', 'P1H', 'PT1D', 'P1DT', 'PT1M2H', 'pt1h', //
      'PT1.5H', 'P1Y', 'P1M', 'Paris', 'PT', 'P1D ', 'P999999999D', '',
    ]) {
      expect(iso.decode(text), isNull, reason: text);
    }
    expect(iso.decode(90), isNull);
  });

  test('writes ISO 8601 durations', () {
    expect(iso.encode(Duration.zero), 'PT0S');
    expect(iso.encode(const Duration(minutes: 90)), 'PT1H30M');
    expect(iso.encode(const Duration(days: 2)), 'P2D');
    expect(iso.encode(const Duration(days: 1, milliseconds: 50)), 'P1DT0.05S');
    expect(iso.encode(const Duration(seconds: -75)), '-PT1M15S');
  });

  test('numbers count one unit', () {
    const value = Duration(hours: 1, minutes: 30);
    expect(JsonDurationFormat.days.encode(value), 0.0625);
    expect(JsonDurationFormat.hours.encode(value), 1.5);
    expect(JsonDurationFormat.minutes.encode(value), 90);
    expect(JsonDurationFormat.minutes.encode(value), isA<int>());
    expect(JsonDurationFormat.seconds.encode(value), 5400);
    expect(JsonDurationFormat.milliseconds.encode(value), 5400000);
    expect(JsonDurationFormat.microseconds.encode(value), 5400000000);
    for (final format in JsonDurationFormat.values) {
      expect(format.decode(format.encode(value)), value, reason: format.name);
      expect(format.decode(format.encode(-value)), -value);
    }
    expect(
      JsonDurationFormat.seconds.decode(0.1),
      const Duration(milliseconds: 100),
    );
    expect(JsonDurationFormat.hours.decode(1 / 3), const Duration(minutes: 20));
    for (final value in ['90', true, null, double.infinity, 1e300]) {
      expect(JsonDurationFormat.seconds.decode(value), isNull);
    }
  });

  test('exact numbers count too', () {
    final document = JsonDocument.parse('[1.50, 12345678901234567890]');
    final [first, second] = document.childrenOf(document.root!).toList();
    expect(
      JsonDurationFormat.hours.decode(first.exactValue),
      const Duration(minutes: 90),
    );
    expect(JsonDurationFormat.hours.decode(second.exactValue), isNull);
  });

  test('finds the unit in a key', () {
    const keys = {
      'timeoutMs': JsonDurationFormat.milliseconds,
      'timeout_ms': JsonDurationFormat.milliseconds,
      'ms': JsonDurationFormat.milliseconds,
      'TTL_SECONDS': JsonDurationFormat.seconds,
      'ttl-secs': JsonDurationFormat.seconds,
      'maxAgeSeconds': JsonDurationFormat.seconds,
      'ageInDays': JsonDurationFormat.days,
      'delayHours': JsonDurationFormat.hours,
      'delay mins': JsonDurationFormat.minutes,
      'tickUs': JsonDurationFormat.microseconds,
      'items': null,
      'min': null,
      'status': null,
      'holidays': null,
      'secondsLeft': null,
      'ms2': null,
      '': null,
    };
    for (final MapEntry(:key, :value) in keys.entries) {
      expect(JsonDurationFormat.ofKey(key), value, reason: key);
    }
    expect(JsonDurationFormat.ofKey(null), isNull);
  });

  test('parts keep what was written', () {
    final parts = JsonDurationParts.tryParse('P1Y2M3DT4H90M06.700S')!;
    expect(parts.toIso8601(), 'P1Y2M3DT4H90M6.7S');
    expect(parts.label, '1y 2mo 3d 4h 90m 6.7s');
    expect(
      JsonDurationParts.tryParse('PT0.123456789S')!.toIso8601(),
      'PT0.123456789S',
    );
    expect(JsonDurationParts.tryParse('P0Y')!.toIso8601(), 'PT0S');
    expect(JsonDurationParts.tryParse('P0Y')!.label, '0s');
  });
}
