import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_repository.dart';

/// Which app is signing in: each lets in only its own kind of account.
enum AppSide {
  /// Android: normal users only.
  phone,

  /// Web Admin: admins only.
  webAdmin,
}

/// The real sign-in, using Supabase.
class SupabaseAuthRepository extends AuthRepository {
  SupabaseAuthRepository(
    this._client, {
    this.side = kIsWeb ? AppSide.webAdmin : AppSide.phone,
    this.startLimit = const Duration(seconds: 5),
  }) {
    _sub = _client.auth.onAuthStateChange.listen((_) {
      if (!_quiet) notifyListeners();
    });
  }

  /// While true, sign-in changes are not announced yet (see [_quietly]).
  bool _quiet = false;

  /// Runs a sign-in step and announces the result only at the end, so the
  /// screen map does not jump to home before the admin check is done.
  /// Only announces when something really changed (e.g. not after a wrong
  /// code), so screens are not rebuilt for nothing.
  Future<T> _quietly<T>(Future<T> Function() step) async {
    final signedInBefore = isSignedIn;
    final resettingBefore = _resetting;
    _quiet = true;
    try {
      return await step();
    } finally {
      _quiet = false;
      if (isSignedIn != signedInBefore || _resetting != resettingBefore) {
        notifyListeners();
      }
    }
  }

  final SupabaseClient _client;

  @visibleForTesting
  SupabaseClient get clientForTest => _client;

  /// The phone refuses admins; the Web Admin refuses everyone else
  /// (SPEC section 2).
  final AppSide side;

  /// Phone: how long the app start may wait for the account check.
  final Duration startLimit;

  /// Web Admin: the account the server said is an admin. Any other sign-in
  /// (e.g. one made in another browser tab) counts as signed out here.
  String? _checkedAdminId;

  late final StreamSubscription<AuthState> _sub;
  bool _resetting = false;

  GoTrueClient get _auth => _client.auth;

  @override
  bool get isSignedIn {
    final session = _auth.currentSession;
    if (session == null) return false;
    return side == AppSide.phone || session.user.id == _checkedAdminId;
  }

  @override
  String? get currentUserId => isSignedIn ? _auth.currentUser?.id : null;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  String? get currentFirstName =>
      _auth.currentUser?.userMetadata?['first_name'] as String?;

  @override
  bool get isResettingPassword => _resetting;

  bool _firstPassword = false;

  @override
  bool get isChoosingFirstPassword => _resetting && _firstPassword;

  /// When the app opens with a saved sign-in: sign out an account that does
  /// not belong in this app. Returns false when the check could not finish.
  /// Phone: without internet the saved sign-in is kept (the next sign-in
  /// checks again), and after [startLimit] the app opens while the check goes
  /// on (Allen, 2026-12-24; before, a black screen without end). Web Admin: nobody gets in until the check is done.
  Future<bool> checkSavedSignIn() async {
    final userId = _auth.currentSession?.user.id;
    if (userId == null) return true;
    if (side == AppSide.phone) {
      return _checkPhone(userId).timeout(startLimit, onTimeout: () => false);
    }
    try {
      final (:admin, :mustChange) = await _role().timeout(
        const Duration(seconds: 20),
      );
      if (admin) {
        _checkedAdminId = userId;
        _resetting = _firstPassword = mustChange;
        notifyListeners();
      } else {
        await signOut();
      }
      return true;
    } catch (_) {
      // Supabase may have dropped a sign-in that is no longer valid.
      return _auth.currentSession == null;
    }
  }

  /// Never throws: it may still be running after the app has opened.
  Future<bool> _checkPhone(String userId) async {
    try {
      final (:admin, mustChange: _) = await _role();
      // Not when someone else signed in while this was waiting.
      if (admin && _auth.currentUser?.id == userId) await _auth.signOut();
      return true;
    } catch (_) {
      return _auth.currentSession == null;
    }
  }

  @override
  Future<bool> isEmailTaken(String email) => _run(
    () async =>
        (await _client.rpc<dynamic>(
          'email_is_taken',
          params: {'p_email': email.trim()},
        )) ==
        true,
  );

