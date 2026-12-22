import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/pin_lock.dart';
import '../../features/auth/presentation/create_pin_screen.dart';
import '../../features/auth/presentation/enter_pin_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/log_in_screen.dart';
import '../../features/auth/presentation/new_password_screen.dart';
import '../../features/auth/presentation/verify_code_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/coach/presentation/coach_screen.dart';
import '../../features/nutrition/domain/nutrition_models.dart';
import '../../features/nutrition/presentation/food_log_screen.dart';
import '../../features/nutrition/presentation/food_search_screen.dart';
import '../../features/nutrition/presentation/meals_screen.dart';
import '../../features/nutrition/presentation/recommended_meals_screen.dart';
import '../../features/nutrition/presentation/view_log_screen.dart';
import '../../features/onboarding/domain/sign_up_flow.dart';
import '../../features/onboarding/presentation/saving_screen.dart';
import '../../features/onboarding/presentation/sign_up_flow_screen.dart';
import '../../features/profile/presentation/account_screens.dart';
import '../../features/profile/presentation/complete_profile_screen.dart';
import '../../features/profile/presentation/delete_account_screen.dart';
import '../../features/profile/presentation/edit_section_screen.dart';
import '../../features/profile/presentation/home_screen.dart';
import '../../features/profile/presentation/profile_settings_screen.dart';
import '../../features/profile/presentation/security_screens.dart';
import '../../features/reports/presentation/report_pdf_screen.dart';
import '../../features/reports/presentation/report_workouts_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/workout/domain/exercise_library.dart';
import '../../features/workout/presentation/calendar_screen.dart';
import '../../features/workout/presentation/library_list_screen.dart';
import '../../features/workout/presentation/library_screen.dart';
import '../../features/workout/presentation/program_screen.dart';
import '../../features/workout/presentation/routine_preview_screen.dart';
import '../../features/workout/presentation/workout_session_screen.dart';
import '../../features/workout/presentation/workout_tab_screen.dart';
import '../widgets/app_shell.dart';
import 'app_routes.dart';

export 'app_routes.dart';

