import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../auth/domain/auth_repository.dart';
import 'onboarding_repository.dart';
import 'sign_up_draft.dart';

/// Sign-up from start to end (SPEC section 2, order decided 2026-12-18):
/// Create Account -> 5 onboarding questions -> summary -> Finish (the
/// account is made and the code emailed) -> code -> answers saved -> Home.
///
/// The answers wait on the phone (locked storage) until they are saved to
/// the new account, so closing the app does not lose them. Leaving sign-up
/// (Back on Create Account, or Log In instead) removes them.
/// Tells listeners (the screen map) when something changes.
class SignUpFlow extends ChangeNotifier {
  SignUpFlow({required this.store, required this.auth, required this.repo});

  /// The phone's locked storage for the answers.
  final DraftStore store;
  final AuthRepository auth;
  final OnboardingRepository repo;

  SignUpDraft? _draft;
  Future<void> _writing = Future.value();

  /// The answers so far (a fresh, empty set when sign-up starts).
  SignUpDraft get draft => _draft ??= SignUpDraft();

  bool get hasDraft => _draft != null;
  int get step => _draft?.step ?? 1;
  bool get codeSent => _draft?.codeSent ?? false;
  String get email => _draft?.email.trim() ?? '';

  /// Reads answers left on the phone (e.g. the app was closed halfway).
  Future<void> load() async {
    try {
      final json = await store.read();
      if (json == null) return;
      _draft = SignUpDraft.fromJson(
        (jsonDecode(json) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      // Unreadable leftovers: start fresh.
      _draft = null;
      await store.delete();
    }
  }

  /// Changes the answers, keeps them on the phone and tells the screens.
  void edit(void Function(SignUpDraft d) change) {
    change(draft);
    _keep();
    notifyListeners();
  }

  void goToStep(int s) =>
      edit((d) => d.step = s.clamp(1, SignUpDraft.lastStep));

  void next() => goToStep(step + 1);
  void back() => goToStep(step - 1);

  /// Leaves sign-up: the answers are removed from the phone.
  Future<void> leave() async {
    _draft = null;
    await (_writing = _writing.then((_) => store.delete()));
    notifyListeners();
  }

  /// Finish on the summary: makes the account and emails the code.
  /// Throws AuthFailure (e.g. the email was taken in the meantime).
  Future<void> finish() async {
    final d = draft;
    await auth.signUp(
      SignUpDetails(
        firstName: d.firstName,
        middleName: d.middleName,
        lastName: d.lastName,
        contactNumber: d.contact.replaceAll(RegExp(r'\D'), ''),
        email: d.email,
        password: d.password,
      ),
    );
    edit((d) => d.codeSent = true);
  }

  /// Back from the code screen: to the summary again.
  void backFromCode() => edit((d) {
    d.codeSent = false;
    d.step = SignUpDraft.lastStep;
  });

  /// True when the signed-in account is the one just made here and its
  /// answers still have to be saved.
  bool needsSaveFor(String? signedInEmail) =>
      codeSent &&
      signedInEmail != null &&
      signedInEmail.trim().toLowerCase() == email.toLowerCase();

  /// Saves the answers to the account; then removes them from the phone
  /// (the screen map then goes to Home). Throws AuthFailure on failure.
  Future<void> saveToAccount() async {
    await repo.saveAnswers(draft);
    await leave();
  }

  void _keep() {
    final json = jsonEncode(draft.toJson());
    _writing = _writing.then((_) => store.write(json)).catchError((_) {});
  }

  /// Waits until the phone storage has every change (for tests).
  @visibleForTesting
  Future<void> flush() => _writing;
}
