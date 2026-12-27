import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';
import 'json_pointer.dart';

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
final class JsonSchemaDiagnostic {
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
  /// for schema problems — `invalidSchema`, `invalidRef`, `refCycle`,
  /// `refHopLimit`, `unsupportedRef`.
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
  if (root == null) {
    return List<JsonSchemaDiagnostic>.unmodifiable(
      const <JsonSchemaDiagnostic>[],
    );
  }
  // Resolve positions once: node ids are stable but a document edit can move
  // a node, so ids alone do not encode current document order.
  final positionById = <JsonNodeId, int>{
    for (final node in document.nodes) node.id: node.flatIndex,
  };
  validator.validateSchemaShape(schema, root);
  validator.validateNode(root, schema, validator.diagnostics);
  validator.diagnostics.sort((a, b) => _compareDiagnostics(a, b, positionById));
  return List<JsonSchemaDiagnostic>.unmodifiable(validator.diagnostics);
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
  return resolveSchemaAt([
    for (final step in chain.reversed.skip(1)) step.arrayIndex ?? step.key!,
  ], rootSchema);
}

/// Returns the effective schema for the value at [path] under [rootSchema].
///
/// [path] has a string for each key and a number for each array index. See
/// [resolveSchemaForNode], which does the same for a node.
@internal
Object? resolveSchemaAt(List<Object> path, Object? rootSchema) {
  final resolver = _RefResolver(rootSchema);
  var schema = resolver.resolve(rootSchema);
  for (final step in path) {
    if (schema is! Map) return schema;
    schema = _childSchema(schema, step);
    if (schema == null) return null;
    schema = resolver.resolve(schema);
  }
  return schema;
}

