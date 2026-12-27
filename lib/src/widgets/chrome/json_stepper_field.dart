import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/json_tree_style.dart';
import 'json_editor_button.dart';

/// A small number field with buttons that count up and down.
///
/// The up and down arrow keys count too.
@internal
class JsonStepperField extends StatelessWidget {
  /// Creates the field.
  const JsonStepperField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.label,
    required this.increaseLabel,
    required this.decreaseLabel,
    required this.onStep,
    required this.onChanged,
    required this.onSubmitted,
    required this.inputFormatters,
    required this.textStyle,
    required this.style,
    this.isValid = true,
    this.autofocus = false,
    this.keyboardType = TextInputType.number,
  });

  /// Key of the text field.
  final Key? fieldKey;

  /// Holds the number as text.
  final TextEditingController controller;

  /// Name of the number.
  final String label;

  /// Tooltip of the button that counts up.
  final String increaseLabel;

  /// Tooltip of the button that counts down.
  final String decreaseLabel;

  /// Counts by one up or down.
  final ValueChanged<int> onStep;

  /// Called when the text changes.
  final VoidCallback onChanged;

  /// Called for `Enter`.
  final VoidCallback onSubmitted;

  /// What can be typed.
  final List<TextInputFormatter> inputFormatters;

  /// Text of the number.
  final TextStyle textStyle;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// Whether the text is a valid number.
  final bool isValid;

  /// Whether the field takes the focus.
  final bool autofocus;

  /// The keyboard on a touch screen.
  final TextInputType keyboardType;

  static const double _stepperInset = 2;

  @override
  Widget build(BuildContext context) {
    final touch =
        JsonEditorButtonSize.forBar(context, style: style).metrics.tapInset > 0;
    return _build(
      context,
      stepperWidth: touch ? 40 : 28,
      verticalPadding: touch ? 18 : 12,
    );
  }

  Widget _build(
    BuildContext context, {
    required double stepperWidth,
    required double verticalPadding,
  }) => Stack(
    children: [
      CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => onStep(1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => onStep(-1),
        },
        child: TextField(
          key: fieldKey,
          controller: controller,
          autofocus: autofocus,
          style: textStyle,
          textAlign: TextAlign.center,
          keyboardType: keyboardType,
          textInputAction: TextInputAction.done,
          inputFormatters: inputFormatters,
          decoration: InputDecoration(
            labelText: label,
            contentPadding: EdgeInsetsDirectional.fromSTEB(
              12,
              verticalPadding,
              stepperWidth + _stepperInset + 4,
              verticalPadding,
            ),
            border: const OutlineInputBorder(),
            enabledBorder: isValid
                ? null
                : OutlineInputBorder(
                    borderSide: BorderSide(
                      color:
                          style.palette.error ??
                          Theme.of(context).colorScheme.error,
                    ),
                  ),
            isDense: true,
          ),
          onChanged: (_) => onChanged(),
          onSubmitted: (_) => onSubmitted(),
        ),
      ),
      PositionedDirectional(
        end: _stepperInset,
        top: _stepperInset,
        bottom: _stepperInset,
        width: stepperWidth,
        child: TextFieldTapRegion(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final delta in [1, -1])
                Expanded(
                  child: JsonEditorIconButton(
                    icon: delta > 0
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    tooltip: delta > 0 ? increaseLabel : decreaseLabel,
                    size: JsonEditorButtonSize.xxs,
                    style: style,
                    onPressed: () => onStep(delta),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
