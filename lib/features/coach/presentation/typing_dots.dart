import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Three dots that bounce one after the other while the coach answers
/// (Allen, 2026-12-24; before, the word "Typing…"). They stand still when
/// the phone's animations are off.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  static const _size = 8.0;
  static const _jump = 6.0;

  late final _round = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _round
        ..stop()
        ..value = 0;
    } else if (!_round.isAnimating) {
      _round.repeat();
    }
  }

  @override
  void dispose() {
    _round.dispose();
    super.dispose();
  }

  /// 0 = down, 1 = top. Each dot starts a little after the one before it,
  /// jumps during the first half of its round and rests in the other half.
  double _height(int dot) {
    final t = (_round.value - dot * 0.15) % 1.0;
    return t < 0.5 ? math.sin(t * 2 * math.pi) : 0;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'The coach is typing',
    child: SizedBox(
      height: 20,
      child: AnimatedBuilder(
        animation: _round,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
                child: Transform.translate(
                  offset: Offset(0, _jump / 2 - _jump * _height(i)),
                  child: DecoratedBox(
                    key: Key('typing-dot-$i'),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(
                        AppColors.glowTextFaint,
                        AppColors.text,
                        _height(i),
                      ),
                    ),
                    child: const SizedBox.square(dimension: _size),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
