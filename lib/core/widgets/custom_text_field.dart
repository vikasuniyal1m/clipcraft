// Themed text field with label, optional error text, and obscure support.
//
// Intended for forms (including passwords) without hardcoding colors.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A styled [TextFormField] driven by [ThemeData.inputDecorationTheme].
///
/// Supports a floating [label], validation [errorText], and [obscureText]
/// for password-style inputs.
class CustomTextField extends StatelessWidget {
  /// Creates a themed text field.
  ///
  /// [label] — Floating label shown above the input.
  /// [controller] — Optional text editing controller.
  /// [errorText] — When non-null/non-empty, shows error styling and message.
  /// [obscureText] — Hides input characters (e.g. passwords).
  /// [onChanged] — Called when the text changes.
  /// [keyboardType] — Optional keyboard configuration.
  /// [textInputAction] — Optional IME action button.
  /// [validator] — Optional form validator.
  /// [enabled] — Whether the field accepts input.
  /// [maxLines] — Max lines; forced to `1` when [obscureText] is `true`.
  /// [prefixIcon] — Optional leading icon.
  /// [suffixIcon] — Optional trailing icon (e.g. show/hide password).
  /// [inputFormatters] — Optional input formatters.
  /// [autofillHints] — Optional autofill hints.
  const CustomTextField({
    super.key,
    required this.label,
    this.controller,
    this.errorText,
    this.obscureText = false,
    this.onChanged,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.enabled = true,
    this.maxLines = 1,
    this.prefixIcon,
    this.suffixIcon,
    this.inputFormatters,
    this.autofillHints,
  });

  /// Floating label for the field.
  final String label;

  /// Optional controller for reading/writing the field value.
  final TextEditingController? controller;

  /// Error message shown below the field; also drives error border styling.
  final String? errorText;

  /// When `true`, masks the input (password fields).
  final bool obscureText;

  /// Called whenever the text value changes.
  final ValueChanged<String>? onChanged;

  /// Keyboard type for the soft keyboard.
  final TextInputType? keyboardType;

  /// Action button on the soft keyboard.
  final TextInputAction? textInputAction;

  /// Optional form-field validator.
  final FormFieldValidator<String>? validator;

  /// Whether the field is interactive.
  final bool enabled;

  /// Maximum number of lines (ignored / forced to 1 when obscuring).
  final int maxLines;

  /// Optional widget shown before the input.
  final Widget? prefixIcon;

  /// Optional widget shown after the input.
  final Widget? suffixIcon;

  /// Optional input formatters.
  final List<TextInputFormatter>? inputFormatters;

  /// Optional autofill hints.
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      onChanged: onChanged,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: validator,
      enabled: enabled,
      maxLines: obscureText ? 1 : maxLines,
      inputFormatters: inputFormatters,
      autofillHints: autofillHints,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
    );
  }
}
