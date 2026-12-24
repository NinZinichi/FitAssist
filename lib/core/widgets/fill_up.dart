import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Which tab of the bottom bar is open (set by AppShell).
final openTabProvider = Provider<ValueNotifier<int>>((ref) {
  final tab = ValueNotifier(0);
  ref.onDispose(tab.dispose);
  return tab;
});

/// Fills its bars from 0 to their real value each time the user switches to
/// [tab] (Allen, 2026-12-24; Meals: calorie bar, macros and chart). Not after
/// coming back from another page, and at once when the phone's animations
/// are off. [builder] gets how full the bars are, 0 to 1.
class FillUp extends ConsumerStatefulWidget {
  const FillUp({
    super.key,
    required this.tab,
    required this.ready,
    required this.builder,
  });

  final int tab;

  /// False while the data still loads: the bars wait for it at 0.
  final bool ready;
  final Widget Function(BuildContext context, double fill) builder;

  static const time = Duration(milliseconds: 1200);

  @override
  ConsumerState<FillUp> createState() => _FillUpState();
}

class _FillUpState extends ConsumerState<FillUp>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(vsync: this, duration: FillUp.time);
  late final _curve = CurvedAnimation(
    parent: _fill,
    curve: Curves.easeInOutCubic,
  );
  late final ValueNotifier<int> _open = ref.read(openTabProvider);

  @override
  void initState() {
    super.initState();
    _open.addListener(_tabChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _play();
  }

  @override
  void didUpdateWidget(FillUp old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _play();
  }

  @override
  void dispose() {
    _open.removeListener(_tabChanged);
    _curve.dispose();
    _fill.dispose();
    super.dispose();
  }

  void _tabChanged() {
    // Emptied when the user leaves, so nothing jumps on the next visit.
    if (_open.value != widget.tab) {
      _fill.value = 0;
    } else {
      _play();
    }
  }

  /// Does nothing when the bars are already full.
  void _play() {
    if (!widget.ready || _open.value != widget.tab) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _fill.value = 1;
    } else if (!_fill.isAnimating) {
      _fill.forward();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    builder: (context, _) => widget.builder(context, _curve.value),
  );
}
