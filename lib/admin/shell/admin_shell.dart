import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gradient_text.dart';
import '../../features/auth/data/auth_providers.dart';
import '../admin_router.dart';

/// Around every admin page (mockup): the top bar and the slide-out menu.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.current, required this.child});

  final AdminPage current;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authRepositoryProvider);
    // The email changes on Admin Profile.
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => _page(auth.currentEmail ?? ''),
    );
  }

  Widget _page(String email) {
    return Scaffold(
      drawer: _Menu(current: current, email: email),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(email: email),
            const Divider(height: 1),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Menu',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF1C1A26),
              foregroundColor: AppColors.text,
            ),
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GradientText(
                  'FitAssist Web Admin',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                Text(
                  email,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          IconButton(
            tooltip: 'Admin Profile',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.text,
              foregroundColor: AppColors.background,
            ),
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.go(AdminPage.profile.route),
          ),
        ],
      ),
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.current, required this.email});

  final AdminPage current;
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Drawer(
      width: 288,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const GradientText(
                          'FitAssist Admin',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          email,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close menu',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Scaffold.of(context).closeDrawer(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final page in AdminPage.values)
                    _MenuItem(
                      key: Key('menu-${page.name}'),
                      label: page.title,
                      icon: page.icon,
                      selected: page == current,
                      onTap: () {
                        Scaffold.of(context).closeDrawer();
                        context.go(page.route);
                      },
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _MenuItem(
                key: const Key('menu-log-out'),
                label: 'Log Out',
                icon: Icons.logout_rounded,
                color: AppColors.error,
                onTap: () => ref.read(authRepositoryProvider).signOut(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.color = AppColors.text,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Ink(
          decoration: BoxDecoration(
            gradient: selected
                ? AppColors.buttonGradient
                : AppColors.cardGradient,
            borderRadius: radius,
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
