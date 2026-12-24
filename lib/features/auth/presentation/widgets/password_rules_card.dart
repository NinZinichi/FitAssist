import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../domain/password_rules.dart';

/// Strength bars and the password checklist (mockup 02),
/// with SPEC's rule: only Strong (all 5 rules) can continue.
class PasswordRulesCard extends StatelessWidget {
  const PasswordRulesCard({super.key, required this.password});

  final String password;

  static const _red = Color(0xFFEF4444);
  static const _orange = Color(0xFFF97316);
  static const _green = Color(0xFF10B981);

  @override
  Widget build(BuildContext context) {
    final check = PasswordCheck(password);
    final strength = check.strength;
    // Green only when Strong, the only strength that can continue.
    final barColor = strength <= 1
        ? _red
        : check.isStrong
        ? _green
        : _orange;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Password Strength',
                  style: TextStyle(
                    color: GlowBackground.mutedOf(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                check.strengthLabel,
                key: const Key('strength-label'),
                style: TextStyle(
                  color: password.isEmpty
                      ? GlowBackground.mutedOf(context)
                      : barColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: i < strength
                          ? barColor
                          : GlowBackground.trackOf(context),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Your password must contain:',
            style: TextStyle(
              color: GlowBackground.mutedOf(context),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          _Rule('At least 8 characters', ok: check.longEnough),
          _Rule('Lower case letters (a-z)', ok: check.hasLower),
          _Rule('Upper case letters (A-Z)', ok: check.hasUpper),
          _Rule('Numbers (0-9)', ok: check.hasNumber),
          _Rule('Special characters (e.g. !@#\$%^&*)', ok: check.hasSpecial),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.text, {required this.ok});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.circle_outlined,
            size: 14,
            color: ok ? AppColors.success : GlowBackground.faintOf(context),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: ok ? AppColors.text : GlowBackground.mutedOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