/// The subschema of [parentSchema] applying to the key or index [step], or
/// `null`.
Object? _childSchema(Map<dynamic, dynamic> parentSchema, Object step) {
  if (step is int) {
    final prefix = parentSchema['prefixItems'];
    if (prefix is List && step < prefix.length) return prefix[step];
    return parentSchema['items'];
  }
  final properties = parentSchema['properties'];
  if (properties is Map && properties.containsKey(step)) {
    return properties[step];
  }
  final additional = parentSchema['additionalProperties'];
  return additional is Map || additional is bool ? additional : null;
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

int _compareDiagnostics(
  JsonSchemaDiagnostic a,
  JsonSchemaDiagnostic b,
  Map<JsonNodeId, int> positionById,
) {
  // Schema problems carry no node id and sort first.
  final positionA = a.nodeId == null ? -1 : (positionById[a.nodeId] ?? -1);
  final positionB = b.nodeId == null ? -1 : (positionById[b.nodeId] ?? -1);
  final byPosition = positionA.compareTo(positionB);
  if (byPosition != 0) return byPosition;
  final bySeverity = a.severity.index.compareTo(b.severity.index);
  if (bySeverity != 0) return bySeverity;
  final byCode = a.code.compareTo(b.code);
  if (byCode != 0) return byCode;
  final byPath = a.path.compareTo(b.path);
  if (byPath != 0) return byPath;
  final byNode = (a.nodeId?.index ?? -1).compareTo(b.nodeId?.index ?? -1);
  if (byNode != 0) return byNode;
  return a.message.compareTo(b.message);
}

/// Resolves local JSON Pointers (`#`, `#/a/b`) against a root schema.
class _RefResolver {
  _RefResolver(this.rootSchema);

  final Object? rootSchema;
  final Map<String, Object?> _pointerCache = {};

  /// Follows `$ref` hops from [schema]; returns the effective schema
  /// (a `Map`, a boolean, or the input unchanged when not a map/bool).
  /// Problems are recorded once per code and ref into [sink] when provided:
  /// `refCycle` for a repeated ref, `refHopLimit` for an over-long chain,
  /// `invalidRef` for a missing pointer, and `unsupportedRef` for a
  /// non-local ref.
  Object? resolve(
    Object? schema, {
    JsonNode? node,
    List<JsonSchemaDiagnostic>? sink,
    Set<String>? validatorWarnedRefs,
  }) {
    if (schema is! Map) return schema;
    final firstRef = schema[r'$ref'];
    if (firstRef is! String) return schema;
    Object? current = schema;
    final seen = <String>{};
    var hops = 0;
    while (current is Map && current[r'$ref'] is String) {
      final ref = current[r'$ref'] as String;
      if (!ref.startsWith('#')) {
        _emitRefProblem(
          'unsupportedRef',
          ref,
          'Schema reference "$ref" is not a local reference and was ignored.',
          node,
          sink,
          validatorWarnedRefs,
        );
        return current;
      }
      if (!seen.add(ref)) {
        _emitRefProblem(
          'refCycle',
          ref,
          'Schema reference "$ref" forms a cycle and was ignored.',
          node,
          sink,
          validatorWarnedRefs,
        );
        return const <String, Object?>{};
      }
      if (hops++ >= _maxRefHops) {
        _emitRefProblem(
          'refHopLimit',
          ref,
          'Schema reference chain exceeds $_maxRefHops hops at "$ref" and '
              'was ignored.',
          node,
          sink,
          validatorWarnedRefs,
        );
        return const <String, Object?>{};
      }
      final target = _resolvePointer(ref);
      if (target == _unresolved) {
        _emitRefProblem(
          'invalidRef',
          ref,
          'Schema reference "$ref" could not be resolved.',
          node,
          sink,
          validatorWarnedRefs,
        );
        return current;
      }
      current = target;
      // A `$ref` masks sibling keywords in older drafts but composes in
      // 2020-12; sibling keywords besides `$ref` are unusual enough that
      // following the ref alone is the documented v1 behaviour.
    }
    return current;
  }

  /// Maximum number of `$ref` hops followed from one schema before the chain
  /// is treated as pathological. Cycles are detected separately by tracking
  /// the refs seen in the chain, so legal recursive schemas that advance to a
  /// child node are unaffected.
  static const int _maxRefHops = 64;

  static void _emitRefProblem(
    String code,
    String ref,
    String message,
    JsonNode? node,
    List<JsonSchemaDiagnostic>? sink,
    Set<String>? warnedRefs,
  ) {
    if (sink == null || node == null || warnedRefs == null) return;
    if (!warnedRefs.add('$code\u0000$ref')) return;
    sink.add(
      JsonSchemaDiagnostic(
        nodeId: node.id,
        path: node.path,
        severity: JsonSchemaDiagnosticSeverity.warning,
        code: code,
        message: message,
      ),
    );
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
    final segments = parseJsonPointer(ref);
    if (segments == null) return _unresolved;
    Object? current = rootSchema;
    for (final segment in segments) {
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
            final compiled = RegExp(pattern);
            if (pattern.length <= 1000) {
              _patternCache.putIfAbsent(pattern, () => compiled);
            }
          } on FormatException {
            if (pattern.length <= 1000) {
              _patternCache[pattern] = null;
            }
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
    final stack = <({JsonNode node, Object? schema})>[
      (node: node, schema: schema),
    ];
    final nodes = document.nodes;
    while (stack.isNotEmpty) {
      final item = stack.removeLast();
      final currentNode = item.node;
      if (currentNode.isCircularReference) continue;
      final resolved = resolver.resolve(
        item.schema,
        node: currentNode,
        sink: sink,
        validatorWarnedRefs: _warnedRefs,
      );
      if (resolved == false) {
        sink.add(
          JsonSchemaDiagnostic(
            nodeId: currentNode.id,
            path: currentNode.path,
            severity: JsonSchemaDiagnosticSeverity.error,
            code: 'falseSchema',
            message: 'No value is allowed here.',
          ),
        );
        continue;
      }
      if (resolved is! Map) continue;
      final schemaMap = resolved;

      // Type first: on mismatch, report only the type problem.
      final typeValue = schemaMap['type'];
      if (typeValue is String) {
        if (!_singleTypeMatches(typeValue, currentNode)) {
          sink.add(
            JsonSchemaDiagnostic(
              nodeId: currentNode.id,
              path: currentNode.path,
              severity: JsonSchemaDiagnosticSeverity.error,
              code: 'type',
              message:
                  'Expected $typeValue but found ${_typeNameOf(currentNode)}.',
            ),
          );
          continue;
        }
      } else if (typeValue is List) {
        final allowed = <String>{
          for (final t in typeValue)
            if (t is String) t,
        };
        if (allowed.isNotEmpty && !_typeMatches(allowed, currentNode)) {
          sink.add(
            JsonSchemaDiagnostic(
              nodeId: currentNode.id,
              path: currentNode.path,
              severity: JsonSchemaDiagnosticSeverity.error,
              code: 'type',
              message:
                  'Expected ${allowed.join(' or ')} but found ${_typeNameOf(currentNode)}.',
            ),
          );
          continue;
        }
      }

      final enumValues = schemaMap['enum'];
      if (enumValues is List) {
        final value = document.subtreeJsonValue(currentNode);
        if (!enumValues.any((candidate) => _deepEquals(candidate, value))) {
          sink.add(
            _diag(
              currentNode,
              'enum',
              'Value is not one of the allowed enum values.',
            ),
          );
        }
      }
      if (schemaMap.containsKey('const')) {
        final value = document.subtreeJsonValue(currentNode);
        if (!_deepEquals(schemaMap['const'], value)) {
          sink.add(
            _diag(
              currentNode,
              'const',
              'Value does not equal the required constant.',
            ),
          );
        }
      }

      final anyOf = schemaMap['anyOf'];
      if (anyOf is List && anyOf.isNotEmpty) {
        if (!anyOf.any((sub) => _passes(currentNode, sub))) {
          sink.add(
            _diag(
              currentNode,
              'anyOf',
              'Value does not match any of the allowed schemas.',
            ),
          );
        }
      }
      final oneOf = schemaMap['oneOf'];
      if (oneOf is List && oneOf.isNotEmpty) {
        var passes = 0;
        for (final sub in oneOf) {
          if (_passes(currentNode, sub)) {
            passes++;
            if (passes > 1) break;
          }
        }
        if (passes != 1) {
          sink.add(
            _diag(
              currentNode,
              'oneOf',
              passes == 0
                  ? 'Value does not match any of the allowed schemas.'
                  : 'Value matches more than one of the allowed schemas.',
            ),
          );
        }
      }
      final not = schemaMap['not'];
      if (not != null && _passes(currentNode, not)) {
        sink.add(
          _diag(currentNode, 'not', 'Value must not match the given schema.'),
        );
      }

      Object? branchSchema;
      if (schemaMap.containsKey('if')) {
        branchSchema = _passes(currentNode, schemaMap['if'])
            ? schemaMap['then']
            : schemaMap['else'];
      }

      _validateScalar(currentNode, schemaMap, sink);

      // Push children first, then `then`/`else`, then `allOf` (reversed within
      // each group) so LIFO execution visits them in standard recursive order.
      if (currentNode.isObject) {
        _validateObject(currentNode, schemaMap, sink, nodes, stack);
      } else if (currentNode.isArray) {
        _validateArray(currentNode, schemaMap, sink, nodes, stack);
      }
      if (branchSchema != null) {
        stack.add((node: currentNode, schema: branchSchema));
      }
      final allOf = schemaMap['allOf'];
      if (allOf is List) {
        for (var i = allOf.length - 1; i >= 0; i--) {
          stack.add((node: currentNode, schema: allOf[i]));
        }
      }
    }
  }

  bool _singleTypeMatches(String expected, JsonNode node) {
    if (expected == _typeNameOf(node)) return true;
    if (expected == 'integer' && node.kind == JsonNodeKind.number) {
      final value = node.value as num;
      return value % 1 == 0;
    }
    return false;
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
    for (final d in buffer) {
      if (d.severity == JsonSchemaDiagnosticSeverity.error) return false;
    }
    return true;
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
      final minLength = _asInt(schema['minLength']);
      final maxLength = _asInt(schema['maxLength']);
      if (minLength != null || maxLength != null) {
        final length = value.runes.length;
        if (minLength != null && length < minLength) {
          sink.add(
            _diag(
              node,
              'minLength',
              'String must be at least $minLength characters long.',
            ),
          );
        }
        if (maxLength != null && length > maxLength) {
          sink.add(
            _diag(
              node,
              'maxLength',
              'String must be at most $maxLength characters long.',
            ),
          );
        }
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
    List<JsonNode> nodes,
    List<({JsonNode node, Object? schema})> workStack,
  ) {
    final childCount = node.childCount;
    final minProperties = _asInt(schema['minProperties']);
    if (minProperties != null && childCount < minProperties) {
      sink.add(
        _diag(
          node,
          'minProperties',
          'Object must have at least $minProperties properties.',
        ),
      );
    }
    final maxProperties = _asInt(schema['maxProperties']);
    if (maxProperties != null && childCount > maxProperties) {
      sink.add(
        _diag(
          node,
          'maxProperties',
          'Object must have at most $maxProperties properties.',
        ),
      );
    }
    final required = schema['required'];
    final properties = schema['properties'];
    final additional = schema['additionalProperties'];
    final needRequired = required is List;
    final checkChildren =
        properties is Map || additional == false || additional is Map;
    if (!needRequired && !checkChildren) return;

    final end = node.subtreeEndIndex;
    final keys = needRequired ? <String?>{} : null;
    final pushStart = workStack.length;
    var index = node.flatIndex + 1;
    while (index < end && index < nodes.length) {
      final child = nodes[index];
      if (child.isClosingBracket) break;
      final key = child.key;
      keys?.add(key);
      if (checkChildren) {
        if (properties is Map && key != null && properties.containsKey(key)) {
          workStack.add((node: child, schema: properties[key]));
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
        } else if (additional is Map) {
          workStack.add((node: child, schema: additional));
        }
      }
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
    _reverseRange(workStack, pushStart, workStack.length);

    if (needRequired) {
      for (final entry in required) {
        if (entry is String && !keys!.contains(entry)) {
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
  }

  void _validateArray(
    JsonNode node,
    Map<dynamic, dynamic> schema,
    List<JsonSchemaDiagnostic> sink,
    List<JsonNode> nodes,
    List<({JsonNode node, Object? schema})> workStack,
  ) {
    final childCount = node.childCount;
    final minItems = _asInt(schema['minItems']);
    if (minItems != null && childCount < minItems) {
      sink.add(
        _diag(node, 'minItems', 'Array must have at least $minItems items.'),
      );
    }
    final maxItems = _asInt(schema['maxItems']);
    if (maxItems != null && childCount > maxItems) {
      sink.add(
        _diag(node, 'maxItems', 'Array must have at most $maxItems items.'),
      );
    }
    final checkUnique = schema['uniqueItems'] == true && childCount > 1;
    final prefixItems = schema['prefixItems'];
    final items = schema['items'];
    final checkChildren = prefixItems is List || items == false || items is Map;
    if (!checkUnique && !checkChildren) return;

    final seen = checkUnique ? <String>{} : null;
    var duplicate = false;
    final end = node.subtreeEndIndex;
    final pushStart = workStack.length;
    var index = node.flatIndex + 1;
    var i = 0;
    while (index < end && index < nodes.length) {
      final child = nodes[index];
      if (child.isClosingBracket) break;
      if (seen != null && !duplicate) {
        if (!seen.add(document.encodeNode(child))) {
          duplicate = true;
        }
      }
      if (prefixItems is List && i < prefixItems.length) {
        workStack.add((node: child, schema: prefixItems[i]));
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
        workStack.add((node: child, schema: items));
      }
      i++;
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
    _reverseRange(workStack, pushStart, workStack.length);
    if (duplicate) {
      sink.add(_diag(node, 'uniqueItems', 'Array items must be unique.'));
    }
  }
}

void _reverseRange<T>(List<T> list, int start, int end) {
  var left = start;
  var right = end - 1;
  while (left < right) {
    final tmp = list[left];
    list[left] = list[right];
    list[right] = tmp;
    left++;
    right--;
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
