import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/data/auth_providers.dart';
import '../../onboarding/domain/body_math.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../workout/data/workout_providers.dart';
import '../../workout/presentation/widgets/workout_cards.dart';
import '../data/profile_providers.dart';
import '../domain/profile_controller.dart';
import '../domain/user_profile.dart';
import 'edit_section_screen.dart';
import 'widgets/profile_widgets.dart';

final _whole = NumberFormat('#,##0');

/// Home (mockup 08): greeting with the profile picture, the
/// "Set up your PIN" card, the Fitness Profile card, Today's plan and
/// Workout Overview (2.6) and today's calories.
/// Meal and weekly calories cards come with 2.7 (no made-up numbers).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(profileControllerProvider);
    final workout = ref.read(workoutControllerProvider);
    Future<void> reload() async {
      await Future.wait([controller.refresh(), workout.refresh()]);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => reload());
    // Back in the app (maybe a new day): load again.
    _lifecycle = AppLifecycleListener(onResume: reload);
    // A profile save (e.g. new fitness level or days per week) changes the
    // workout plan too.
    _lastProfile = controller.profile;
    _profileListener = () {
      final p = controller.profile;
      if (p != null && _lastProfile != null && !identical(p, _lastProfile)) {
        workout.refresh();
      }
      if (p != null) _lastProfile = p;
    };
    _profileController = controller..addListener(_profileListener);
  }

  Object? _lastProfile;
  late final VoidCallback _profileListener;
  late final ProfileController _profileController;

  @override
  void dispose() {
    _profileController.removeListener(_profileListener);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(profileControllerProvider);
    final pin = ref.watch(pinLockProvider);
    final workout = ref.watch(workoutControllerProvider);

    return ListenableBuilder(
      listenable: Listenable.merge([controller, pin, workout]),
      builder: (context, _) {
        final p = controller.profile;
        return Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () =>
                  Future.wait([controller.refresh(), workout.refresh()]),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(controller: controller),
                    const SizedBox(height: 20),
                    if (!pin.hasPin) ...[
                      const _PinReminder(),
                      const SizedBox(height: 14),
                    ],
                    if (p == null)
                      _LoadState(controller: controller)
                    else if (!p.onboardingCompleted) ...[
                      const _FinishProfileCard(),
                    ] else ...[
                      _FitnessProfileCard(controller: controller, profile: p),
                      const SizedBox(height: 14),
                      // Mockup 08: Today's plan, then Workout Overview.
                      if (workout.program != null) ...[
                        TodayPlanCard(controller: workout),
                        const SizedBox(height: 14),
                        WorkoutOverviewCard(overview: workout.overview),
                        const SizedBox(height: 14),
                      ],
                      _CaloriesCard(controller: controller),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});
  final ProfileController controller;

  @override
  Widget build(BuildContext context) {
    final p = controller.profile;
    final name = p?.firstName.trim() ?? '';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GradientText(
                name.isEmpty ? 'Hey there!' : 'Hey, $name!',
                key: const Key('home-greeting'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Welcome Back',
                style: TextStyle(color: AppColors.textMuted, fontSize: 14),
              ),
            ],
          ),
        ),
        Semantics(
          button: true,
          label: 'Profile & Settings',
          child: InkWell(
            key: const Key('open-profile'),
            customBorder: const CircleBorder(),
            onTap: () => context.push(AppRoutes.profile),
            child: Avatar(
              photo: controller.photo,
              initials: p?.initials ?? '',
              size: 44,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadState extends StatelessWidget {
  const _LoadState({required this.controller});
  final ProfileController controller;

  @override
  Widget build(BuildContext context) {
    final error = controller.error;
    if (error == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            error,
            key: const Key('home-error'),
            style: const TextStyle(color: AppColors.error),
          ),
          const SizedBox(height: 12),
          SecondaryButton(label: 'Try Again', onPressed: controller.refresh),
        ],
      ),
    );
  }
}

/// Shown until the user sets a PIN (SPEC section 2: required, set later).
class _PinReminder extends StatelessWidget {
  const _PinReminder();

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      key: const Key('pin-reminder'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: AppColors.accent, size: 20),
              SizedBox(width: 8),
              Text(
                'Set up your PIN',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Protect your account with a 6-digit PIN. '
            'The app asks for it when you open it.',
            style: TextStyle(color: AppColors.textMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          GradientButton(
            label: 'Set Up PIN',
            onPressed: () => context.push(AppRoutes.pinCreate),
          ),
        ],
      ),
    );
  }
}

