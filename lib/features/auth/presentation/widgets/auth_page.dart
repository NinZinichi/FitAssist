import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/back_pill.dart';
import '../../../../core/widgets/gradient_text.dart';

/// Page frame shared by the sign-in screens (mockup 02 / 02B):
/// Back pill, optional "Step X of 7", fading title, then the form.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.children,
    this.onBack,
    this.stepLabel,
    this.belowTitle,
    this.subtitle,
    this.bottom,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;
  final String? stepLabel;

  /// Shown between the top row and the title (e.g. step bars).
  final Widget? belowTitle;
  final String? subtitle;

  /// Kept at the bottom of the screen (e.g. the Next button), so it stays
  /// in the same place on every step. When the page is longer than the
  /// screen it simply follows the content.
  final List<Widget>? bottom;

  @override
  Widget build(BuildContext context) {
    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onBack != null || stepLabel != null)
          Row(
            children: [
              if (onBack != null) BackPill(onPressed: onBack!),
              const Spacer(),
              if (stepLabel != null)
                Text(
                  stepLabel!,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        if (belowTitle != null) ...[const SizedBox(height: 14), belowTitle!],
        const SizedBox(height: 18),
        GradientText(
          title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 20),
        ...children,
      ],
    );
    final b = bottom;
    return Scaffold(
      body: SafeArea(
        child: b == null
            ? SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: top,
              )
            // At least one screen tall: the form at the top, the bottom part
            // pushed to the bottom edge (or right after a long form).
            : LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (box.maxHeight - 40).clamp(0, double.infinity),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        top,
                        Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: b,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Red box for a problem from the server (e.g. "Wrong email or password").
class FormMessage extends StatelessWidget {
  const FormMessage(this.text, {super.key, this.isError = true});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.error : AppColors.success;
    return Container(
      key: const Key('form-message'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
