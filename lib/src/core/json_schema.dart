import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';

/// Severity of a [JsonSchemaDiagnostic].
enum JsonSchemaDiagnosticSeverity {
  /// The value violates the schema.
  error,

  /// The schema itself could not be fully applied (for example an
  /// unresolvable `$ref`); validation continued leniently.
  warning,
}

/// One problem found while validating a document against a schema.
@immutable
class JsonSchemaDiagnostic {
  /// Creates a diagnostic.
  const JsonSchemaDiagnostic({
    required this.nodeId,
    required this.path,
    required this.severity,
    required this.code,
    required this.message,
  });

  /// The node the problem is attached to, or `null` when the problem is
  /// about the schema as a whole (attached to the document root instead).
  final JsonNodeId? nodeId;

  /// JSONPath of the node (for example `$.users[0].age`).
  final String path;

  /// Whether this is a validation error or a schema warning.
  final JsonSchemaDiagnosticSeverity severity;

  /// Stable machine-readable reason: `type`, `enum`, `const`, `required`,
  /// `additionalProperties`, `minimum`, `maximum`, `exclusiveMinimum`,
  /// `exclusiveMaximum`, `multipleOf`, `minLength`, `maxLength`, `pattern`,
  /// `minItems`, `maxItems`, `uniqueItems`, `items`, `minProperties`,
  /// `maxProperties`, `anyOf`, `oneOf`, `not`, `if`, `falseSchema`, or —
  /// for schema problems — `invalidSchema`, `invalidRef`, `refCycle`.
  final String code;

  /// Human-readable English explanation.
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonSchemaDiagnostic &&
          other.nodeId == nodeId &&
          other.path == path &&
          other.severity == severity &&
          other.code == code &&
          other.message == message;

  @override
  int get hashCode => Object.hash(nodeId, path, severity, code, message);

  @override
  String toString() =>
      'JsonSchemaDiagnostic($severity, $code, $path: $message)';
}

/// Validates [document] against the JSON Schema [schema] and returns every
/// problem found, in document order.
///
/// [schema] is decoded JSON (`Map`/`List`/scalar) or a boolean schema
/// (`true` allows anything, `false` allows nothing). Supported keywords
/// (draft 2020-12 semantics): `$ref` (local `#/...` pointers only), `type`,
/// `enum`, `const`, `properties`, `required`, `additionalProperties`,
/// `minProperties`, `maxProperties`, string `minLength`/`maxLength`/
/// `pattern`, number `minimum`/`maximum`/`exclusiveMinimum`/
/// `exclusiveMaximum` (numeric form; the legacy boolean form is also
/// accepted)/`multipleOf`, array `prefixItems`, `items`, `minItems`,
/// `maxItems`, `uniqueItems`, and the combinators `allOf`, `anyOf`,
/// `oneOf`, `not`, `if`/`then`/`else`. Unknown keywords are ignored, per
/// the specification. Circular-reference rows are not validated.
///
/// Messages are English; hosts that localize should key off
/// [JsonSchemaDiagnostic.code] instead of parsing [JsonSchemaDiagnostic.message].
List<JsonSchemaDiagnostic> validateJsonSchema(
  JsonDocument document,
  Object? schema,
) {
  final validator = _SchemaValidator(document, schema);
  final root = document.root;
  if (root == null) return validator.diagnostics;
  validator.validateSchemaShape(schema, root);
  validator.validateNode(root, schema, validator.diagnostics);
  validator.diagnostics.sort(_compareDiagnostics);
  return List.unmodifiable(validator.diagnostics);
}

/// Returns the effective schema applying to [node] in [document] under
/// [rootSchema], following `properties`/`prefixItems`/`items` and local
/// `$ref`s along the node's path.
///
/// Returns `null` when the walk reaches a combinator or an unresolvable
/// shape (no suggestions can be derived); a boolean schema is returned
/// as-is. Used for schema-assisted editing (enum suggestions, required
/// hints).
@internal
Object? resolveSchemaForNode(
  JsonDocument document,
  JsonNode node,
  Object? rootSchema,
) {
  final chain = <JsonNode>[];
  var current = node;
  var guard = document.length;
  while (guard-- > 0) {
    chain.add(current);
    final parentId = current.parentId;
    if (parentId == null) break;
    final parent = document.nodeById(parentId);
    if (parent == null) break;
    current = parent;
  }
  final resolver = _RefResolver(rootSchema);
  Object? schema = rootSchema;
  for (var i = chain.length - 1; i >= 0; i--) {
    final resolved = resolver.resolve(schema);
    if (resolved is! Map) return resolved;
    if (i == 0) return resolved;
    schema = _childSchema(resolved, chain[i - 1]);
    if (schema == null) return null;
  }
  return null;
}

