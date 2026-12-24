import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glow_background.dart';

/// Mockup text field: a small mint label above a rounded box.
/// Set [obscure] for passwords: an eye button shows or hides the text.
class LabeledField extends StatefulWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.optional = false,
    this.hint,
    this.error,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.inputFormatters,
    this.obscure = false,
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
    this.textCapitalization = TextCapitalization.none,
    this.helper,
    this.minLines,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final bool optional;
  final String? hint;

  /// Red text under the box; null for none.
  final String? error;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscure;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Key on the text box itself (for tests).
  final Key? fieldKey;
  final TextCapitalization textCapitalization;

  /// Small gray text under the box while there is no [error].
  final String? helper;

  /// For a tall box: how many lines it shows at least and at most.
  final int? minLines;
  final int? maxLines;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<LabeledField> {
  late bool _hidden = widget.obscure;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: widget.label,
            children: [
              if (widget.optional)
                TextSpan(
                  text: ' (Optional)',
                  style: TextStyle(
                    color: GlowBackground.mutedOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          key: widget.fieldKey,
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          inputFormatters: widget.inputFormatters,
          obscureText: _hidden,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          enableSuggestions: !widget.obscure,
          autocorrect: !widget.obscure,
          textCapitalization: widget.textCapitalization,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: widget.hint,
            helperText: widget.helper,
            errorText: widget.error,
            errorMaxLines: 3,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            suffixIcon: widget.obscure
                ? IconButton(
                    tooltip: _hidden ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: GlowBackground.mutedOf(context),
                      size: 20,
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
