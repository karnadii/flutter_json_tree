import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'json_tree_strings.dart';

/// Builds a localized [JsonEditorStrings] bundle for [locale].
typedef JsonEditorStringsBuilder = JsonEditorStrings Function(Locale locale);

/// Provides a [JsonEditorStrings] instance through [Localizations].
///
/// Register a fixed instance:
///
/// ```dart
/// localizationsDelegates: [
///   const JsonEditorStringsDelegate(spanishStrings),
/// ],
/// ```
///
/// Or resolve strings dynamically per active [Locale]:
///
/// ```dart
/// localizationsDelegates: [
///   JsonEditorStringsDelegate.byLocale((locale) => switch (locale.languageCode) {
///     'es' => spanishStrings,
///     _ => JsonEditorStrings.defaults,
///   }),
/// ],
/// ```
class JsonEditorStringsDelegate
    extends LocalizationsDelegate<JsonEditorStrings> {
  /// Creates a delegate that always returns [strings].
  const JsonEditorStringsDelegate(JsonEditorStrings this.strings)
    : builder = null,
      supportedLocales = null;

  /// Creates a delegate that resolves [JsonEditorStrings] dynamically for the
  /// active [Locale] using [builder].
  const JsonEditorStringsDelegate.byLocale(
    JsonEditorStringsBuilder this.builder, {
    this.supportedLocales,
  }) : strings = null;

  /// Fixed strings returned by [load], or `null` when [builder] is used.
  final JsonEditorStrings? strings;

  /// Locale-based resolver used when constructed via
  /// [JsonEditorStringsDelegate.byLocale].
  final JsonEditorStringsBuilder? builder;

  /// Optional list of locales accepted by [isSupported]; accepts every locale
  /// when `null`.
  final Iterable<Locale>? supportedLocales;

  @override
  bool isSupported(Locale locale) {
    final supported = supportedLocales;
    if (supported == null) return true;
    for (final candidate in supported) {
      if (candidate.languageCode != locale.languageCode) continue;
      if (candidate.countryCode == null ||
          candidate.countryCode!.isEmpty ||
          candidate.countryCode == locale.countryCode) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<JsonEditorStrings> load(Locale locale) =>
      SynchronousFuture<JsonEditorStrings>(builder?.call(locale) ?? strings!);

  @override
  bool shouldReload(covariant JsonEditorStringsDelegate old) =>
      old.strings != strings ||
      old.builder != builder ||
      old.supportedLocales != supportedLocales;
}