/// The subschema of [parentSchema] applying to child [step], or `null`.
Object? _childSchema(Map<dynamic, dynamic> parentSchema, JsonNode step) {
  final index = step.arrayIndex;
  if (index != null) {
    final prefix = parentSchema['prefixItems'];
    if (prefix is List && index < prefix.length) return prefix[index];
    return parentSchema['items'];
  }
  final key = step.key;
  if (key != null) {
    final properties = parentSchema['properties'];
    if (properties is Map && properties.containsKey(key)) {
      return properties[key];
    }
    final additional = parentSchema['additionalProperties'];
    return additional is Map || additional is bool ? additional : null;
  }
  return null;
}

/// Resolves a (possibly `$ref`-bearing) property subschema of
/// [parentSchema] for editing defaults and hints.
@internal
Object? propertySchemaForKey(
  Object? parentSchema,
  String key,
  Object? rootSchema,
) {
  final resolved = _RefResolver(rootSchema).resolve(parentSchema);
  if (resolved is! Map) return null;
  final properties = resolved['properties'];
  if (properties is Map && properties.containsKey(key)) {
    return _RefResolver(rootSchema).resolve(properties[key]);
  }
  final additional = resolved['additionalProperties'];
  return additional is Map
      ? _RefResolver(rootSchema).resolve(additional)
      : null;
}

int _compareDiagnostics(JsonSchemaDiagnostic a, JsonSchemaDiagnostic b) {
  final byId = (a.nodeId?.index ?? -1).compareTo(b.nodeId?.index ?? -1);
  if (byId != 0) return byId;
  final bySeverity = a.severity.index.compareTo(b.severity.index);
  if (bySeverity != 0) return bySeverity;
  return a.code.compareTo(b.code);
}

/// Resolves local JSON Pointers (`#`, `#/a/b`) against a root schema.
class _RefResolver {
  _RefResolver(this.rootSchema);

  final Object? rootSchema;
  final Set<String> _warnedRefs = {};
  final Map<String, Object?> _pointerCache = {};

  /// Follows `$ref` hops from [schema]; returns the effective schema
  /// (a `Map`, a boolean, or the input unchanged when not a map/bool).
  /// Unresolvable refs are reported through [onUnresolvable] once per ref.
  Object? resolve(Object? schema, {void Function(String ref)? onUnresolvable}) {
    var current = schema;
    final seen = <String>{};
    var hops = 0;
    while (current is Map && current['\$ref'] is String) {
      final ref = current['\$ref'] as String;
      if (!seen.add(ref) || hops++ > 32) {
        onUnresolvable?.call(ref);
        return const <String, Object?>{};
      }
      final target = _resolvePointer(ref);
      if (target == _unresolved) {
        if (_warnedRefs.add(ref)) onUnresolvable?.call(ref);
        return current;
      }
      current = target;
      // A `$ref` masks sibling keywords in older drafts but composes in
      // 2020-12; sibling keywords besides `$ref` are unusual enough that
      // following the ref alone is the documented v1 behaviour.
    }
    return current;
  }

  static const Object _unresolved = Object();

  Object? _resolvePointer(String ref) {
    if (_pointerCache.containsKey(ref)) return _pointerCache[ref];
    final resolved = _resolvePointerUncached(ref);
    _pointerCache[ref] = resolved;
    return resolved;
  }

  Object? _resolvePointerUncached(String ref) {
    if (!ref.startsWith('#')) return _unresolved;
    final pointer = ref.substring(1);
    if (pointer.isEmpty) return rootSchema;
    if (!pointer.startsWith('/')) return _unresolved;
    Object? current = rootSchema;
    for (final rawSegment in pointer.substring(1).split('/')) {
      final segment = rawSegment.replaceAll('~1', '/').replaceAll('~0', '~');
      if (current is Map && current.containsKey(segment)) {
        current = current[segment];
      } else if (current is List) {
        final index = int.tryParse(segment);
        if (index == null || index < 0 || index >= current.length) {
          return _unresolved;
        }
        current = current[index];
      } else {
        return _unresolved;
      }
    }
    return current;
  }
}

class _SchemaValidator {
  _SchemaValidator(this.document, this.rootSchema)
    : resolver = _RefResolver(rootSchema);

  final JsonDocument document;
  final Object? rootSchema;
  final _RefResolver resolver;
  final List<JsonSchemaDiagnostic> diagnostics = [];
  final Set<String> _warnedRefs = {};
  final Map<String, RegExp?> _patternCache = {};

