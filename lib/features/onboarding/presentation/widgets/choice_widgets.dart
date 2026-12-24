import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glow_background.dart';

/// Mockup card choice (activity level, fitness level, goal): title, optional
/// description and a round check on the right. Chosen = white outline + check.
class SelectCard extends StatelessWidget {
  const SelectCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.description,
  });

  final String title;
  final String? description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      // Chosen: white outline (Allen, 2026-12-24; was the blue fill).
      side: selected ? AppColors.pillOutline : BorderSide.none,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          gradient: GlowBackground.cardGradientOf(context),
          shape: shape,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (description != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            description!,
                            style: const TextStyle(
                              color: AppColors.glowTextMuted,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _CheckDot(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckDot extends StatelessWidget {
  const _CheckDot({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.accent : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.accent : AppColors.glowTextFaint,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 15, color: AppColors.midnight)
          : null,
    );
  }
}

/// Mockup pill button (Male/Female, equipment, days, chips).
/// Chosen = solid white with black text
/// (Allen, 2026-12-24; was a white outline). [enabled] false = grayed out, cannot be tapped.
class PillChoice extends StatelessWidget {
  const PillChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.height = 48,
    this.fontSize = 14,
    this.trailing,
    this.sidePadding = 14,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;
  final double height;
  final double fontSize;
  final Widget? trailing;

  /// Space left and right of the label (smaller for 4 pills in a row).
  final double sidePadding;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    return Semantics(
      selected: selected,
      enabled: enabled,
      button: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.3,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? AppColors.text : null,
            gradient: selected ? null : GlowBackground.cardGradientOf(context),
            shape: shape,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: sidePadding),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected
                                ? AppColors.background
                                : enabled
                                ? AppColors.text
                                : AppColors.glowTextFaint,
                            fontSize: fontSize,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: 6),
                        trailing!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row with a black-and-white checkbox (pain areas). [enabled] false =
/// grayed out, cannot be tapped (when "None" is picked).
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.3,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Checkbox(
                value: checked,
                onChanged: enabled ? (_) => onTap() : null,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: enabled ? AppColors.text : AppColors.glowTextFaint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small mint section label (mockup "Workout Environment").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.accent,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

/// Dark panel, no outline (mockup "card-gradient" box).
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: GlowBackground.cardGradientOf(context),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: child,
    );
  }
}

/// The faint line above Next that says what is still missing.
class MissingHint extends StatelessWidget {
  const MissingHint(this.text, {super.key});
  final String? text;

  @override
  Widget build(BuildContext context) {
    if (text == null) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text!,
        key: const Key('missing-hint'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.glowTextMuted, fontSize: 12.5),
      ),
    );
  }
}
