import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../domain/pin_rules.dart';

/// The PIN box (mockup 02C / 07B): a label, "n / 6", and six dots,
/// white for typed digits. The digits themselves are never shown.
class PinField extends StatelessWidget {
  const PinField({
    super.key,
    required this.label,
    required this.length,
    this.status,
    this.statusColor,
    this.active = true,
    this.hasError = false,
    this.onTap,
  });

  final String label;
  final int length;

  /// Shown on the right instead of "n / 6" (e.g. "PINs match").
  final String? status;
  final Color? statusColor;
  final bool active;
  final bool hasError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final line = hasError
        ? AppColors.errorLine
        : active
        ? AppColors.accent
        : const Color(0xFF404040);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                status ?? '$length / ${PinRules.length}',
                style: TextStyle(
                  color: statusColor ?? AppColors.glowTextMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line, width: 1.5),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < PinRules.length; i++)
                  Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < length
                          ? AppColors.text
                          : const Color(0xFF404040),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Round number keys (mockup 02C): 1-9, Clear, 0, delete.
/// Grayed out and not tappable when [enabled] is false (during a wait).
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    this.enabled = true,
    this.keySize = 74,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final bool enabled;
  final double keySize;

  @override
  Widget build(BuildContext context) {
    Widget digit(String d) => _Key(
      key: Key('pin-key-$d'),
      size: keySize,
      enabled: enabled,
      onTap: () => onDigit(d),
      child: Text(
        d,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
    );

    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: Column(
        children: [
          for (final row in rows) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [for (final d in row) _gap(digit(d))],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _gap(
                _Key(
                  key: const Key('pin-key-clear'),
                  size: keySize,
                  plain: true,
                  enabled: enabled,
                  onTap: onClear,
                  child: const Text(
                    'CLEAR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: AppColors.glowTextMuted,
                    ),
                  ),
                ),
              ),
              _gap(digit('0')),
              _gap(
                _Key(
                  key: const Key('pin-key-delete'),
                  size: keySize,
                  plain: true,
                  enabled: enabled,
                  onTap: onDelete,
                  semanticLabel: 'Delete digit',
                  child: const Icon(
                    Icons.backspace_outlined,
                    size: 20,
                    color: Color(0xFFD4D4D4),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: child);
}

class _Key extends StatelessWidget {
  const _Key({
    super.key,
    required this.size,
    required this.child,
    required this.onTap,
    required this.enabled,
    this.plain = false,
    this.semanticLabel,
  });

  final double size;
  final Widget child;
  final VoidCallback onTap;
  final bool enabled;

  /// Clear and delete: black instead of the card fade.
  final bool plain;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: plain ? AppColors.background : null,
            gradient: plain ? null : GlowBackground.cardGradientOf(context),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? onTap : null,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