  @override
  Future<void> signUp(SignUpDetails d) => _run(() async {
    final res = await _auth.signUp(
      email: d.email.trim(),
      password: d.password,
      data: {
        'first_name': d.firstName.trim(),
        'middle_name': d.middleName.trim(),
        'last_name': d.lastName.trim(),
        'contact_number': d.contactNumber,
      },
    );
    // Supabase hides whether an email is taken: for a confirmed account
    // it answers with a user that has no sign-in methods.
    if (res.user?.identities?.isEmpty ?? false) {
      throw const AuthFailure(
        'An account with this email already exists. Log in instead.',
      );
    }
  });

  @override
  Future<void> verifySignUpCode(String email, String code) => _quietly(
    () => _run(() async {
      await _auth.verifyOTP(
        email: email.trim(),
        token: code,
        type: OtpType.signup,
      );
      await _checkRole();
    }),
  );

  @override
  Future<void> resendSignUpCode(String email) =>
      _run(() => _auth.resend(email: email.trim(), type: OtpType.signup));

  @override
  Future<SignInResult> signIn(String email, String password) async {
    try {
      await _quietly(
        () => _run(() async {
          await _auth.signInWithPassword(
            email: email.trim(),
            password: password,
          );
          await _checkRole();
        }),
      );
      return SignInResult.signedIn;
    } on _NotConfirmed {
      if (side == AppSide.webAdmin) {
        throw const AuthFailure(AuthMessages.notConfirmedOnWeb);
      }
      await resendSignUpCode(email);
      return SignInResult.needsCode;
    }
  }

  @override
  Future<void> sendResetCode(String email) =>
      _run(() => _auth.resetPasswordForEmail(email.trim()));

  @override
  Future<void> verifyResetCode(String email, String code) => _quietly(
    () => _run(() async {
      // Once the code is right the user is signed in, but must still
      // choose a new password before going anywhere else.
      _resetting = true;
      try {
        await _auth.verifyOTP(
          email: email.trim(),
          token: code,
          type: OtpType.recovery,
        );
        await _checkRole();
      } catch (_) {
        _resetting = false;
        rethrow;
      }
    }),
  );

  @override
  Future<void> setNewPassword(String password) => _quietly(
    () => _run(() async {
      await _auth.updateUser(UserAttributes(password: password));
      _resetting = _firstPassword = false;
    }),
  );

  @override
  Future<void> cancelReset() async {
    _resetting = false;
    await signOut();
  }

  @override
  Future<void> sendPinCode() => _run(() async {
    final email = currentEmail;
    if (email == null) throw const AuthFailure(AuthMessages.somethingWrong);
    // Sent with Supabase's "Magic Link" email, whose template shows the code.
    await _auth.signInWithOtp(email: email, shouldCreateUser: false);
  });

  @override
  Future<void> verifyPinCode(String code) => _quietly(
    () => _run(() async {
      final email = currentEmail;
      if (email == null) throw const AuthFailure(AuthMessages.somethingWrong);
      await _auth.verifyOTP(email: email, token: code, type: OtpType.email);
    }),
  );

  @override
  Future<void> changePassword(String current, String newPassword) => _quietly(
    () => _run(() async {
      final email = currentEmail;
      if (email == null) {
        throw const AuthFailure(AuthMessages.somethingWrong);
      }
      // Signing in again checks the current password (and counts as a
      // fresh sign-in for Supabase's "secure password change").
      try {
        await _auth.signInWithPassword(email: email, password: current);
      } on AuthException catch (e) {
        if (e.code == 'invalid_credentials') {
          throw const AuthFailure(AuthMessages.wrongCurrentPassword);
        }
        rethrow;
      }
      await _auth.updateUser(UserAttributes(password: newPassword));
    }),
  );

  /// The address the account is moving to (between asking and the code).
  String? _pendingEmail;

  @override
  Future<void> startEmailChange(String newEmail) async {
    try {
      await _run(() async {
        await _auth.updateUser(UserAttributes(email: newEmail.trim()));
        _pendingEmail = newEmail.trim().toLowerCase();
      });
    } on AuthFailure catch (e) {
      if (e.message == AuthMessages.emailTaken) {
        throw const AuthFailure(AuthMessages.emailTakenForChange);
      }
      rethrow;
    }
  }

  @override
  Future<bool> verifyEmailChange(String sentTo, String code) => _run(() async {
    await _auth.verifyOTP(
      email: sentTo.trim(),
      token: code,
      type: OtpType.emailChange,
    );
    // Done when no email change is waiting any more (the account's email
    // is the new one); otherwise the other address's code is still needed.
    final user = (await _auth.getUser()).user;
    final waiting = user?.newEmail;
    final done =
        user != null &&
        (waiting == null || waiting.isEmpty) &&
        (_pendingEmail == null || user.email?.toLowerCase() == _pendingEmail);
    if (done) {
      _pendingEmail = null;
      try {
        await _auth.refreshSession();
      } catch (_) {
        // The new email shows after the next refresh anyway.
      }
      notifyListeners();
    }
    return done;
  });

