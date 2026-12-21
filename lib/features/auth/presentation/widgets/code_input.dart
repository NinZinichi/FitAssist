import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Six boxes for the 6-digit email code. One hidden text box underneath
/// takes the typing (and pasting, and the phone's code suggestion).
class CodeInput extends StatefulWidget {
  const CodeInput({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.hasError = false,
    this.obscure = false,
    this.enabled = true,
  });

  final TextEditingController controller;

  /// Called when the 6th digit is typed.
  final ValueChanged<String> onCompleted;
  final bool hasError;

  /// Shows dots instead of the digits (the Web Admin's PIN).
  final bool obscure;

  /// False: grayed out, no typing (a wrong-PIN wait).
  final bool enabled;

  static const length = 6;

  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void didUpdateWidget(CodeInput old) {
    super.didUpdateWidget(old);
    // After a wait: ready to type again without a click.
    if (widget.enabled && !old.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          Opacity(
            opacity: widget.enabled ? 1 : 0.35,
            child: Row(
              children: [
                for (var i = 0; i < CodeInput.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _box(i, text)),
                ],
              ],
            ),
          ),
          // The real text box: invisible, covers the boxes so a tap opens
          // the keyboard.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                key: const Key('code-field'),
                controller: widget.controller,
                focusNode: _focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                enabled: widget.enabled,
                obscureText: widget.obscure,
                // A click beside the PIN boxes keeps the keyboard on them.
                onTapOutside: widget.obscure ? (_) {} : null,
                autofillHints: widget.obscure
                    ? null
                    : const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(CodeInput.length),
                ],
                showCursor: false,
                enableInteractiveSelection: false,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  counterText: '',
                ),
                onChanged: (v) {
                  if (v.length == CodeInput.length) widget.onCompleted(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(int i, String text) {
    final filled = i < text.length;
    final current = _focus.hasFocus && i == text.length.clamp(0, 5);
    final color = widget.hasError
        ? AppColors.errorLine
        : current
        ? AppColors.accent
        : AppColors.border;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: current ? 1.8 : 1.2),
      ),
      child: Text(
        !filled
            ? ''
            : widget.obscure
            ? '\u2022'
            : text[i],
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
      ),
    );
  }
}
