import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/features.dart';
import '../features/auth/domain/auth_repository.dart';
import 'auth/admin_login_screen.dart';
import 'auth/admin_password_screens.dart';
import 'dashboard/dashboard_page.dart';
import 'dishes/dish_page.dart';
import 'dishes/dishes_page.dart';
import 'documents/note_page.dart';
import 'documents/notes_page.dart';
import 'foods/food_page.dart';
import 'foods/foods_page.dart';
import 'profile/profile_page.dart';
import 'shell/admin_shell.dart';
import 'shell/unsaved_changes.dart';
import 'users/user_page.dart';
import 'users/users_page.dart';
import 'workouts/exercise_page.dart';
import 'workouts/routine_page.dart';
import 'workouts/workouts_page.dart';

/// Addresses of the login screens.
abstract final class AdminRoutes {
  static const login = '/login';
  static const forgotPassword = '/forgot-password';
  static const newPassword = '/new-password';

  /// One account on the Users page.
  static String user(String id) => '/users/$id';

  /// The food form: a new food, or one of the list.
  static const newFood = '/foods/new';
  static String food(Object id) => '/foods/$id';

  /// The dish form: a new dish, or one of the list.
  static const newDish = '/dishes/new';

  /// A new dish that starts with one food of the list.
  static String newDishFrom(int foodId) => '$newDish?food=$foodId';
  static String dish(Object id) => '/dishes/$id';

  /// The exercise form and the routine form.
  static const newExercise = '/workouts/exercises/new';
  static String exercise(Object id) => '/workouts/exercises/$id';
  static const newRoutine = '/workouts/routines/new';
  static String routine(Object id) => '/workouts/routines/$id';

  /// The form of a note of the AI coach.
  static const newNote = '/documents/new';
  static String note(Object id) => '/documents/$id';

  /// The id in an address; -1 (nothing has it) when it is not a number.
  static int idOf(GoRouterState state) =>
      int.tryParse(state.pathParameters['id']!) ?? -1;
}

/// The pages in the menu, in order (SPEC section 9).
enum AdminPage {
  dashboard(
    'Dashboard',
    'Totals for users, meals logged, exercises and foods',
    Icons.dashboard_outlined,
  ),
  users('Users', 'View, search and manage accounts', Icons.group_outlined),
  foods('Foods', 'FNRI foods and their allergen tags', Icons.restaurant),
  dishes(
    'Dishes',
    'Recommended meals and their ingredients',
    Icons.ramen_dining_outlined,
  ),
  workouts(
    'Workouts',
    'Exercises, their safety filter, and routines',
    Icons.fitness_center,
  ),
  documents(
    'RAG Documents',
    "The AI coach's notes",
    Icons.description_outlined,
  ),
  profile(
    'Admin Profile',
    'Your name, email, password and PIN',
    Icons.person_outline,
  );

  const AdminPage(this.title, this.subtitle, this.icon);

  final String title;
  final String subtitle;
  final IconData icon;

  String get route => '/$name';

  /// The pages in the menu now (Dishes is switched off, see [Features]).
  static List<AdminPage> get shown => [
    for (final p in values)
      if (p != dishes || Features.dishes) p,
  ];
}

/// The Web Admin's map of screens: signed out -> login; signed in -> pages.
/// The PIN is not here: AdminPinGate stands in front of everything.
GoRouter buildAdminRouter(AuthRepository auth) {
  final home = AdminPage.dashboard.route;
  return GoRouter(
    initialLocation: home,
    refreshListenable: auth,
    // An address that does not exist.
    onException: (context, state, router) => router.go(home),
    redirect: (context, state) {
      final at = state.matchedLocation;
      final signedOutPage =
          at == AdminRoutes.login || at == AdminRoutes.forgotPassword;
      if (!auth.isSignedIn) return signedOutPage ? null : AdminRoutes.login;
      if (auth.isResettingPassword) {
        return at == AdminRoutes.newPassword ? null : AdminRoutes.newPassword;
      }
      if (!Features.dishes && at.startsWith(AdminPage.dishes.route)) {
        return home;
      }
      return signedOutPage || at == AdminRoutes.newPassword ? home : null;
    },
    routes: [
      GoRoute(path: '/', redirect: (context, state) => home),
      GoRoute(
        path: AdminRoutes.login,
        builder: (context, state) => const AdminLoginScreen(),
      ),
      GoRoute(
        path: AdminRoutes.forgotPassword,
        builder: (context, state) =>
            AdminForgotPasswordScreen(email: state.extra as String?),
      ),
      GoRoute(
        path: AdminRoutes.newPassword,
        builder: (context, state) => const AdminNewPasswordScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AdminShell(
          current: AdminPage.values.firstWhere(
            (p) => state.matchedLocation.startsWith(p.route),
            orElse: () => AdminPage.dashboard,
          ),
          child: child,
        ),
        routes: [
          for (final page in AdminPage.values)
            GoRoute(
              path: page.route,
              // The only menu page with a form of its own.
              onExit: page == AdminPage.profile ? askBeforeLeaving(auth) : null,
              pageBuilder: (context, state) => NoTransitionPage(
                key: state.pageKey,
                child: switch (page) {
                  AdminPage.users => const UsersPage(),
                  AdminPage.foods => const FoodsPage(),
                  AdminPage.dishes => const DishesPage(),
                  AdminPage.workouts => const WorkoutsPage(),
                  AdminPage.documents => const NotesPage(),
                  AdminPage.dashboard => const DashboardPage(),
                  AdminPage.profile => const AdminProfilePage(),
                },
              ),
            ),
          // Not inside the Users page: going back opens a fresh list.
          GoRoute(
            path: AdminRoutes.user(':id'),
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: UserPage(id: state.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: AdminRoutes.newFood,
            onExit: askBeforeLeaving(auth),
            pageBuilder: (context, state) =>
                NoTransitionPage(key: state.pageKey, child: const FoodPage()),
          ),
          GoRoute(
            path: AdminRoutes.food(':id'),
            onExit: askBeforeLeaving(auth),
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: FoodPage(
                id:
                    int.tryParse(state.pathParameters['id']!) ??
                    FoodPage.unknown,
              ),
            ),
          ),
          GoRoute(
            path: AdminRoutes.newDish,
            onExit: askBeforeLeaving(auth),
            pageBuilder: (context, state) {
              final food = state.uri.queryParameters['food'];
              return NoTransitionPage(
                key: state.pageKey,
                child: DishPage(
                  foodId: food == null
                      ? null
                      : int.tryParse(food) ?? DishPage.unknown,
                ),
              );
            },
          ),
          for (final (path, page) in <(String, Widget Function(int?))>[
            (AdminRoutes.newExercise, (_) => const ExercisePage()),
            (AdminRoutes.exercise(':id'), (id) => ExercisePage(id: id)),
            (AdminRoutes.newRoutine, (_) => const RoutinePage()),
            (AdminRoutes.routine(':id'), (id) => RoutinePage(id: id)),
            (AdminRoutes.newNote, (_) => const NotePage()),
            (AdminRoutes.note(':id'), (id) => NotePage(id: id)),
          ])
            GoRoute(
              path: path,
              onExit: askBeforeLeaving(auth),
              pageBuilder: (context, state) => NoTransitionPage(
                key: state.pageKey,
                child: page(
                  path.endsWith(':id') ? AdminRoutes.idOf(state) : null,
                ),
              ),
            ),
          GoRoute(
            path: AdminRoutes.dish(':id'),
            onExit: askBeforeLeaving(auth),
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: DishPage(
                id:
                    int.tryParse(state.pathParameters['id']!) ??
                    DishPage.unknown,
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
