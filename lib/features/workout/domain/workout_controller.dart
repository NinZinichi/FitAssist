import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import 'exercise_info.dart';
import 'workout_models.dart';
import 'workout_repository.dart';
import 'workout_rules.dart';
import 'workout_session.dart';

/// Holds what the Workout tab and Home's workout cards show (program,
/// this week's workouts) and the workout in progress. Forgets everything
/// when a different account (or nobody) is signed in.
class WorkoutController extends ChangeNotifier {
  WorkoutController({
    required this.repo,
    required this.auth,
    required this.store,
    required this.device,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    auth.addListener(_authChanged);
    _userId = auth.currentUserId;
  }

  final WorkoutRepository repo;
  final AuthRepository auth;
  final WorkoutSessionStore store;
  final WorkoutDevice device;

  /// The clock (tests use a pretend one).
  final DateTime Function() now;

  String? _userId;
  WorkoutProgram? _program;
  List<WorkoutLog> _weekLogs = const [];
  WorkoutSession? _session;
  Map<int, ExerciseInfo> _infos = const {};

  /// Pictures already loaded; only while a workout is in progress.
  final _pictures = <String, Future<Uint8List>>{};
  bool _sessionLoaded = false;
  bool _loading = false;
  String? _error;
  int _loadNo = 0;

  WorkoutProgram? get program => _program;
  List<WorkoutLog> get weekLogs => _weekLogs;
  WorkoutSession? get session => _session;
  bool get loading => _loading;
  String? get error => _error;

  /// Picture, steps and muscles of an exercise; null when not known (yet).
  ExerciseInfo? infoOf(int exerciseId) =>
      _infos[exerciseId] ?? _session?.infos[exerciseId];

  /// A picture from the internet. During a workout it is loaded once.
  Future<Uint8List> picture(String path) {
    final known = _pictures[path];
    if (known != null) return known;
    final load = repo.picture(path);
    if (_session == null) return load;
    _pictures[path] = load;
    // Not loaded: the next time it is asked for, try again.
    load.then<void>(
      (_) {},
      onError: (_) {
        if (_pictures[path] == load) _pictures.remove(path);
      },
    );
    return load;
  }

  /// The workout works without these, so a failure is quiet.
  Future<void> _loadInfos(WorkoutProgram program, int no) async {
    try {
      final infos = await repo.exerciseInfo(
        {
          for (final r in program.routines)
            for (final l in r.lines) l.exerciseId,
        }.toList(),
      );
      if (no == _loadNo) _infos = infos;
    } on AuthFailure {
      // Keeps what it had.
    }
  }

  DateTime get today => PhDate.today(now());

  TodayPlan get plan => WorkoutRules.plan(
    program: _program,
    logs: _weekLogs,
    today: today,
    hasSession: _session != null,
  );

  WeekOverview get overview => WorkoutRules.overview(_weekLogs, today);

  void _authChanged() {
    final id = auth.currentUserId;
    if (id == _userId) return;
    _userId = id;
    _loadNo++;
    _program = null;
    _weekLogs = const [];
    _session = null;
    _infos = const {};
    _pictures.clear();
    _sessionLoaded = false;
    _loading = false;
    _error = null;
    notifyListeners();
  }

  /// Loads the program and this week's workouts again (and, the first
  /// time, a workout left in progress on this phone).
  Future<void> refresh() async {
    final uid = auth.currentUserId;
    if (uid == null) return;
    final no = ++_loadNo;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      if (!_sessionLoaded) await _loadSession(uid);
      final program = await repo.loadProgram();
      final infos = _loadInfos(program, no);
      final start = WorkoutRules.weekStart(today);
      final logs = await repo.logsBetween(
        start,
        start.add(const Duration(days: 6)),
      );
      await infos;
      if (no != _loadNo) return;
      _program = program;
      _weekLogs = logs;
    } on AuthFailure catch (e) {
      if (no == _loadNo) _error = e.message;
    } finally {
      if (no == _loadNo) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadSession(String uid) async {
    _sessionLoaded = true;
    try {
      final text = await store.read(uid);
      if (text == null) return;
      _session = WorkoutSession.fromJson(
        (jsonDecode(text) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      // A broken saved workout cannot be continued; drop it.
      _session = null;
      await store.clear(uid);
    }
  }

  static String _text(Object? json) => jsonEncode(json);

  /// Starts [routine] with this session's exercise [order]. False: an admin
  /// changed it since it was loaded; nothing is started and the new one is
  /// ready to be shown.
  Future<bool> start(Routine routine, List<int> order) async {
    final uid = auth.currentUserId;
    if (uid == null || _program == null) return false;
    final program = await repo.loadProgram();
    if (auth.currentUserId != uid) return false;
    _loadNo++; // an older load that is still running must not win
    _program = program;
    _loading = false;
    final now0 = plan.todayRoutine;
    if (now0 == null || _text(now0.toJson()) != _text(routine.toJson())) {
      notifyListeners();
      return false;
    }
    final lines = await repo.startWorkout(routine.id);
    if (_text([for (final l in lines) l.toJson()]) !=
        _text([for (final l in routine.lines) l.toJson()])) {
      await refresh();
      return false;
    }
    var last = <int, double>{};
    final dumbbellIds = [
      for (final l in routine.lines)
        if (l.usesDumbbell) l.exerciseId,
    ];
    if (dumbbellIds.isNotEmpty) {
      try {
        last = await repo.lastDumbbells(dumbbellIds);
      } on AuthFailure {
        // Without it the lightest dumbbell is pre-selected.
      }
    }
    if (routine.lines.any((l) => !_infos.containsKey(l.exerciseId))) {
      await _loadInfos(program, _loadNo);
    }
    _session = WorkoutSession(
      routine: routine,
      order: order,
      startedAt: now().toUtc(),
      dumbbells: program.dumbbells,
      plates: program.plates,
      lastUsedKg: last,
      infos: {
        for (final l in routine.lines) l.exerciseId: ?_infos[l.exerciseId],
      },
    );
    await _persist();
    notifyListeners();
    return true;
  }

  /// Changes the workout in progress, keeps it on the phone and redraws.
  Future<void> update(void Function(WorkoutSession s) change) async {
    final s = _session;
    if (s == null) return;
    change(s);
    notifyListeners();
    await _persist();
  }

  /// Checks the timers; rings when a rest or a hold has just ended.
  Future<void> tick() async {
    final s = _session;
    if (s == null) return;
    final t = now();
    final endedAt = s.phase == SessionPhase.rest ? s.restEndsAt : s.holdEndsAt;
    final event = s.tick(t);
    if (event == TickEvent.none) return;
    notifyListeners();
    await _persist();
    // Only ring when it ended just now (not after hours away).
    if (endedAt != null && t.difference(endedAt) < const Duration(seconds: 5)) {
      try {
        await device.ring();
      } catch (_) {}
    }
  }

  /// Saves the finished workout. Throws AuthFailure (the workout stays on
  /// the phone, so it can be tried again).
  Future<WorkoutLog> finish() async {
    final s = _session;
    final uid = auth.currentUserId;
    if (s == null || uid == null || s.completedAt == null) {
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
    final log = await repo.saveWorkout(
      routineId: s.routine.id,
      startedAt: s.startedAt,
      completedAt: s.completedAt!,
      sets: s.setsForSaving(),
    );
    _session = null;
    _pictures.clear();
    await store.clear(uid);
    notifyListeners();
    await refresh();
    return log;
  }

  /// "End workout?": nothing is saved.
  Future<void> quit() async {
    final uid = auth.currentUserId;
    _session = null;
    _pictures.clear();
    if (uid != null) await store.clear(uid);
    notifyListeners();
  }

  Future<void> _persist() async {
    final uid = auth.currentUserId;
    final s = _session;
    if (uid == null || s == null) return;
    try {
      await store.write(uid, jsonEncode(s.toJson()));
    } catch (_) {
      // Still works in memory; it just would not survive closing the app.
    }
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
