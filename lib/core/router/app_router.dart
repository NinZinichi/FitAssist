import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../admin/admin_start_screen.dart';
import '../widgets/start_screen.dart';

/// The map of screens. Android opens the user app; the web opens the admin.
/// (The admin role check is added with the Web Admin login in Step 3.)
abstract final class AppRoutes {
  static const start = '/';
  static const admin = '/admin';
}

GoRouter buildRouter({bool isWeb = kIsWeb}) {
  return GoRouter(
    initialLocation: isWeb ? AppRoutes.admin : AppRoutes.start,
    routes: [
      GoRoute(
        path: AppRoutes.start,
        builder: (context, state) => const StartScreen(),
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (context, state) => const AdminStartScreen(),
      ),
    ],
  );
}
