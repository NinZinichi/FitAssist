import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin/admin_app.dart';
import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/supabase/supabase_setup.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_providers.dart';
import 'features/auth/data/pin_device.dart';
import 'features/auth/data/supabase_auth_repository.dart';
import 'features/auth/domain/pin_lock.dart';
import 'features/nutrition/data/nutrition_providers.dart';
import 'features/nutrition/data/supabase_nutrition_repository.dart';
import 'features/nutrition/domain/nutrition_controller.dart';
import 'features/onboarding/data/onboarding_providers.dart';
import 'features/onboarding/data/supabase_onboarding_repository.dart';
import 'features/onboarding/domain/sign_up_flow.dart';
import 'features/profile/data/profile_providers.dart';
import 'features/profile/data/supabase_profile_repository.dart';
import 'features/profile/domain/profile_controller.dart';
import 'features/profile/presentation/widgets/home_skeleton.dart';
import 'features/workout/data/supabase_workout_repository.dart';
import 'features/workout/data/workout_device.dart';
import 'features/workout/data/workout_providers.dart';
import 'features/workout/domain/workout_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.isComplete) {
    runApp(const MissingConfigApp());
    return;
  }

  await initSupabase();

  // The browser gets the Web Admin; nothing below (the phone app) starts.
  if (kIsWeb) {
    startAdmin(Supabase.instance.client);
    return;
  }

  final auth = SupabaseAuthRepository(Supabase.instance.client);
  // Someone is signed in: gray shapes instead of a black screen while the
  // account is checked (5 seconds at most; Allen, 2026-12-24).
  if (auth.isSignedIn) runApp(const StartingApp());
  await auth.checkSavedSignIn();

  final pin = PinLock(
    store: SecurePinStore(),
    clock: AndroidDeviceClock(),
    auth: auth,
  );
  await pin.load();

  // Sign-up answers left on the phone (the app was closed during sign-up).
  final onboarding = SupabaseOnboardingRepository(Supabase.instance.client);
  final signUp = SignUpFlow(
    store: SecureDraftStore(),
    auth: auth,
    repo: onboarding,
  );
  await signUp.load();

  // Home and Profile & Settings (2.5).
  final profile = ProfileController(
    repo: SupabaseProfileRepository(Supabase.instance.client, onboarding),
    auth: auth,
  );

  // Workouts (2.6).
  final workout = WorkoutController(
    repo: SupabaseWorkoutRepository(Supabase.instance.client),
    auth: auth,
    store: SecureWorkoutSessionStore(),
    device: PhoneWorkoutDevice(),
  );

  // Meals (2.7).
  final nutrition = NutritionController(
    repo: SupabaseNutritionRepository(Supabase.instance.client),
    auth: auth,
  );

  runApp(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        pinLockProvider.overrideWithValue(pin),
        onboardingRepositoryProvider.overrideWithValue(onboarding),
        signUpFlowProvider.overrideWithValue(signUp),
        profileControllerProvider.overrideWithValue(profile),
        workoutControllerProvider.overrideWithValue(workout),
        nutritionControllerProvider.overrideWithValue(nutrition),
      ],
      child: FitAssistApp(
        router: buildRouter(auth: auth, pin: pin, signUp: signUp),
        pin: pin,
      ),
    ),
  );
}

class FitAssistApp extends StatefulWidget {
  const FitAssistApp({super.key, required this.router, required this.pin});

  final GoRouter router;
  final PinLock pin;

  @override
  State<FitAssistApp> createState() => _FitAssistAppState();
}

class _FitAssistAppState extends State<FitAssistApp> {
  /// Tells the PIN when the app goes to the background and comes back
  /// (5+ minutes away -> ask for the PIN again).
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => widget.pin.appLeft(),
      onResume: () => widget.pin.appBack(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FitAssist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: widget.router,
    );
  }
}

/// Shown until the real app is ready (see main).
class StartingApp extends StatelessWidget {
  const StartingApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    home: const StartSkeleton(),
  );
}

/// Shown when the app was started without env/dev.json,
/// so the problem is clear instead of a crash.
class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Missing app settings.\n\n'
              'Copy env/example.json to env/dev.json, fill it in, then run:\n'
              'flutter run --dart-define-from-file=env/dev.json',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ),
      ),
    );
  }
}
