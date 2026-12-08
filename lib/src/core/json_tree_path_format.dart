/// Output syntax for `JsonDocument.formatPath`.
enum JsonTreePathFormat {
  /// JSONPath dot/bracket notation with a `$` root.
  ///
  /// Identifier keys use dots (`$.users[0].name`); every other key uses a
  /// single-quoted bracket (`$['first name']`).
  jsonPath,

  /// JavaScript property access with a configurable root (default `data`).
  ///
  /// Identifier keys use dots (`data.users[0].name`); every other key uses a
  /// double-quoted bracket (`data["first name"]`).
  javaScript,

  /// jq filter syntax with a `.` root.
  ///
  /// Identifier keys use dots (`.users[0].name`); every other key uses a
  /// double-quoted field (`."first name"`).
  jq,
}
