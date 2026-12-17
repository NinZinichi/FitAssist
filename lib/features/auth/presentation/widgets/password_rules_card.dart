import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/password_rules.dart';

/// Strength bars and the password checklist (mockup 02),
/// with SPEC's rules: 8+ characters and 3 of 4 kinds.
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
    final barColor = strength <= 1
        ? _red
        : strength == 2
        ? _orange
        : _green;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Password Strength',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                check.strengthLabel,
                key: const Key('strength-label'),
                style: TextStyle(
                  color: password.isEmpty ? AppColors.textMuted : barColor,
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
                      color: i < strength ? barColor : AppColors.track,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Your password must contain:',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          _Rule('At least 8 characters', ok: check.longEnough),
          _Rule('At least 3 of the following:', ok: check.hasThreeKinds),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Rule('Lower case letters (a-z)', ok: check.hasLower),
                _Rule('Upper case letters (A-Z)', ok: check.hasUpper),
                _Rule('Numbers (0-9)', ok: check.hasNumber),
                _Rule(
                  'Special characters (e.g. !@#\$%^&*)',
                  ok: check.hasSpecial,
                ),
              ],
            ),
          ),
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
            color: ok ? AppColors.success : AppColors.textFaint,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: ok ? AppColors.text : AppColors.textMuted,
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
