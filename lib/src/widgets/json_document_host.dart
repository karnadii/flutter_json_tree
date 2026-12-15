import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit_validation.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../l10n/json_tree_strings.dart';
import 'json_editor_options.dart';

/// Builds the content for a bound [JsonDocumentController].
typedef JsonDocumentHostBuilder = Widget Function(
  BuildContext context,
  JsonDocumentController document,
);

/// Owns the document-controller lifecycle for standalone panes.
///
/// With [document] supplied, the host borrows it: it never loads into it
/// and never disposes it. Without one, the host creates a controller,
/// loads [data] (synchronously on the first frame unless [parseInIsolate]
/// is set), surfaces loading/error states through the supplied builders,
/// and disposes the controller on unmount.
///
/// Internal plumbing shared by `JsonTree`, `JsonCode`, `JsonTable`, and
/// `JsonEditor`.
@internal
class JsonDocumentHost extends StatefulWidget {
  /// Creates a document host.
  const JsonDocumentHost({
    super.key,
    this.document,
    this.data,
    this.dataIsSource = false,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.onChanged,
    this.validator,
    this.schema,
    this.strings,
    this.loadingBuilder,
    this.errorBuilder,
    this.reloadRevision = 0,
    required this.builder,
  });

  /// Externally owned document controller, or `null` to own one.
  final JsonDocumentController? document;

  /// Data for the owned controller. Ignored when [document] is supplied.
  ///
  /// Treated as an already decoded Dart value unless [dataIsSource] is set.
  final Object? data;

  /// Whether [data] is encoded JSON source to parse instead of a decoded
  /// value.
  ///
  /// Managed by the panes' `.source` constructors; consumer code never sets
  /// it directly.
  final bool dataIsSource;

  /// Maximum nesting depth when parsing [data].
  final int maxParseDepth;

  /// Maximum node count when parsing [data].
  final int maxParseNodes;

  /// Whether to parse [data] in a background isolate.
  final bool parseInIsolate;

  /// Whether nested JSON strings expand into inspectable children.
  final bool parseNestedJsonStrings;

  /// Size cap for nested JSON-string inspection.
  final int nestedJsonStringMaxLength;

  /// Forwarded to an owned controller.
  final ValueChanged<JsonDocumentChange>? onChanged;

  /// Forwarded to an owned controller.
  final JsonEditValidator? validator;

  /// Forwarded to an owned controller.
  final Object? schema;

  /// Labels for the default loading/error states.
  final JsonEditorStrings? strings;

  /// Loading state builder (owned async loads only).
  final WidgetBuilder? loadingBuilder;

  /// Error state builder for owned parse failures.
  final JsonEditorErrorBuilder? errorBuilder;

  /// Forces an owned reload when changed, even if [data] and the parse
  /// limits are unchanged.
  ///
  /// `JsonTree` uses this when its initial-expand-depth option changes:
  /// historically that reloads the owned document so the new depth applies
  /// to a fresh view state. Ignored for borrowed controllers.
  final int reloadRevision;

  /// Builds the pane content for the resolved document controller.
  final JsonDocumentHostBuilder builder;

  @override
  State<JsonDocumentHost> createState() => _JsonDocumentHostState();
}

class _JsonDocumentHostState extends State<JsonDocumentHost> {
  late JsonDocumentController _controller;
  bool _ownsController = true;
  bool _isParsing = false;
  Object? _error;
  StackTrace? _errorStackTrace;
  int _loadGeneration = 0;

