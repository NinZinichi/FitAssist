import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/coach/data/coach_providers.dart';
import '../theme/app_colors.dart';

/// The bottom tab bar (mockup): Home, Workout, Meals, Coach, Reports.
/// The chosen tab is a white pill with a black icon. The phone's Back key
/// on another tab goes to Home first. Leaving the Coach tab clears its chat
/// (no chat history, SPEC section 8).
class AppShell extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    void goTo(int i, {bool initialLocation = false}) {
      if (shell.currentIndex == coachTab && i != coachTab) {
        ref.read(coachControllerProvider).clear();
      }
      shell.goBranch(i, initialLocation: initialLocation);
    }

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
