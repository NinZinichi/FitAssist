import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/coach/data/coach_providers.dart';
import '../theme/app_colors.dart';
import 'fill_up.dart';
import 'sliding_pill.dart';

/// The bottom tab bar (mockup): Home, Workout, Meals, Coach, Reports.
/// The chosen tab is a white pill with a black icon; the pill slides there. It sits
/// higher than the others, with a soft glow (Allen, 2026-12-24). The phone's Back key
/// on another tab goes to Home first. The coach is told when its tab (or the
/// app while on it) is left and when the user is back: after 5 minutes it
/// starts a new chat (SPEC section 8).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const mealsTab = 2;
  static const coachTab = 3;

  static const tabs = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.fitness_center_outlined, Icons.fitness_center, 'Workout'),
    (Icons.restaurant_outlined, Icons.restaurant, 'Meals'),
    (Icons.smart_toy_outlined, Icons.smart_toy, 'Coach'),
    (Icons.bar_chart_outlined, Icons.bar_chart, 'Reports'),
  ];

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  StatefulNavigationShell get shell => widget.shell;
  static const tabs = AppShell.tabs;

  bool get _onCoach => shell.currentIndex == AppShell.coachTab;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tellTab();
  }

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    _tellTab();
  }

  /// After this frame: the bars that fill up may not change during a build.
  void _tellTab() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) ref.read(openTabProvider).value = shell.currentIndex;
  });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_onCoach) return;
    if (state == AppLifecycleState.paused) {
      ref.read(coachControllerProvider).left();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(coachControllerProvider).cameBack();
    }
  }

  void goTo(int i, {bool initialLocation = false}) {
    if (_onCoach && i != AppShell.coachTab) {
      ref.read(coachControllerProvider).left();
    } else if (i == AppShell.coachTab) {
      ref.read(coachControllerProvider).cameBack();
    }
    shell.goBranch(i, initialLocation: initialLocation);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goTo(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: DecoratedBox(
          // No line on top (no thin outlines, Allen's rule).
          decoration: const BoxDecoration(color: AppColors.background),
          child: SafeArea(
            top: false,
            child: SizedBox(
              // Room above the raised tab, so its glow is not cut by the page.
              height: 76,
              // Keeps the first and last tab away from the screen edges.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -_TabButton.lift,
                      bottom: _TabButton.lift,
                      child: SlidingPill(
                        index: shell.currentIndex,
                        count: tabs.length,
                        width: _TabButton.width,
                        height: _TabButton.height,
                        shadows: const [
                          BoxShadow(
                            color: Color(0x59FFFFFF),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            Expanded(
                              child: Center(
                                child: _TabButton(
                                  icon: tabs[i].$1,
                                  selectedIcon: tabs[i].$2,
                                  label: tabs[i].$3,
                                  selected: shell.currentIndex == i,
                                  onTap: () => goTo(
                                    i,
                                    initialLocation: i == shell.currentIndex,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  static const width = 66.0;
  static const height = 44.0;

  /// How much higher the chosen tab sits.
  static const lift = 6.0;

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = SlidingPill.durationOf(context);
    return AnimatedSlide(
      offset: Offset(0, selected ? -lift / height : 0),
      duration: duration,
      curve: SlidingPill.curve,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              // No tap flash: it would show a second pill before the white one arrives.
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              key: Key('tab-${label.toLowerCase()}'),
              onTap: onTap,
              child: SizedBox(
                width: width,
                height: height,
                // The icon changes while the pill arrives or leaves.
                child: AnimatedSwitcher(
                  duration: duration,
                  child: Icon(
                    selected ? selectedIcon : icon,
                    key: ValueKey(selected),
                    size: 22,
                    color: selected
                        ? AppColors.background
                        : AppColors.textMuted,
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
