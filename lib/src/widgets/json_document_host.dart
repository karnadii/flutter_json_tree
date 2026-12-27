import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit_validation.dart';
import '../core/json_equality.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_repair.dart';
import '../core/json_syntax_error.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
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
    this.canRepair = false,
    this.onBrokenSource,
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

  /// Whether the default error state offers to repair source that is not
  /// valid JSON. Set by editable panes.
  final bool canRepair;

  /// Opens source that is not valid JSON as text, on an empty document,
  /// instead of showing the error state. An [errorBuilder] goes first.
  final void Function(JsonDocumentController document, String source)?
  onBrokenSource;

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

  /// Whether the first load is over, so panes can be on screen.
  bool _loadedOnce = false;

  /// Why the last repair did not work.
  String? _repairMessage;

  JsonEditorStrings get _strings =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  @override
  void initState() {
    super.initState();
    _setup();
    if (_ownsController) {
      if (widget.parseInIsolate && !_startsEmpty) {
        _isParsing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadAsync();
        });
      } else {
        _loadSync();
        _loadedOnce = true;
      }
    }
  }

  /// Loads the widget's data on this frame.
  ///
  /// With [keepSame], data that equals the current document keeps it along
  /// with its history and view state.
  void _loadSync({bool keepSame = false}) {
    _loadGeneration++;
    _repairMessage = null;
    _isParsing = false;
    _error = null;
    _errorStackTrace = null;
    final data = widget.data;
    final core = _controller.core;
    try {
      if (_startsEmpty) {
        _loadEmpty();
      } else if (widget.dataIsSource) {
        core.load(
          data as String,
          maxDepth: widget.maxParseDepth,
          maxNodes: widget.maxParseNodes,
          parseNestedJsonStrings: widget.parseNestedJsonStrings,
          nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
          keepSame: keepSame,
        );
      } else {
        core.loadValue(
          data,
          maxDepth: widget.maxParseDepth,
          maxNodes: widget.maxParseNodes,
          parseNestedJsonStrings: widget.parseNestedJsonStrings,
          nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
          keepSame: keepSame,
        );
      }
    } catch (error, stackTrace) {
      core.setDocument(JsonDocument.empty());
      if (_openBrokenSource()) return;
      _error = error;
      _errorStackTrace = stackTrace;
    }
  }

  /// Hands source that is not JSON to [JsonDocumentHost.onBrokenSource];
  /// `false` when the error state should show instead.
  bool _openBrokenSource() {
    if (widget.onBrokenSource == null ||
        widget.errorBuilder != null ||
        !_isBrokenSource) {
      return false;
    }
    final source = widget.data! as String;
    if (SchedulerBinding.instance.schedulerPhase !=
            SchedulerPhase.persistentCallbacks ||
        !_loadedOnce) {
      widget.onBrokenSource!(_controller, source);
    } else {
      // A pane that is already on screen cannot change during a build.
      final generation = _loadGeneration;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _loadGeneration) return;
        widget.onBrokenSource?.call(_controller, source);
      });
    }
    return true;
  }

  /// Whether the data is source text with a syntax error, as opposed to
  /// valid JSON beyond a limit.
  bool get _isBrokenSource {
    final data = widget.data;
    return widget.dataIsSource && data is String && !isJson(data);
  }

  /// Repairs the source and makes it the document, as an edit that can be
  /// undone and saved.
  void _repair() {
    final JsonEditResult result;
    try {
      _loadEmpty();
      result = _controller.setRoot(
        decodeJson(repairJson(widget.data! as String).text),
      );
    } on FormatException {
      setState(() => _repairMessage = _strings.repairFailed);
      return;
    }
    setState(() {
      if (result.applied) {
        _error = null;
        _errorStackTrace = null;
      } else {
        final validation = result.validation;
        _repairMessage = validation.source == JsonEditValidationSource.validator
            ? validation.message
            : _strings.edit.errorMessage(validation.code!);
      }
    });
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

  /// Whether there is nothing to load: no data, or source without text, such
  /// as a new file.
  bool get _startsEmpty {
    final data = widget.data;
    return data == null ||
        (widget.dataIsSource && (data as String).trim().isEmpty);
  }

  void _loadEmpty() => _controller.core.loadEmpty(
    maxDepth: widget.maxParseDepth,
    maxNodes: widget.maxParseNodes,
    parseNestedJsonStrings: widget.parseNestedJsonStrings,
    nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
  );

  /// Like [_loadSync], parsing on a background isolate.
  Future<void> _loadAsync({bool keepSame = false}) async {
    final generation = ++_loadGeneration;
    _repairMessage = null;
    final data = widget.data;
    if (_startsEmpty) {
      if (_ownsController) _loadEmpty();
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
        await _controller.core.loadAsync(
          data as String,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
          keepSame: keepSame,
        );
      } else {
        await _controller.core.loadValueAsync(
          data,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
          keepSame: keepSame,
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
        if (_openBrokenSource()) {
          setState(() => _isParsing = false);
          return;
        }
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
      if (_ownsController) {
        if (widget.parseInIsolate && !_startsEmpty) {
          _isParsing = true;
          _loadAsync();
        } else {
          _loadSync();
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
      final schemaChanged =
          !identical(widget.schema, old.schema) &&
          !_sameValue(widget.schema, old.schema);
      final optionsChanged =
          widget.dataIsSource != old.dataIsSource ||
          widget.reloadRevision != old.reloadRevision ||
          widget.maxParseDepth != old.maxParseDepth ||
          widget.maxParseNodes != old.maxParseNodes ||
          widget.parseNestedJsonStrings != old.parseNestedJsonStrings ||
          (widget.parseNestedJsonStrings &&
              widget.nestedJsonStringMaxLength !=
                  old.nestedJsonStringMaxLength) ||
          (_isParsing && widget.parseInIsolate != old.parseInIsolate);
      if (optionsChanged || _dataChanged(old)) {
        if (schemaChanged) {
          _controller.core.setSchemaWithoutRevalidate(widget.schema);
        }
        // A parent often rebuilds with the document it got from onChanged.
        final keepSame = !optionsChanged && !schemaChanged;
        if (widget.parseInIsolate) {
          _isParsing = true;
          _loadAsync(keepSame: keepSame);
        } else {
          _loadSync(keepSame: keepSame);
        }
      } else if (schemaChanged) {
        _controller.schema = widget.schema;
      }
    }
  }

  /// Whether the parent supplied different data, not just a new instance.
  ///
  /// `JsonTree(data: {'a': 1})` builds a new map on every parent rebuild.
  /// Reloading an equal one would throw away the user's edits.
  bool _dataChanged(JsonDocumentHost old) {
    final data = widget.data;
    if (data == old.data) return false;
    if (data == null || old.data == null) return true;
    return !_sameValue(data, old.data);
  }

  bool _sameValue(Object? a, Object? b) =>
      sameJsonValue(a, b, maxValues: widget.maxParseNodes);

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
      return widget.errorBuilder?.call(context, error, _errorStackTrace) ??
          _buildError(context, error);
    }
    return widget.builder(context, _controller);
  }

  Widget _buildError(BuildContext context, Object error) {
    final strings = _strings;
    final style = JsonEditorTheme.resolve(context);
    final scheme = Theme.of(context).colorScheme;
    final canRepair = widget.canRepair && _isBrokenSource;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 28, color: scheme.error),
            const SizedBox(height: 8),
            Text(
              strings.errorTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _repairMessage ?? _describe(error),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (canRepair && _repairMessage == null) ...[
              const SizedBox(height: 12),
              JsonEditorButton(
                icon: Icons.auto_fix_high_rounded,
                label: strings.repair,
                variant: JsonEditorButtonVariant.outline,
                size: JsonEditorButtonSize.forBar(context, style: style),
                labelMode: JsonEditorButtonLabelMode.always,
                onPressed: _repair,
                style: style,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// [error] without exception names, and with its place in the source.
  String _describe(Object error) {
    if (error is! FormatException) return '$error';
    final message = error is JsonSyntaxError
        ? _strings.syntaxError(error)
        : error.message;
    final source = error.source;
    final offset = error.offset;
    if (source is! String || offset == null || offset > source.length) {
      return message;
    }
    final before = source.substring(0, offset);
    final line = '\n'.allMatches(before).length + 1;
    final column = offset - (before.lastIndexOf('\n') + 1) + 1;
    return '$message '
        '(${_strings.codeLineColumn(line: line, column: column)})';
  }
}
