import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/domain/auth_repository.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/library_providers.dart';
import '../domain/exercise_library.dart';

/// Workout Library: one card per body part (Allen, 2026-12-22).
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kept while the library is open, also under a list.
    ref.watch(libraryPicturesProvider);
    return GlowScaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: BackPill(onPressed: () => context.pop()),
            ),
            const SizedBox(height: 16),
            const Text(
              'Workout Library',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            LibraryLoader(
              builder: (library) => Column(
                children: [
                  _GroupCard(LibraryGroup.all, library),
                  for (var i = 1; i < LibraryGroup.values.length; i += 2)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: _GroupCard(LibraryGroup.values[i], library),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _GroupCard(
                              LibraryGroup.values[i + 1],
                              library,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard(this.group, this.library);
  final LibraryGroup group;
  final ExerciseLibrary library;

  @override
  Widget build(BuildContext context) {
    final n = library.of(group).length;
    return InfoCard(
      key: Key('group-${group.name}'),
      onTap: () => context.push(AppRoutes.workoutLibraryGroup(group.name)),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              group.label,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              exercisesText(n),
              style: const TextStyle(
                color: AppColors.glowTextMuted,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "1 exercise", "1,338 exercises".
String exercisesText(int n) {
  final t = '$n'.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return n == 1 ? '1 exercise' : '$t exercises';
}

/// The library when it is loaded; else a circle, or what went wrong.
class LibraryLoader extends ConsumerWidget {
  const LibraryLoader({super.key, required this.builder});
  final Widget Function(ExerciseLibrary library) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(exerciseLibraryProvider);
    if (library.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final error = library.error;
    if (error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            error is AuthFailure ? error.message : AuthMessages.somethingWrong,
            key: const Key('library-error'),
            style: const TextStyle(color: AppColors.error),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            key: const Key('library-again'),
            label: 'Try Again',
            onPressed: () => ref.invalidate(exerciseLibraryProvider),
          ),
        ],
      );
    }
    return builder(library.requireValue);
  }
}
