import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Black screen background with a soft blue glow from the top left (Allen,
/// 2026-12-24). It stays still while the page scrolls. Cards inside it are
/// slightly see-through ([cardGradientOf]), so the glow shows through them.
/// Every phone screen has it, through GlowScaffold.
class GlowBackground extends StatelessWidget {
  const GlowBackground({
    super.key,
    required this.child,
    this.cardOutlines = false,
  });

  final Widget child;

  /// Cards get a thin outline (the five main tabs; see CardOutline).
  final bool cardOutlines;

  static bool cardOutlinesOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlowScope>()?.cardOutlines ??
      false;

  static bool _on(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlowScope>() != null;

  // Colors for widgets used both on the glow and on plain black screens.

  /// The card fill: see-through on a glow, solid elsewhere.
  static Gradient cardGradientOf(BuildContext context) =>
      _on(context) ? AppColors.glassCardGradient : AppColors.cardGradient;

  static Color mutedOf(BuildContext context) =>
      _on(context) ? AppColors.glowTextMuted : AppColors.textMuted;

  static Color faintOf(BuildContext context) =>
      _on(context) ? AppColors.glowTextFaint : AppColors.textFaint;

  static Color trackOf(BuildContext context) =>
      _on(context) ? AppColors.glowTrack : AppColors.track;

  static Color gridLineOf(BuildContext context) =>
      _on(context) ? AppColors.glowGridLine : const Color(0xFF171717);

  @override
  Widget build(BuildContext context) => _GlowScope(
    cardOutlines: cardOutlines,
    child: Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: AppColors.background)),
        // As tall as the phone, so the glow is the same on every screen and
        // does not move when the keyboard opens.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.sizeOf(context).height,
          child: const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.glowGradient),
          ),
        ),
        Positioned.fill(child: child),
      ],
    ),
  );
}

/// Only the lighter glow colors, without the background: for menus and panels.
class GlowColors extends StatelessWidget {
  const GlowColors({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _GlowScope(cardOutlines: false, child: child);
}

class _GlowScope extends InheritedWidget {
  const _GlowScope({required this.cardOutlines, required super.child});

  final bool cardOutlines;

  @override
  bool updateShouldNotify(_GlowScope oldWidget) =>
      oldWidget.cardOutlines != cardOutlines;
}