  @override
  Future<void> resendEmailChange(String newEmail) => _run(
    () => _auth.resend(email: newEmail.trim(), type: OtpType.emailChange),
  );

  @override
  Future<void> deleteAccount(String password) => _run(() async {
    try {
      await _client.functions
          .invoke('delete-account', body: {'password': password})
          .timeout(const Duration(seconds: 45));
    } on FunctionException catch (e) {
      // Status 0 = the request never reached the server.
      if (e.status == 0) throw const AuthFailure(AuthMessages.noInternet);
      final details = e.details;
      throw AuthFailure(
        details is Map && details['message'] is String
            ? details['message'] as String
            : AuthMessages.somethingWrong,
      );
    }
  });

  @override
  Future<void> logOutOtherBrowsers() =>
      _run(() => _auth.signOut(scope: SignOutScope.others));

  @override
  Future<void> signOut() async {
    _checkedAdminId = null;
    _resetting = _firstPassword = false;
    try {
      await _auth.signOut();
    } catch (_) {
      // Offline: Supabase still forgets the sign-in on this phone.
    }
    notifyListeners();
  }

  /// The signed-in account's role, and whether it is a new admin who still
  /// has the default password.
  Future<({bool admin, bool mustChange})> _role() async {
    final row = await _client
        .from('user_roles')
        .select('role, must_change_password')
        .eq('user_id', _auth.currentUser!.id)
        .maybeSingle();
    final admin = row?['role'] == 'admin';
    return (
      admin: admin,
      mustChange: admin && row?['must_change_password'] == true,
    );
  }

  /// Right after a sign-in: signs out an account that does not belong in
  /// this app and says why.
  Future<void> _checkRole() async {
    _checkedAdminId = null;
    _firstPassword = false;
    final bool admin;
    final bool mustChange;
    try {
      (:admin, :mustChange) = await _role();
    } catch (_) {
      // Could not check: do not let an unchecked account in.
      _resetting = false;
      await _auth.signOut();
      rethrow;
    }
    if (admin == (side == AppSide.webAdmin)) {
      if (admin) {
        _checkedAdminId = _auth.currentUser?.id;
        // Nothing opens before the default password is replaced (the
        // database gives no admin power until then either).
        if (mustChange && !_resetting) _resetting = _firstPassword = true;
      }
      return;
    }
    _resetting = false;
    await _auth.signOut();
    throw AuthFailure(
      admin ? AuthMessages.adminOnPhone : AuthMessages.notAdminOnWeb,
    );
  }

  /// Runs a Supabase call and turns its errors into plain words.
  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthMessages.noInternet);
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed') throw _NotConfirmed();
      throw AuthFailure(messageFor(e.code, e.message));
    } on PostgrestException {
      throw const AuthFailure(AuthMessages.somethingWrong);
    } catch (e) {
      // e.g. no internet (the phone could not reach the server).
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }

  /// Plain words for Supabase's error codes.
  @visibleForTesting
  static String messageFor(String? code, String serverMessage) {
    switch (code) {
      case 'invalid_credentials':
        return 'Wrong email or password.';
      case 'otp_expired':
        return 'That code is wrong or has expired. '
            'Check the email or tap "Resend code".';
      case 'over_email_send_rate_limit':
        return 'Too many emails. Please wait a minute and try again.';
      case 'over_request_rate_limit':
        return 'Too many tries. Please wait a few minutes and try again.';
      case 'user_already_exists':
      case 'email_exists':
        return 'An account with this email already exists. Log in instead.';
      case 'weak_password':
        return 'That password is too weak. Follow the password rules.';
      case 'same_password':
        return 'Your new password must be different from the old one.';
      case 'email_address_invalid':
        return 'That email address cannot be used. Try another one.';
      case 'signup_disabled':
        return 'Sign up is turned off right now.';
    }
    if (serverMessage.toLowerCase().contains('token has expired')) {
      return 'That code is wrong or has expired. '
          'Check the email or tap "Resend code".';
    }
    return AuthMessages.somethingWrong;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

class _NotConfirmed implements Exception {}
