import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// The light on Home's Today's plan card (Allen, 2026-12-24): a soft glare
/// crosses the card behind the text, left to right, then right to left 4
/// seconds later, and so on. Each time a glowing blue light also runs once
/// around the edge.
///
/// To save battery nothing is drawn between two sweeps (only a timer waits),
/// the card's text is never redrawn, and it stops when [active] is false, on
/// another tab or page, when the app is not in front, when the card is
/// scrolled away and when the phone's animations are off.
class PlanShine extends StatefulWidget {
  const PlanShine({
    super.key,
    required this.active,
    required this.radius,
    required this.child,
  });

  final bool active;
  final double radius;
  final Widget child;

  /// From the start of one sweep to the start of the next.
  static const every = Duration(seconds: 4);
  static const sweep = Duration(milliseconds: 1300);

  @override
  State<PlanShine> createState() => _PlanShineState();
}

class _PlanShineState extends State<PlanShine>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _move = AnimationController(
    vsync: this,
    duration: PlanShine.sweep,
  );
  Timer? _timer;
  bool _toLeft = false;
  bool _inFront = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(PlanShine old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inFront = state == AppLifecycleState.resumed;
    _update();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _move.dispose();
    super.dispose();
  }

  void _update() {
    final run =
        widget.active &&
        _inFront &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!run) {
      _timer?.cancel();
      _timer = null;
      _move.value = 0;
    } else {
      _timer ??= Timer(const Duration(seconds: 1), _start);
    }
  }

  void _start() {
    _timer = Timer(PlanShine.every, _start);
    if (!_onScreen()) return;
    _move.forward(from: 0).whenComplete(() => _toLeft = !_toLeft);
  }

  bool _onScreen() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return top + box.size.height > 0 && top < MediaQuery.sizeOf(context).height;
  }

  /// Where the light is: 0 = left of the card, 1 = right of it. Null = resting.
  double? _place() {
    if (_move.value == 0 || _move.value == 1) return null;
    final t = Curves.easeInOut.transform(_move.value);
    return _toLeft ? 1 - t : t;
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            key: const Key('plan-glare'),
            painter: _GlarePainter(_move, _place, widget.radius),
          ),
        ),
      ),
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: _EdgePainter(_move, widget.radius)),
          ),
        ),
      ),
    ],
  );
}

/// A band of [color] that fades out on both sides, [half] wide each way.
Shader _band(Size size, double place, double half, double tilt, Color color) {
  final direction = Offset(math.cos(tilt), math.sin(tilt));
  // Starts and ends fully outside the card, also with the tilt.
  final reach = half + size.height / 2 * math.tan(tilt) + 2;
  final middle = Offset(
    -reach + (size.width + 2 * reach) * place,
    size.height / 2,
  );
  return ui.Gradient.linear(
    middle - direction * half,
    middle + direction * half,
    [color.withValues(alpha: 0), color, color.withValues(alpha: 0)],
    [0, 0.5, 1],
  );
}

class _GlarePainter extends CustomPainter {
  _GlarePainter(Listenable move, this.place, this.radius)
    : super(repaint: move);

  final double? Function() place;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final at = place();
    if (at == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      Paint()..shader = _band(size, at, 60, 0.35, AppColors.planGlare),
    );
  }

  @override
  bool shouldRepaint(_GlarePainter old) => old.radius != radius;
}

/// The blue light that runs once around the edge, with a fading tail. The glow
/// is made of wider, fainter lines: much lighter for the phone than a blur.
class _EdgePainter extends CustomPainter {
  _EdgePainter(this.move, this.radius) : super(repaint: move);

  final Animation<double> move;
  final double radius;

  /// How much of the edge the light covers, and in how many steps it fades.
  static const _tail = 0.36;
  static const _steps = 40;

  /// A little more than one round, so it fades out past where it began.
  static const _rounds = 1.15;

  /// Line width and strength, from the glow to the bright middle.
  static const _lines = [
    (20.0, 0.07),
    (14.0, 0.1),
    (9.0, 0.16),
    (5.0, 0.35),
    (2.0, 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (move.value == 0 || move.value == 1) return;
    final edge = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(radius - 1),
        ),
      );
    final metric = edge.computeMetrics().first;
    final t = move.value;
    final head = Curves.easeInOut.transform(t) * _rounds;
    // Fades in at the start and out at the end.
    final shown = (math.min(t, 1 - t) / 0.18).clamp(0.0, 1.0);
    const step = _tail / _steps;
    for (var i = 0; i < _steps; i++) {
      final from = (head - _tail + i * step) % 1.0;
      final part = metric.extractPath(
        from * metric.length,
        (from + step) * metric.length,
      );
      if (from + step > 1) {
        part.addPath(
          metric.extractPath(0, (from + step - 1) * metric.length),
          Offset.zero,
        );
      }
      // A long fading tail and a short soft front.
      final along = (i + 0.5) / _steps;
      final strength =
          shown *
          (along < 0.8
              ? math.pow(along / 0.8, 1.6).toDouble()
              : math.cos((along - 0.8) / 0.2 * math.pi / 2));
      for (final (width, alpha) in _lines) {
        canvas.drawPath(
          part,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = AppColors.planEdge.withValues(alpha: alpha * strength),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.radius != radius;
}