  JsonEditorStrings get _strings =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  @override
  void initState() {
    super.initState();
    _setup();
    if (_ownsController && widget.data != null) {
      if (!widget.parseInIsolate) {
        try {
          _controller.setDocument(_parse(widget.data!));
        } catch (error, stackTrace) {
          _error = error;
          _errorStackTrace = stackTrace;
        }
      } else {
        _isParsing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadAsync();
        });
      }
    }
  }

  JsonDocument _parse(Object? data) {
    if (widget.dataIsSource) {
      return JsonDocument.parse(
        data! as String,
        maxDepth: widget.maxParseDepth,
        maxNodes: widget.maxParseNodes,
        parseNestedJsonStrings: widget.parseNestedJsonStrings,
        nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
      );
    }
    return JsonDocument.fromValue(
      data,
      maxDepth: widget.maxParseDepth,
      maxNodes: widget.maxParseNodes,
      parseNestedJsonStrings: widget.parseNestedJsonStrings,
      nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
    );
  }

  void _setup() {
    final supplied = widget.document;
    if (supplied != null) {
      _ownsController = false;
      _controller = supplied;
    } else {
      _ownsController = true;
      _controller = JsonDocumentController(
        validator: widget.validator,
        onChanged: widget.onChanged,
        schema: widget.schema,
      );
    }
  }

  Future<void> _loadAsync() async {
    final generation = ++_loadGeneration;
    final data = widget.data;
    if (data == null) {
      if (_ownsController) {
        _controller.setDocument(JsonDocument.empty());
      }
      if (mounted) {
        setState(() {
          _isParsing = false;
          _error = null;
          _errorStackTrace = null;
        });
      }
      return;
    }
    try {
      final options = (
        maxDepth: widget.maxParseDepth,
        maxNodes: widget.maxParseNodes,
        nested: widget.parseNestedJsonStrings,
        nestedMax: widget.nestedJsonStringMaxLength,
      );
      if (widget.dataIsSource) {
        await _controller.loadAsync(
          data as String,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
        );
      } else {
        await _controller.loadValueAsync(
          data,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
        );
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isParsing = false;
        _error = null;
        _errorStackTrace = null;
      });
    } catch (error, stackTrace) {
      if (!mounted || generation != _loadGeneration) return;
      if (_ownsController) {
        _controller.setDocument(JsonDocument.empty());
      }
      setState(() {
        _isParsing = false;
        _error = error;
        _errorStackTrace = stackTrace;
      });
    }
  }

  @override
  void didUpdateWidget(JsonDocumentHost old) {
    super.didUpdateWidget(old);
    if (widget.document != old.document) {
      _loadGeneration++;
      if (_ownsController) _controller.dispose();
      _isParsing = false;
      _error = null;
      _errorStackTrace = null;
      _setup();
      if (_ownsController && widget.data != null) {
        if (!widget.parseInIsolate) {
          try {
            _controller.setDocument(_parse(widget.data!));
          } catch (error, stackTrace) {
            _error = error;
            _errorStackTrace = stackTrace;
          }
        } else {
          _isParsing = true;
          _loadAsync();
        }
      }
      return;
    }
    if (_ownsController) {
      if (widget.validator != old.validator) {
        _controller.validator = widget.validator;
      }
      if (widget.onChanged != old.onChanged) {
        _controller.onChanged = widget.onChanged;
      }
      final schemaChanged = !identical(widget.schema, old.schema);
      final needsReload =
          widget.data != old.data ||
          widget.dataIsSource != old.dataIsSource ||
          widget.reloadRevision != old.reloadRevision ||
          widget.maxParseDepth != old.maxParseDepth ||
          widget.maxParseNodes != old.maxParseNodes ||
          widget.parseNestedJsonStrings != old.parseNestedJsonStrings ||
          (widget.parseNestedJsonStrings &&
              widget.nestedJsonStringMaxLength !=
                  old.nestedJsonStringMaxLength) ||
          (_isParsing && widget.parseInIsolate != old.parseInIsolate);
      if (needsReload) {
        if (schemaChanged) {
          _controller.core.setSchemaWithoutRevalidate(widget.schema);
        }
        if (widget.parseInIsolate) {
          setState(() => _isParsing = true);
          _loadAsync();
        } else {
          _loadGeneration++;
          try {
            _controller.setDocument(
              widget.data == null ? JsonDocument.empty() : _parse(widget.data!),
            );
            setState(() {
              _isParsing = false;
              _error = null;
              _errorStackTrace = null;
            });
          } catch (error, stackTrace) {
            _controller.setDocument(JsonDocument.empty());
            setState(() {
              _isParsing = false;
              _error = error;
              _errorStackTrace = stackTrace;
            });
          }
        }
      } else if (schemaChanged) {
        _controller.schema = widget.schema;
      }
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isParsing) {
      final foreground = Theme.of(context).colorScheme.onSurface
          .withValues(alpha: 0.7);
      return widget.loadingBuilder?.call(context) ??
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(_strings.loading, style: TextStyle(color: foreground)),
              ],
            ),
          );
    }
    final error = _error;
    if (error != null) {
      final errorColor = Theme.of(context).colorScheme.error;
      return widget.errorBuilder?.call(context, error, _errorStackTrace) ??
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${_strings.errorTitle}: $error',
                textAlign: TextAlign.center,
                style: TextStyle(color: errorColor),
              ),
            ),
          );
    }
    return widget.builder(context, _controller);
  }
}