  void _error(JsonNode node, String code, String message) {
    diagnostics.add(
      JsonSchemaDiagnostic(
        nodeId: node.id,
        path: node.path,
        severity: JsonSchemaDiagnosticSeverity.error,
        code: code,
        message: message,
      ),
    );
  }

  void _warn(JsonNode node, String code, String message) {
    diagnostics.add(
      JsonSchemaDiagnostic(
        nodeId: node.id,
        path: node.path,
        severity: JsonSchemaDiagnosticSeverity.warning,
        code: code,
        message: message,
      ),
    );
  }

  /// One-time structural sanity pass over the schema itself so malformed
  /// fragments warn once (attached to the root) instead of per node.
  void validateSchemaShape(Object? schema, JsonNode root) {
    final seen = <Object>{};
    final stack = <Object?>[schema];
    var budget = 100000;
    while (stack.isNotEmpty && budget-- > 0) {
      final current = stack.removeLast();
      if (current is Map) {
        if (!seen.add(current)) continue;
        final type = current['type'];
        if (type != null &&
            type is! String &&
            !(type is List && type.every((t) => t is String))) {
          _warn(
            root,
            'invalidSchema',
            'Schema "type" must be a string or an array of strings.',
          );
        }
        final pattern = current['pattern'];
        if (pattern is String) {
          try {
            RegExp(pattern);
          } on FormatException {
            _warn(
              root,
              'invalidSchema',
              'Schema "pattern" is not a valid regular expression.',
            );
          }
        }
        stack.addAll(current.values);
      } else if (current is List) {
        if (!seen.add(current)) continue;
        stack.addAll(current);
      }
    }
  }

