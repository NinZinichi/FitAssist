import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/onboarding_repository.dart';
import '../domain/sign_up_flow.dart';

/// Onboarding server calls. main.dart gives the real one; tests a pretend one.
final onboardingRepositoryProvider = Provider<OnboardingRepository>(
  (ref) =>
      throw UnimplementedError('Set onboardingRepositoryProvider in main.dart'),
);

/// Sign-up from Create Account to the saved answers.
final signUpFlowProvider = Provider<SignUpFlow>(
  (ref) => throw UnimplementedError('Set signUpFlowProvider in main.dart'),
);
