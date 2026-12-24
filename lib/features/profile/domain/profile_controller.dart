import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../auth/domain/auth_repository.dart';
import 'profile_repository.dart';
import 'user_profile.dart';

/// Holds what Home and Profile & Settings show: the profile, today's
/// target and the photo (calories eaten come from the food log,
/// NutritionController). Screens call [refresh] when
/// they open; every save refreshes by itself. Forgets everything when a
/// different account (or nobody) is signed in.
class ProfileController extends ChangeNotifier {
  ProfileController({required this.repo, required this.auth}) {
    auth.addListener(_authChanged);
    _userId = auth.currentUserId;
  }

  /// How long one part of a load may take. Then the user can try again
  /// instead of waiting without end (Allen, 2026-12-24).
  static const loadLimit = Duration(seconds: 20);

  final ProfileRepository repo;
  final AuthRepository auth;

  String? _userId;
  UserProfile? _profile;
  DailyTarget? _target;
  Uint8List? _photo;
  String? _photoPathShown;
  bool _loading = false;
  String? _error;
  int _loadNo = 0;

  UserProfile? get profile => _profile;
  DailyTarget? get target => _target;
  Uint8List? get photo => _photo;
  bool get loading => _loading;

  /// Why the last load failed (plain words), or null.
  String? get error => _error;

  void _authChanged() {
    final id = auth.currentUserId;
    if (id == _userId) return;
    _userId = id;
    _loadNo++;
    _profile = null;
    _target = null;
    _photo = null;
    _photoPathShown = null;
    _error = null;
    _loading = false;
    notifyListeners();
  }

  /// Loads everything again from the server.
  Future<void> refresh() async {
    if (auth.currentUserId == null) return;
    final no = ++_loadNo;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final p = await repo.load().timeout(loadLimit);
      if (no != _loadNo) return;
      _profile = p;
      notifyListeners();
      final target = await repo.todayTarget().timeout(loadLimit);
      if (no != _loadNo) return;
      _target = target;
      await _loadPhoto(p.photoPath, no);
    } on AuthFailure catch (e) {
      if (no == _loadNo) _error = e.message;
    } on TimeoutException {
      if (no == _loadNo) _error = AuthMessages.slowInternet;
    } finally {
      if (no == _loadNo) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadPhoto(String? path, int no) async {
    if (path == _photoPathShown) return;
    if (path == null) {
      _photo = null;
      _photoPathShown = null;
      return;
    }
    try {
      final bytes = await repo.downloadPhoto(path).timeout(loadLimit);
      if (no != _loadNo) return;
      _photo = bytes;
      _photoPathShown = path;
    } on AuthFailure {
      // Keep initials; the next refresh tries again.
    } on TimeoutException {
      // The same.
    }
  }

  /// Runs a save, then loads again. Throws AuthFailure when the save fails.
  Future<void> save(Future<void> Function(ProfileRepository repo) step) async {
    await step(repo);
    await refresh();
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