/// For an account without sign-up answers.
class _FinishProfileCard extends StatelessWidget {
  const _FinishProfileCard();

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      key: const Key('finish-profile'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Finish your fitness profile',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Answer a few questions about your body, activity and goal. '
            'Then we can work out your daily calories.',
            style: TextStyle(color: AppColors.textMuted, height: 1.4),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: 'Start',
            onPressed: () => context.push(AppRoutes.completeProfile),
          ),
        ],
      ),
    );
  }
}

/// Mockup "Fitness Profile Card": tap to edit Physical Characteristics.
class _FitnessProfileCard extends StatelessWidget {
  const _FitnessProfileCard({required this.controller, required this.profile});
  final ProfileController controller;
  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final bmi = p.bmi;
    final age = p.ageOn(PhDate.today());
    final lines = [
      if (p.heightCm != null) '${BodyMath.trim1(p.heightCm!)} cm',
      if (p.weightKg != null) '${BodyMath.trim1(p.weightKg!)} kg',
      if (bmi != null)
        '${bmi.toStringAsFixed(1)} • ${BodyMath.bmiCategory(bmi)}',
      if (p.daysPerWeek != null) '${p.daysPerWeek} Days / Week',
      if (p.equipment != null) p.equipmentLabel,
      if (age != null) '$age yrs old',
    ];
    return InfoCard(
      key: const Key('fitness-profile-card'),
      onTap: () => context.push(AppRoutes.profileEdit(ProfileSections.body)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fitness Profile',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final l in lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          l,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (p.fitnessLevel != null)
                LevelBadge(labelOf(FitnessLevels.all, p.fitnessLevel)),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('log-weight-button'),
              style: TextButton.styleFrom(
                backgroundColor: AppColors.buttonFill,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => showLogWeightSheet(context, controller),
              icon: const Icon(Icons.monitor_weight_outlined, size: 18),
              label: const Text('Log Weight'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's calories: eaten (food log, 2.7) out of the daily target from the
/// database (SPEC 6b formulas 2-5), and the macro targets.
class _CaloriesCard extends StatelessWidget {
  const _CaloriesCard({required this.controller});
  final ProfileController controller;

  @override
  Widget build(BuildContext context) {
    final t = controller.target;
    if (t == null) {
      return InfoCard(
        child: Text(
          controller.loading
              ? 'Working out your daily calories…'
              : 'Daily calories could not be worked out yet.',
          style: const TextStyle(color: AppColors.textMuted),
        ),
      );
    }
    final eaten = controller.eatenToday;
    final target = t.calories.roundToDouble();
    final fill = target <= 0 ? 0.0 : (eaten / target).clamp(0.0, 1.0);
    return InfoCard(
      key: const Key('calories-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Calories Today',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              LevelBadge(labelOf(Goals.all, t.goal)),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: fill,
                    strokeWidth: 11,
                    strokeCap: StrokeCap.round,
                    backgroundColor: AppColors.track,
                    color: AppColors.text,
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _whole.format(eaten.round()),
                          key: const Key('calories-eaten'),
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '/ ${_whole.format(target)} kcal',
                          key: const Key('calories-target'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Macro('Protein', t.proteinG),
              _Macro('Carbs', t.carbsG),
              _Macro('Fat', t.fatG),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Daily targets. Food logging comes in a later update.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textFaint, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.grams);
  final String label;
  final double grams;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '${_whole.format(grams.round())} g',
          key: Key('macro-$label'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    ),
  );
}
