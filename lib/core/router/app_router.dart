import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../admin/admin_start_screen.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/pin_lock.dart';
import '../../features/auth/presentation/create_pin_screen.dart';
import '../../features/auth/presentation/enter_pin_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/log_in_screen.dart';
import '../../features/auth/presentation/new_password_screen.dart';
import '../../features/auth/presentation/verify_code_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/onboarding/domain/sign_up_flow.dart';
import '../../features/onboarding/presentation/saving_screen.dart';
import '../../features/onboarding/presentation/sign_up_flow_screen.dart';
import '../../features/profile/presentation/account_screens.dart';
import '../../features/profile/presentation/complete_profile_screen.dart';
import '../../features/profile/presentation/edit_section_screen.dart';
import '../../features/profile/presentation/home_screen.dart';
import '../../features/profile/presentation/profile_settings_screen.dart';
import '../../features/profile/presentation/security_screens.dart';
import 'app_routes.dart';

export 'app_routes.dart';

/// The map of screens.
/// Web: the admin screen (its login comes in Step 3).
/// Phone: signed out -> Welcome and the sign-in screens;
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
  bool isWeb = kIsWeb,
}) {
  // The code screen's details (email, sign-up or reset). The screen map can
  // drop them when it rebuilds, so the last ones are kept here.
  VerifyCodeArgs? codeArgs = signUp.codeSent
      ? VerifyCodeArgs(email: signUp.email, purpose: CodePurpose.signUp)
      : null;
  VerifyCodeArgs? pinCodeArgs;

  return GoRouter(
    initialLocation: isWeb
        ? AppRoutes.admin
        : signUp.codeSent
        ? AppRoutes.verifyCode
        : signUp.hasDraft
        ? AppRoutes.signUp
        : AppRoutes.welcome,
    refreshListenable: Listenable.merge([auth, pin, signUp]),
    redirect: (context, state) {
      final at = state.matchedLocation;
      if (isWeb) return at == AppRoutes.admin ? null : AppRoutes.admin;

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
          at == AppRoutes.admin ||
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
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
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
      GoRoute(
        path: AppRoutes.admin,
        builder: (context, state) => const AdminStartScreen(),
      ),
    ],
  );
}
