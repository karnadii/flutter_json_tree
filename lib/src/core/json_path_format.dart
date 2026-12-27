/// Output syntax for `JsonDocument.formatPath`.
enum JsonPathFormat {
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

  /// JSON Pointer (RFC 6901), for example `/users/0/name`.
  ///
  /// `/` in a key is written as `~1` and `~` as `~0`. The root is an empty
  /// string.
  jsonPointer,

  /// JSON Pointer in a URI, for example `#/users/0/name`, as `$ref` in a JSON
  /// Schema or an OpenAPI document has it.
  ///
  /// Characters that a URI cannot hold are percent-encoded. The root is `#`.
  jsonPointerFragment,
}
