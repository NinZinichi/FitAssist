import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glow_background.dart';

/// The thin, faint line around the cards of the five main tabs (Allen,
/// 2026-12-24): clearest at the top, almost gone at the bottom. It is drawn
/// over the card, so the card's size and look stay the same. Elsewhere
/// (GlowScaffold without cardOutlines) it draws nothing.
class CardOutline extends StatelessWidget {
  const CardOutline({super.key, required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: GlowBackground.cardOutlinesOf(context)
        ? _OutlinePainter(radius)
        : null,
    child: child,
  );
}

class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 1.0;
    final rect = (Offset.zero & size).deflate(width / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = AppColors.cardOutlineGradient.createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => old.radius != radius;
}
