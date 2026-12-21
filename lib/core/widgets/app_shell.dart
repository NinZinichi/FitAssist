import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/coach/data/coach_providers.dart';
import '../theme/app_colors.dart';

/// The bottom tab bar (mockup): Home, Workout, Meals, Coach, Reports.
/// The chosen tab is a white pill with a black icon. The phone's Back key
/// on another tab goes to Home first. The coach is told when its tab (or the
/// app while on it) is left and when the user is back: after 5 minutes it
/// starts a new chat (SPEC section 8).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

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
  }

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
              height: 68,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    _TabButton(
                      icon: shell.currentIndex == i ? tabs[i].$2 : tabs[i].$1,
                      label: tabs[i].$3,
                      selected: shell.currentIndex == i,
                      onTap: () =>
                          goTo(i, initialLocation: i == shell.currentIndex),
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

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? AppColors.text : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('tab-${label.toLowerCase()}'),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.symmetric(
                horizontal: selected ? 22 : 12,
                vertical: 11,
              ),
              child: Icon(
                icon,
                size: 22,
                color: selected ? AppColors.background : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
