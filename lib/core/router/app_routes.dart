/// Screen addresses inside the app.
abstract final class AppRoutes {
  // Signed out
  static const welcome = '/welcome';

  /// Sign-up steps 1-7 (Create Account, onboarding questions, summary).
  static const signUp = '/sign-up';
  static const logIn = '/log-in';
  static const verifyCode = '/verify-code';
  static const forgotPassword = '/forgot-password';

  // Right after a correct reset code
  static const newPassword = '/new-password';

  // Signed in: the bottom tabs (2.6)
  static const home = '/home';
  static const workout = '/workout';
  static const meals = '/meals';
  static const coach = '/coach';
  static const reports = '/reports';

  /// The PDF report preview (2.8; extra: a ReportPdfFile).
  static const reportPdf = '/report-pdf';

  /// Every workout of the Reports period (extra: a ReportWorkoutsArgs).
  static const reportWorkouts = '/report-workouts';

  // Workouts (2.6), shown above the tab bar
  static const workoutProgram = '/workout-program';
  static const workoutSession = '/workout-session';
  static const workoutCalendar = '/workout-calendar';
  static const workoutLibrary = '/workout-library';

  /// One group's exercises: /workout-library/legs.
  static String workoutLibraryGroup(String group) => '$workoutLibrary/$group';

  // Meals (2.7), shown above the tab bar
  static const foodSearch = '/food-search';

  /// Log a food (extra: a Food) or edit a log (extra: a FoodLog).
  static const foodLog = '/food-log';
  static const foodViewLog = '/food-view-log';

  /// Recommended Meals (step 2.7l); logging one uses [foodLog] with a
  /// NewDishLog.
  static const dishes = '/recommended-meals';

  /// One routine's exercises: /workout-routine/2?day=3&view=1.
  /// [workoutDay] titles it "Day 3" (My Program); [view] shows it without
  /// Start (a day that is not up yet, or already done).
  static String workoutRoutine(int day, {int? workoutDay, bool view = false}) {
    final q = [if (workoutDay != null) 'day=$workoutDay', if (view) 'view=1'];
    return '/workout-routine/$day${q.isEmpty ? '' : '?${q.join('&')}'}';
  }

  /// Right after the sign-up code: saving the onboarding answers.
  static const saving = '/saving';

  // Profile & Settings (2.5)
  static const profile = '/profile';
  static const profileAccount = '/profile/account';
  static const profileEmail = '/profile/email';
  static const profilePassword = '/profile/password';
  static const profileDelete = '/profile/delete';
  static const profileSecurity = '/profile/security';
  static const profileChangePin = '/profile/change-pin';

  /// One section that reuses a sign-up step: /profile/edit/2 ... /6.
  static String profileEdit(int step) => '/profile/edit/$step';

  /// Fills in the answers of an account that has none.
  static const completeProfile = '/complete-profile';

  // PIN
  static const pinCreate = '/pin-create';
  static const pinEnter = '/pin';
  static const pinCode = '/pin-code';
  static const pinNew = '/pin-new';

  /// Screens for people who are not signed in.
  static const signedOut = {welcome, signUp, logIn, verifyCode, forgotPassword};
}
