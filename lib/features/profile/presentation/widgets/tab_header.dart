import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/profile_providers.dart';
import 'profile_widgets.dart';

/// The profile picture (or initials) at the top right of the five main tabs
/// (all tabs since 2026-12-24, Allen; before only Home). Opens Profile &
/// Settings.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  static const size = 44.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(profileControllerProvider);
    return Semantics(
      button: true,
      label: 'Profile & Settings',
      child: InkWell(
        key: const Key('open-profile'),
        customBorder: const CircleBorder(),
        onTap: () => context.push(AppRoutes.profile),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Avatar(
            photo: controller.photo,
            initials: controller.profile?.initials ?? '',
            size: size,
          ),
        ),
      ),
    );
  }
}

/// Top of the Workout, Meals, Coach and Reports tabs: icon, title, an
/// optional gray line, and the profile picture at the same spot as on Home.
class TabHeader extends StatelessWidget {
  const TabHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.subtitleKey,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Key? subtitleKey;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ],
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                key: subtitleKey,
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(width: 12),
      // Home centers it beside two lines of text; this matches that height.
      const Padding(padding: EdgeInsets.only(top: 9), child: ProfileButton()),
    ],
  );
}