/// The phone app's map of screens (the Web Admin has its own:
/// lib/admin/admin_router.dart).
/// Signed out -> Welcome and the sign-in screens;
/// right after a reset code -> New Password; signed in -> Home.
/// PIN (SPEC section 2): when this phone has the account's PIN and it was
/// not entered yet -> Enter PIN (or its code screen, or Set a New PIN).
/// Sign-up (2.4): answers left on the phone -> the app opens at the step
/// the user stopped at (or at the code screen after Finish); right after
/// the sign-up code -> Saving, then Home.
GoRouter buildRouter({
  required AuthRepository auth,
  required PinLock pin,
  required SignUpFlow signUp,
}) {
  // The code screen's details (email, sign-up or reset). The screen map can
  // drop them when it rebuilds, so the last ones are kept here.
  VerifyCodeArgs? codeArgs = signUp.codeSent
      ? VerifyCodeArgs(email: signUp.email, purpose: CodePurpose.signUp)
      : null;
  VerifyCodeArgs? pinCodeArgs;

  return GoRouter(
    initialLocation: signUp.codeSent
        ? AppRoutes.verifyCode
        : signUp.hasDraft
        ? AppRoutes.signUp
        : AppRoutes.welcome,
    refreshListenable: Listenable.merge([auth, pin, signUp]),
    redirect: (context, state) {
      final at = state.matchedLocation;
      if (!auth.isSignedIn) {
        return AppRoutes.signedOut.contains(at) ? null : AppRoutes.welcome;
      }
      if (auth.isResettingPassword) {
        return at == AppRoutes.newPassword ? null : AppRoutes.newPassword;
      }
      if (pin.needsPin) {
        if (pin.isResetting) {
          return at == AppRoutes.pinNew ? null : AppRoutes.pinNew;
        }
        return at == AppRoutes.pinEnter || at == AppRoutes.pinCode
            ? null
            : AppRoutes.pinEnter;
      }
      if (signUp.needsSaveFor(auth.currentEmail)) {
        return at == AppRoutes.saving ? null : AppRoutes.saving;
      }
      if (AppRoutes.signedOut.contains(at) ||
          at == AppRoutes.newPassword ||
          at == AppRoutes.saving ||
          at == AppRoutes.pinEnter ||
          at == AppRoutes.pinCode ||
          at == AppRoutes.pinNew) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        builder: (context, state) => const SignUpFlowScreen(),
      ),
      GoRoute(
        path: AppRoutes.logIn,
        builder: (context, state) => const LogInScreen(),
      ),
      GoRoute(
        path: AppRoutes.verifyCode,
        redirect: (context, state) {
          final extra = state.extra;
          if (extra is VerifyCodeArgs) codeArgs = extra;
          return codeArgs == null ? AppRoutes.welcome : null;
        },
        builder: (context, state) {
          final extra = state.extra;
          if (extra is VerifyCodeArgs) codeArgs = extra;
          final args = codeArgs;
          return args == null
              ? const WelcomeScreen()
              : VerifyCodeScreen(args: args);
        },
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) =>
            ForgotPasswordScreen(email: state.extra as String?),
      ),
      GoRoute(
        path: AppRoutes.newPassword,
        builder: (context, state) => const NewPasswordScreen(),
      ),
      // The bottom tabs (2.6). Each tab keeps its own place.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.workout,
                builder: (context, state) => const WorkoutTabScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.meals,
                builder: (context, state) => const MealsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.coach,
                builder: (context, state) => const CoachScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.reports,
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.reportPdf,
        redirect: (context, state) =>
            state.extra is ReportPdfFile ? null : AppRoutes.reports,
        builder: (context, state) =>
            ReportPdfScreen(file: state.extra! as ReportPdfFile),
      ),
      GoRoute(
        path: AppRoutes.reportWorkouts,
        redirect: (context, state) =>
            state.extra is ReportWorkoutsArgs ? null : AppRoutes.reports,
        builder: (context, state) =>
            ReportWorkoutsScreen(args: state.extra! as ReportWorkoutsArgs),
      ),
      GoRoute(
        path: AppRoutes.workoutProgram,
        builder: (context, state) => const ProgramScreen(),
      ),
      GoRoute(
        path: '/workout-routine/:day',
        redirect: (context, state) =>
            int.tryParse(state.pathParameters['day'] ?? '') == null
            ? AppRoutes.workout
            : null,
        builder: (context, state) => RoutinePreviewScreen(
          dayNumber: int.parse(state.pathParameters['day']!),
          workoutDay: int.tryParse(state.uri.queryParameters['day'] ?? ''),
          viewOnly: state.uri.queryParameters['view'] == '1',
        ),
      ),
      GoRoute(
        path: AppRoutes.workoutSession,
        builder: (context, state) => const WorkoutSessionScreen(),
      ),
      GoRoute(
        path: AppRoutes.workoutCalendar,
        builder: (context, state) => const CalendarScreen(),
      ),
      GoRoute(
        path: AppRoutes.workoutLibrary,
        builder: (context, state) => const LibraryScreen(),
      ),
      GoRoute(
        path: AppRoutes.workoutLibraryGroup(':group'),
        builder: (context, state) => LibraryListScreen(
          group:
              LibraryGroup.values.asNameMap()[state.pathParameters['group']] ??
              LibraryGroup.all,
        ),
      ),
      GoRoute(
        path: AppRoutes.foodSearch,
        builder: (context, state) => const FoodSearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.foodLog,
        // Needs the food or the log; without it (e.g. the screen map was
        // rebuilt) go back to the Meals tab.
        redirect: (context, state) =>
            state.extra is NewFoodLog ||
                state.extra is NewDishLog ||
                state.extra is FoodLog
            ? null
            : AppRoutes.meals,
        builder: (context, state) {
          final extra = state.extra;
          if (extra is NewFoodLog) {
            return FoodLogScreen(food: extra.food, meal: extra.meal);
          }
          if (extra is NewDishLog) {
            return FoodLogScreen(dish: extra.dish, meal: extra.meal);
          }
          return FoodLogScreen(log: extra as FoodLog);
        },
      ),
      GoRoute(
        path: AppRoutes.foodViewLog,
        builder: (context, state) => const ViewLogScreen(),
      ),
      GoRoute(
        path: AppRoutes.dishes,
        builder: (context, state) => const RecommendedMealsScreen(),
      ),
      GoRoute(
        path: AppRoutes.saving,
        builder: (context, state) => const SavingScreen(),
      ),
      GoRoute(
        path: AppRoutes.pinCreate,
        builder: (context, state) =>
            CreatePinScreen(isChange: state.extra == true),
      ),
      GoRoute(
        path: AppRoutes.pinEnter,
        builder: (context, state) => const EnterPinScreen(),
      ),
      GoRoute(
        path: AppRoutes.pinCode,
        redirect: (context, state) {
          final extra = state.extra;
          if (extra is VerifyCodeArgs) pinCodeArgs = extra;
          return pinCodeArgs == null ? AppRoutes.pinEnter : null;
        },
        builder: (context, state) {
          final extra = state.extra;
          if (extra is VerifyCodeArgs) pinCodeArgs = extra;
          return VerifyCodeScreen(args: pinCodeArgs!);
        },
      ),
      GoRoute(
        path: AppRoutes.pinNew,
        builder: (context, state) => const CreatePinScreen(isReset: true),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileAccount,
        builder: (context, state) => const AccountInfoScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileEmail,
        builder: (context, state) => const ChangeEmailScreen(),
      ),
      GoRoute(
        path: AppRoutes.profilePassword,
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileDelete,
        builder: (context, state) => const DeleteAccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileSecurity,
        builder: (context, state) => const SecurityScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileChangePin,
        builder: (context, state) => const ChangePinScreen(),
      ),
      GoRoute(
        path: '/profile/edit/:step',
        redirect: (context, state) {
          final s = int.tryParse(state.pathParameters['step'] ?? '');
          return s == null || s < 2 || s > 6 ? AppRoutes.profile : null;
        },
        builder: (context, state) =>
            EditSectionScreen(step: int.parse(state.pathParameters['step']!)),
      ),
      GoRoute(
        path: AppRoutes.completeProfile,
        builder: (context, state) => const CompleteProfileScreen(),
      ),
    ],
  );
}
