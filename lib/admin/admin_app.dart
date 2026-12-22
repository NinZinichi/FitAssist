import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/gradient_button.dart';
import '../features/auth/data/auth_providers.dart';
import '../features/auth/data/pin_device.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/pin_lock.dart';
import '../features/auth/presentation/widgets/auth_page.dart' show FormMessage;
import 'admin_router.dart';
import 'auth/admin_card.dart';
import 'auth/admin_idle_lock.dart';
import 'auth/admin_pin_gate.dart';
import 'auth/browser_clock.dart';
import 'dashboard/admin_dashboard_repository.dart';
import 'dashboard/supabase_admin_dashboard_repository.dart';
import 'dishes/admin_dishes_repository.dart';
import 'dishes/supabase_admin_dishes_repository.dart';
import 'documents/admin_notes_repository.dart';
import 'documents/supabase_admin_notes_repository.dart';
import 'foods/admin_foods_repository.dart';
import 'foods/supabase_admin_foods_repository.dart';
import 'profile/admin_profile_repository.dart';
import 'profile/supabase_admin_profile_repository.dart';
import 'users/admin_users_repository.dart';
import 'users/supabase_admin_users_repository.dart';
import 'workouts/admin_workouts_repository.dart';
import 'workouts/supabase_admin_workouts_repository.dart';

/// Starts the Web Admin (called by main.dart in a browser).
void startAdmin(SupabaseClient client) {
  final auth = SupabaseAuthRepository(client, side: AppSide.webAdmin);
  final pin = PinLock(
    store: SecurePinStore(),
    clock: const BrowserClock(),
    auth: auth,
  );
  runApp(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        pinLockProvider.overrideWithValue(pin),
        adminDashboardRepositoryProvider.overrideWithValue(
          SupabaseAdminDashboardRepository(client),
        ),
        adminProfileRepositoryProvider.overrideWithValue(
          SupabaseAdminProfileRepository(client),
        ),
        adminUsersRepositoryProvider.overrideWithValue(
          SupabaseAdminUsersRepository(client),
        ),
        adminFoodsRepositoryProvider.overrideWithValue(
          SupabaseAdminFoodsRepository(client),
        ),
        adminDishesRepositoryProvider.overrideWithValue(
          SupabaseAdminDishesRepository(client),
        ),
        adminWorkoutsRepositoryProvider.overrideWithValue(
          SupabaseAdminWorkoutsRepository(client),
        ),
        adminNotesRepositoryProvider.overrideWithValue(
          SupabaseAdminNotesRepository(client),
        ),
      ],
      child: AdminStart(auth: auth, pin: pin, check: auth.checkSavedSignIn),
    ),
  );
}

/// Before anything is shown: is the saved sign-in still an admin, and does
/// this browser still have its PIN? If the check cannot finish, nobody gets
/// in (Try Again or Log Out).
class AdminStart extends StatefulWidget {
  const AdminStart({
    super.key,
    required this.auth,
    required this.pin,
    required this.check,
    this.now = DateTime.now,
  });

  final AuthRepository auth;
  final PinLock pin;

  /// Checks the saved sign-in; false when it could not finish.
  final Future<bool> Function() check;

  /// The time, for the 2-minute lock (tests give a pretend one).
  final DateTime Function() now;

  @override
  State<AdminStart> createState() => _AdminStartState();
}

class _AdminStartState extends State<AdminStart> {
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    if (_failed) setState(() => _failed = false);
    final ok = await widget.check();
    if (ok) {
      try {
        await widget.pin.load();
      } catch (_) {
        // The saved PIN cannot be read: the same as missing.
      }
      // Signed in, but the PIN is gone from this browser: the password is
      // needed again (SPEC section 2).
      if (widget.auth.isSignedIn && !widget.pin.hasPin) {
        await widget.auth.signOut();
      }
    }
    if (!mounted) return;
    setState(() {
      _ready = ok;
      _failed = !ok;
    });
  }

  Future<void> _logOut() async {
    await widget.auth.signOut();
    await _run();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return AdminApp(auth: widget.auth, pin: widget.pin, now: widget.now);
    }
    return MaterialApp(
      title: 'FitAssist Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: _failed
          ? AdminCard(
              title: 'FitAssist Admin',
              children: [
                const FormMessage(
                  'Could not check your admin account. '
                  'Check your internet and try again.',
                ),
                const SizedBox(height: 18),
                GradientButton(label: 'Try Again', onPressed: _run),
                const SizedBox(height: 10),
                AdminLink(label: 'Log Out', onPressed: _logOut),
              ],
            )
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

/// The Web Admin after the start check: its screen map, with the PIN in
/// front of every page.
class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    required this.auth,
    required this.pin,
    this.now = DateTime.now,
  });

  final AuthRepository auth;
  final PinLock pin;
  final DateTime Function() now;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final GoRouter _router = buildAdminRouter(widget.auth);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FitAssist Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: _router,
      builder: (context, page) => AdminIdleLock(
        auth: widget.auth,
        pin: widget.pin,
        now: widget.now,
        child: AdminPinGate(
          auth: widget.auth,
          pin: widget.pin,
          child: page ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
