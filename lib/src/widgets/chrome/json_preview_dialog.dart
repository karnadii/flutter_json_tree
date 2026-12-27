import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_material_theme.dart';
import '../../theme/json_tree_style.dart';
import 'json_editor_button.dart';
import 'json_editor_dialog.dart';

/// A window with settings on one side and their result on the other, or one
/// above the other on a narrow screen.
///
/// `Ctrl`/`Cmd`+`Enter` confirms, as does the primary button.
@internal
class JsonPreviewDialog extends StatelessWidget {
  /// Creates the window.
  const JsonPreviewDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.confirmLabel,
    required this.confirmKey,
    required this.onConfirm,
    required this.settings,
    required this.preview,
    required this.note,
    required this.noteKey,
    required this.style,
    required this.strings,
    this.isOutdated = false,
    this.settingsWidth = 400,
  });

  /// Header of the window.
  final String title;

  /// Icon beside [title].
  final IconData icon;

  /// Label of the primary button.
  final String confirmLabel;

  /// Key of the primary button.
  final Key confirmKey;

  /// Runs the primary button; `null` disables it.
  final VoidCallback? onConfirm;

  /// What the user chooses.
  final Widget settings;

  /// The result of it, which fills its box.
  final Widget preview;

  /// A few words on the result, read out when they change.
  final String note;

  /// Key of the text with [note].
  final Key noteKey;

  /// Dims [preview] while it does not show the settings, as after a mistake.
  final bool isOutdated;

  /// Width of [settings] beside the preview.
  final double settingsWidth;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// Resolved labels.
  final JsonEditorStrings strings;

  /// Text of the window.
  static TextStyle textStyle(JsonEditorStyle style) => TextStyle(
    fontSize: JsonEditorChromeMetrics.from(style.metrics).fontSize,
    color: style.palette.foreground ?? style.palette.bracket,
  );

  @override
  Widget build(BuildContext context) {
    final edit = strings.edit;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760;
    final height = math.max(
      200.0,
      math.min(size.height * 0.85 - 150, wide ? 520.0 : 2000.0),
    );
    return Theme(
      data: jsonEditorMaterialTheme(context, style),
      child: Builder(
        builder: (context) => CallbackShortcuts(
          bindings: {
            for (final apple in [false, true])
              SingleActivator(
                LogicalKeyboardKey.enter,
                control: !apple,
                meta: apple,
              ): () =>
                  onConfirm?.call(),
          },
          child: JsonEditorDialog(
            title: title,
            icon: icon,
            maxWidth: 920,
            style: style,
            strings: strings,
            semanticLabel: title,
            onClose: () => Navigator.of(context).pop(),
            actions: [
              JsonEditorDialogAction(
                label: edit.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              JsonEditorDialogAction(
                key: confirmKey,
                label: confirmLabel,
                variant: JsonEditorButtonVariant.primary,
                onPressed: onConfirm,
              ),
            ],
            body: wide
                ? SizedBox(
                    height: height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: settingsWidth,
                          child: SingleChildScrollView(
                            padding: const EdgeInsetsDirectional.only(end: 16),
                            child: settings,
                          ),
                        ),
                        Expanded(child: _previewPane()),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        settings,
                        const SizedBox(height: 16),
                        SizedBox(
                          height: math.min(280, height * 0.5),
                          child: _previewPane(),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _previewPane() {
    final text = textStyle(style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JsonDialogHeading(
          strings.edit.preview,
          style: style,
          trailing: Semantics(
            liveRegion: true,
            child: Text(
              note,
              key: noteKey,
              textAlign: TextAlign.end,
              style: text.copyWith(color: text.color!.withValues(alpha: 0.75)),
            ),
          ),
        ),
        Expanded(
          child: AnimatedOpacity(
            opacity: isOutdated ? 0.45 : 1,
            duration: const Duration(milliseconds: 120),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border.all(color: text.color!.withValues(alpha: 0.15)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: preview,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A title over a group of settings.
@internal
class JsonDialogHeading extends StatelessWidget {
  /// Creates a heading.
  const JsonDialogHeading(
    this.text, {
    super.key,
    required this.style,
    this.trailing,
  });

  /// The title.
  final String text;

  /// What stands at the other end of the line.
  final Widget? trailing;

  /// Resolved visual style.
  final JsonEditorStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Semantics(
          header: true,
          child: Text(
            text,
            style: JsonPreviewDialog.textStyle(style)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: trailing,
          ),
        ),
      ],
    ),
  );
}

/// A checkbox with its label; the whole line toggles it.
@internal
class JsonDialogCheckRow extends StatelessWidget {
  /// Creates a line. Without [onChanged] it cannot be changed.
  const JsonDialogCheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.style,
    this.depth = 0,
    this.onChanged,
  });

  /// Text beside the box.
  final String label;

  /// Whether it is checked; `null` for some of the ones below it.
  final bool? value;

  /// Levels of indentation.
  final int depth;

  /// Called to toggle it.
  final VoidCallback? onChanged;

  /// Resolved visual style.
  final JsonEditorStyle style;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final text = JsonPreviewDialog.textStyle(style);
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged,
        borderRadius: BorderRadius.circular(6),
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(
              math.max(28, style.metrics.actionExtent + 6),
              JsonEditorButtonSize.fromMetrics(style.metrics).metrics.tapExtent,
            ),
          ),
          child: Row(
            children: [
              SizedBox(width: depth * 18),
              Checkbox(
                value: value,
                tristate: value == null,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: onChanged == null ? null : (_) => onChanged(),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  drawableText(label),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: onChanged == null
                      ? text.copyWith(color: text.color!.withValues(alpha: 0.7))
                      : text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