  void validateNode(
    JsonNode node,
    Object? schema,
    List<JsonSchemaDiagnostic> sink,
  ) {
    if (node.isCircularReference) return;
    final resolved = resolver.resolve(
      schema,
      onUnresolvable: (ref) {
        if (_warnedRefs.add(ref)) {
          sink.add(
            JsonSchemaDiagnostic(
              nodeId: node.id,
              path: node.path,
              severity: JsonSchemaDiagnosticSeverity.warning,
              code: ref.startsWith('#') ? 'invalidRef' : 'unsupportedRef',
              message: ref.startsWith('#')
                  ? 'Schema reference "$ref" could not be resolved.'
                  : 'Schema reference "$ref" is not a local reference and was ignored.',
            ),
          );
        }
      },
    );
    if (resolved == false) {
      sink.add(
        JsonSchemaDiagnostic(
          nodeId: node.id,
          path: node.path,
          severity: JsonSchemaDiagnosticSeverity.error,
          code: 'falseSchema',
          message: 'No value is allowed here.',
        ),
      );
      return;
    }
    if (resolved is! Map) return;
    final schemaMap = resolved;

    // Type first: on mismatch, report only the type problem.
    final typeValue = schemaMap['type'];
    if (typeValue != null) {
      final allowed = <String>{
        if (typeValue is String) typeValue,
        if (typeValue is List)
          for (final t in typeValue)
            if (t is String) t,
      };
      if (allowed.isNotEmpty && !_typeMatches(allowed, node)) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: node.id,
            path: node.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'type',
            message:
                'Expected ${allowed.join(' or ')} but found ${_typeNameOf(node)}.',
          ),
        );
        return;
      }
    }

    final enumValues = schemaMap['enum'];
    if (enumValues is List) {
      final value = document.subtreeJsonValue(node);
      if (!enumValues.any((candidate) => _deepEquals(candidate, value))) {
        _error(node, 'enum', 'Value is not one of the allowed enum values.');
      }
    }
    if (schemaMap.containsKey('const')) {
      final value = document.subtreeJsonValue(node);
      if (!_deepEquals(schemaMap['const'], value)) {
        _error(node, 'const', 'Value does not equal the required constant.');
      }
    }

    _validateCombinators(node, schemaMap, sink);
    _validateScalar(node, schemaMap, sink);
    if (node.isObject) _validateObject(node, schemaMap, sink);
    if (node.isArray) _validateArray(node, schemaMap, sink);
  }

  bool _typeMatches(Set<String> allowed, JsonNode node) {
    if (allowed.contains(_typeNameOf(node))) return true;
    // `integer` is the numeric subtype: whole numbers match it even though
    // nodes report the JSON type name `number`.
    if (allowed.contains('integer') && node.kind == JsonNodeKind.number) {
      final value = node.value as num;
      return value % 1 == 0;
    }
    return false;
  }

  String _typeNameOf(JsonNode node) => switch (node.kind) {
    JsonNodeKind.object => 'object',
    JsonNodeKind.array => 'array',
    JsonNodeKind.string => 'string',
    JsonNodeKind.number => 'number',
    JsonNodeKind.boolean => 'boolean',
    JsonNodeKind.nullValue => 'null',
    JsonNodeKind.circularReference => 'string',
    JsonNodeKind.closingBracket => 'null',
  };

  bool _passes(JsonNode node, Object? schema) {
    final buffer = <JsonSchemaDiagnostic>[];
    validateNode(node, schema, buffer);
    return !buffer.any((d) => d.severity == JsonSchemaDiagnosticSeverity.error);
  }

  void _validateCombinators(
    JsonNode node,
    Map<dynamic, dynamic> schema,
    List<JsonSchemaDiagnostic> sink,
  ) {
    final allOf = schema['allOf'];
    if (allOf is List) {
      for (final sub in allOf) {
        validateNode(node, sub, sink);
      }
    }
    final anyOf = schema['anyOf'];
    if (anyOf is List && anyOf.isNotEmpty) {
      if (!anyOf.any((sub) => _passes(node, sub))) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: node.id,
            path: node.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'anyOf',
            message: 'Value does not match any of the allowed schemas.',
          ),
        );
      }
    }
    final oneOf = schema['oneOf'];
    if (oneOf is List && oneOf.isNotEmpty) {
      final passes = oneOf.where((sub) => _passes(node, sub)).length;
      if (passes != 1) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: node.id,
            path: node.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'oneOf',
            message: passes == 0
                ? 'Value does not match any of the allowed schemas.'
                : 'Value matches more than one of the allowed schemas.',
          ),
        );
      }
    }
    final not = schema['not'];
    if (not != null && _passes(node, not)) {
      sink.add(
        JsonSchemaDiagnostic(
          nodeId: node.id,
          path: node.path,
          severity: JsonSchemaDiagnosticSeverity.error,
          code: 'not',
          message: 'Value must not match the given schema.',
        ),
      );
    }
    if (schema.containsKey('if')) {
      if (_passes(node, schema['if'])) {
        final thenSchema = schema['then'];
        if (thenSchema != null) validateNode(node, thenSchema, sink);
      } else {
        final elseSchema = schema['else'];
        if (elseSchema != null) validateNode(node, elseSchema, sink);
      }
    }
  }

  void _validateScalar(
    JsonNode node,
    Map<dynamic, dynamic> schema,
    List<JsonSchemaDiagnostic> sink,
  ) {
    // Numbers and strings are disjoint kinds; each check self-guards.
    if (node.kind == JsonNodeKind.number) {
      final value = node.value as num;
      final minimum = _asNum(schema['minimum']);
      final exclusiveMinimum = _asNum(schema['exclusiveMinimum']);
      final maximum = _asNum(schema['maximum']);
      final exclusiveMaximum = _asNum(schema['exclusiveMaximum']);
      final legacyExclusiveMin = schema['exclusiveMinimum'] == true;
      final legacyExclusiveMax = schema['exclusiveMaximum'] == true;
      if (minimum != null) {
        if (legacyExclusiveMin && !(value > minimum)) {
          sink.add(
            _diag(
              node,
              'exclusiveMinimum',
              'Value must be greater than $minimum.',
            ),
          );
        } else if (!(value >= minimum)) {
          sink.add(_diag(node, 'minimum', 'Value must be at least $minimum.'));
        }
      }
      if (exclusiveMinimum != null && !(value > exclusiveMinimum)) {
        sink.add(
          _diag(
            node,
            'exclusiveMinimum',
            'Value must be greater than $exclusiveMinimum.',
          ),
        );
      }
      if (maximum != null) {
        if (legacyExclusiveMax && !(value < maximum)) {
          sink.add(
            _diag(
              node,
              'exclusiveMaximum',
              'Value must be less than $maximum.',
            ),
          );
        } else if (!(value <= maximum)) {
          sink.add(_diag(node, 'maximum', 'Value must be at most $maximum.'));
        }
      }
      if (exclusiveMaximum != null && !(value < exclusiveMaximum)) {
        sink.add(
          _diag(
            node,
            'exclusiveMaximum',
            'Value must be less than $exclusiveMaximum.',
          ),
        );
      }
      final multipleOf = _asNum(schema['multipleOf']);
      if (multipleOf != null && multipleOf != 0) {
        final quotient = value / multipleOf;
        if ((quotient - quotient.roundToDouble()).abs() > 1e-9) {
          sink.add(
            _diag(
              node,
              'multipleOf',
              'Value must be a multiple of $multipleOf.',
            ),
          );
        }
      }
    }
    if (node.kind == JsonNodeKind.string) {
      final value = node.value as String;
      final length = value.runes.length;
      final minLength = _asInt(schema['minLength']);
      if (minLength != null && length < minLength) {
        sink.add(
          _diag(
            node,
            'minLength',
            'String must be at least $minLength characters long.',
          ),
        );
      }
      final maxLength = _asInt(schema['maxLength']);
      if (maxLength != null && length > maxLength) {
        sink.add(
          _diag(
            node,
            'maxLength',
            'String must be at most $maxLength characters long.',
          ),
        );
      }
      final pattern = schema['pattern'];
      if (pattern is String && pattern.length <= 1000) {
        final regex = _patternCache.putIfAbsent(pattern, () {
          try {
            return RegExp(pattern);
          } on FormatException {
            return null;
          }
        });
        if (regex != null && !regex.hasMatch(value)) {
          sink.add(
            _diag(
              node,
              'pattern',
              'String does not match the required pattern.',
            ),
          );
        }
      }
    }
  }

  JsonSchemaDiagnostic _diag(JsonNode node, String code, String message) =>
      JsonSchemaDiagnostic(
        nodeId: node.id,
        path: node.path,
        severity: JsonSchemaDiagnosticSeverity.error,
        code: code,
        message: message,
      );

  void _validateObject(
    JsonNode node,
    Map<dynamic, dynamic> schema,
    List<JsonSchemaDiagnostic> sink,
  ) {
    final children = document.childrenOf(node).toList();
    final minProperties = _asInt(schema['minProperties']);
    if (minProperties != null && children.length < minProperties) {
      sink.add(
        _diag(
          node,
          'minProperties',
          'Object must have at least $minProperties properties.',
        ),
      );
    }
    final maxProperties = _asInt(schema['maxProperties']);
    if (maxProperties != null && children.length > maxProperties) {
      sink.add(
        _diag(
          node,
          'maxProperties',
          'Object must have at most $maxProperties properties.',
        ),
      );
    }
    final required = schema['required'];
    if (required is List) {
      final keys = {for (final child in children) child.key};
      for (final entry in required) {
        if (entry is String && !keys.contains(entry)) {
          sink.add(
            JsonSchemaDiagnostic(
              nodeId: node.id,
              path: node.path,
              severity: JsonSchemaDiagnosticSeverity.error,
              code: 'required',
              message: 'Missing required property "$entry".',
            ),
          );
        }
      }
    }
    final properties = schema['properties'];
    final additional = schema['additionalProperties'];
    for (final child in children) {
      final key = child.key;
      if (properties is Map && key != null && properties.containsKey(key)) {
        validateNode(child, properties[key], sink);
      } else if (additional == false) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: child.id,
            path: child.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'additionalProperties',
            message: 'Additional property "$key" is not allowed.',
          ),
        );
      } else if (additional is Map || additional == true) {
        if (additional is Map) validateNode(child, additional, sink);
      }
    }
  }

  void _validateArray(
    JsonNode node,
    Map<dynamic, dynamic> schema,
    List<JsonSchemaDiagnostic> sink,
  ) {
    final children = document.childrenOf(node).toList();
    final minItems = _asInt(schema['minItems']);
    if (minItems != null && children.length < minItems) {
      sink.add(
        _diag(node, 'minItems', 'Array must have at least $minItems items.'),
      );
    }
    final maxItems = _asInt(schema['maxItems']);
    if (maxItems != null && children.length > maxItems) {
      sink.add(
        _diag(node, 'maxItems', 'Array must have at most $maxItems items.'),
      );
    }
    if (schema['uniqueItems'] == true && children.length > 1) {
      final seen = <String>{};
      var duplicate = false;
      for (final child in children) {
        if (!seen.add(document.encodeNode(child))) {
          duplicate = true;
          break;
        }
      }
      if (duplicate) {
        sink.add(_diag(node, 'uniqueItems', 'Array items must be unique.'));
      }
    }
    final prefixItems = schema['prefixItems'];
    final items = schema['items'];
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      if (prefixItems is List && i < prefixItems.length) {
        validateNode(child, prefixItems[i], sink);
      } else if (items == false) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: child.id,
            path: child.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'items',
            message: 'Additional items are not allowed here.',
          ),
        );
      } else if (items is Map) {
        validateNode(child, items, sink);
      }
    }
  }
}

num? _asNum(Object? value) => value is num ? value : null;

int? _asInt(Object? value) => value is num ? value.toInt() : null;

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_deepEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
