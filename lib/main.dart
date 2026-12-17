import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/supabase/supabase_setup.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_providers.dart';
import 'features/auth/data/supabase_auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.isComplete) {
    runApp(const MissingConfigApp());
    return;
  }

  await initSupabase();
  final auth = SupabaseAuthRepository(Supabase.instance.client);
  await auth.checkSavedSignIn();

  runApp(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: FitAssistApp(router: buildRouter(auth: auth)),
    ),
  );
}

class FitAssistApp extends StatelessWidget {
  const FitAssistApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FitAssist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: router,
    );
  }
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
