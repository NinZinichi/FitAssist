import '../../../core/utils/dumbbell_plates.dart';
import 'exercise_info.dart';
import 'workout_models.dart';
import 'workout_rules.dart';

/// One set to do: which exercise (by its place in this session's order)
/// and which set of it.
class SessionStep {
  const SessionStep(this.line, this.order, this.setNumber);

  final RoutineLine line;

  /// 1-based place of the exercise in this session's order (saved as the
  /// set's "position").
  final int order;
  final int setNumber;

  String get key => '${line.id}:$setNumber';
}

enum SessionPhase { set, rest }

/// What a tick found.
enum TickEvent { none, restEnded, holdEnded }

/// A workout in progress: one set per screen -> Next -> rest -> ...
/// Kept on the phone after every change, so closing the app, the PIN
/// screen or a phone call does not lose it. Timers go by real time
/// (end times), so coming back after 20 s shows 10 s left.
class WorkoutSession {
  WorkoutSession({
    required this.routine,
    required this.order,
    required this.startedAt,
    this.dumbbells = const [],
    this.plates = const [],
    Map<int, double>? lastUsedKg,
    this.stepIndex = 0,
    this.phase = SessionPhase.set,
    this.restEndsAt,
    this.holdEndsAt,
    this.holdSeconds,
    this.completedAt,
    this.pausedAt,
    this.infos = const {},
    Map<String, int>? values,
    Map<String, double>? kgs,
    Set<String>? done,
  }) : lastUsedKg = lastUsedKg ?? {},
       values = values ?? {},
       kgs = kgs ?? {},
       done = done ?? {} {
    steps = [
      for (var i = 0; i < order.length; i++)
        for (var s = 1; s <= routine.lines[order[i]].sets; s++)
          SessionStep(routine.lines[order[i]], i + 1, s),
    ];
  }

  /// The routine as it was when the workout started.
  final Routine routine;

  /// This session's exercise order (indexes into routine.lines). The drag
  /// handles change it for this session only.
  final List<int> order;

  /// Real start: when the first set opened.
  final DateTime startedAt;
  final List<double> dumbbells;

  /// Adjustable dumbbells: the plates owned (empty = fixed dumbbells).
  final List<Plate> plates;

  bool get adjustable => plates.isNotEmpty;

  /// Weights that can be picked on [line] (kg), lightest first: the own
  /// dumbbells, or every weight the plates make for this many dumbbells.
  List<double> optionsFor(RoutineLine line) => adjustable
      ? DumbbellPlates.weights(plates, line.dumbbellCount ?? 1)
      : dumbbells;

  /// Adjustable: the plates on one end for set [s], e.g. [2, 1.25].
  List<double>? platesFor(SessionStep s) {
    final kg = kgFor(s);
    if (!adjustable || kg == null) return null;
    return DumbbellPlates.perEnd(plates, s.line.dumbbellCount ?? 1, kg);
  }

  /// Dumbbell used last time per exercise id.
  final Map<int, double> lastUsedKg;

  late final List<SessionStep> steps;
  int stepIndex;
  SessionPhase phase;
  DateTime? restEndsAt;

  /// A hold countdown that is running ends at this time.
  DateTime? holdEndsAt;

  /// Length of the running hold.
  int? holdSeconds;

  /// When Finish was tapped (Workout Complete); kept if saving must be
  /// tried again.
  DateTime? completedAt;

  /// Since when the how-to card is open; the timers stand still (Allen,
  /// 2026-12-22). The workout's own minutes keep counting.
  DateTime? pausedAt;

  /// Picture, steps and muscles by exercise id, as at the start.
  final Map<int, ExerciseInfo> infos;

  /// Reps or seconds per set (key = SessionStep.key).
  final Map<String, int> values;
  final Map<String, double> kgs;

  /// Sets confirmed with Next.
  final Set<String> done;

  SessionStep get step => steps[stepIndex];
  bool get isLastStep => stepIndex == steps.length - 1;
  bool get isFirstStep => stepIndex == 0;
  bool get holdRunning => holdEndsAt != null;
  int get exerciseCount => order.length;

  /// Reps shown on a reps set (pre-filled with the top of the range).
  int repsFor(SessionStep s) => values[s.key] ?? s.line.prefill;

  /// Seconds held on a hold set, or null when not held yet.
  int? heldFor(SessionStep s) => s.line.isHold ? values[s.key] : null;

  /// Dumbbell for a set: chosen on this set, else the one chosen on the
  /// set before (same exercise), else last time's, else the lightest.
  double? kgFor(SessionStep s) {
    if (!s.line.usesDumbbell) return null;
    final own = kgs[s.key];
    if (own != null) return own;
    for (var n = s.setNumber - 1; n >= 1; n--) {
      final before = kgs['${s.line.id}:$n'];
      if (before != null) return before;
    }
    return WorkoutRules.defaultDumbbell(
      optionsFor(s.line),
      lastUsedKg[s.line.exerciseId],
    );
  }

  /// Next works on a reps set at once; a hold must be held first.
  bool get canGoNext =>
      phase == SessionPhase.set &&
      !holdRunning &&
      (!step.line.isHold || values[step.key] != null);

  void setReps(int reps) {
    values[step.key] = reps.clamp(1, WorkoutRules.maxReps);
  }

  void setKg(double kg) {
    if (optionsFor(step.line).contains(kg)) kgs[step.key] = kg;
  }

  // ---------- pause (how-to card open) ----------

  void pause(DateTime now) => pausedAt ??= now;

  /// The timers go on from the same second.
  void resume(DateTime now) {
    final since = pausedAt;
    if (since == null) return;
    pausedAt = null;
    final away = now.difference(since);
    if (away.isNegative) return;
    restEndsAt = restEndsAt?.add(away);
    holdEndsAt = holdEndsAt?.add(away);
  }

  int _secondsLeft(DateTime? end, DateTime now) {
    if (end == null) return 0;
    final ms = end.difference(pausedAt ?? now).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  // ---------- holds ----------

  void startHold(DateTime now) {
    final seconds = step.line.prefill;
    values.remove(step.key);
    holdSeconds = seconds;
    holdEndsAt = now.add(Duration(seconds: seconds));
  }

  int holdRemaining(DateTime now) => _secondsLeft(holdEndsAt, now);

  /// "Stop" before the end: the seconds really held are saved (at least 1).
  void stopHold(DateTime now) {
    final total = holdSeconds;
    if (holdEndsAt == null || total == null) return;
    final held = total - holdRemaining(now);
    values[step.key] = held.clamp(1, total);
    holdEndsAt = null;
    holdSeconds = null;
  }

  /// "Start over" after a hold.
  void clearHold() {
    values.remove(step.key);
    holdEndsAt = null;
    holdSeconds = null;
  }

  // ---------- moving ----------

  /// Confirms the set. Returns true when it was the last set (Workout
  /// Complete). Otherwise goes to the rest timer, or straight to the next
  /// set when that one was already done (after "Previous set").
  bool next(DateTime now) {
    if (!canGoNext) return false;
    final s = step;
    if (!s.line.isHold) values[s.key] = repsFor(s);
    final kg = kgFor(s);
    if (kg != null) kgs[s.key] = kg;
    done.add(s.key);
    if (isLastStep) {
      completedAt ??= now;
      return true;
    }
    stepIndex++;
    if (done.contains(step.key)) {
      phase = SessionPhase.set;
    } else {
      phase = SessionPhase.rest;
      restEndsAt = now.add(Duration(seconds: routine.restSeconds));
    }
    return false;
  }

  /// "‹ Previous set": back one set to change its number.
  void previous() {
    if (isFirstStep) return;
    holdEndsAt = null;
    holdSeconds = null;
    phase = SessionPhase.set;
    restEndsAt = null;
    stepIndex--;
  }

  int restRemaining(DateTime now) => _secondsLeft(restEndsAt, now);

  void addRest() {
    if (phase == SessionPhase.rest && restEndsAt != null) {
      restEndsAt = restEndsAt!.add(WorkoutRules.restExtra);
    }
  }

  void skipRest() {
    phase = SessionPhase.set;
    restEndsAt = null;
  }

  /// Checks the timers. A finished rest opens the next set; a finished
  /// hold saves the full time.
  TickEvent tick(DateTime now) {
    if (pausedAt != null) return TickEvent.none;
    if (phase == SessionPhase.rest && restEndsAt != null) {
      if (!now.isBefore(restEndsAt!)) {
        skipRest();
        return TickEvent.restEnded;
      }
    } else if (holdEndsAt != null && !now.isBefore(holdEndsAt!)) {
      values[step.key] = holdSeconds ?? step.line.prefill;
      holdEndsAt = null;
      holdSeconds = null;
      return TickEvent.holdEnded;
    }
    return TickEvent.none;
  }

  /// Every confirmed set, as save_workout() wants them.
  List<Map<String, Object?>> setsForSaving() => [
    for (final s in steps)
      if (done.contains(s.key))
        {
          'position': s.order,
          'set_number': s.setNumber,
          'routine_exercise_id': s.line.id,
          'actual_value': values[s.key],
          'dumbbell_kg': s.line.usesDumbbell ? kgs[s.key] : null,
          if (adjustable && s.line.usesDumbbell) 'plates_per_end': platesFor(s),
        },
  ];

  // ---------- kept on the phone ----------

  Map<String, Object?> toJson() => {
    'routine': routine.toJson(),
    'order': order,
    'started_at': startedAt.toUtc().toIso8601String(),
    'dumbbells': dumbbells,
    'plates': [for (final p in plates) p.toJson()],
    'last_used_kg': {for (final e in lastUsedKg.entries) '${e.key}': e.value},
    'step_index': stepIndex,
    'phase': phase.name,
    'rest_ends_at': restEndsAt?.toUtc().toIso8601String(),
    'hold_ends_at': holdEndsAt?.toUtc().toIso8601String(),
    'hold_seconds': holdSeconds,
    'completed_at': completedAt?.toUtc().toIso8601String(),
    'paused_at': pausedAt?.toUtc().toIso8601String(),
    'infos': {for (final e in infos.entries) '${e.key}': e.value.toJson()},
    'values': values,
    'kgs': kgs,
    'done': done.toList(),
  };

  static DateTime? _time(Object? v) =>
      v == null ? null : DateTime.parse(v as String).toUtc();

  factory WorkoutSession.fromJson(Map<String, Object?> j) {
    final routine = Routine.fromJson(
      (j['routine'] as Map).cast<String, Object?>(),
    );
    final session = WorkoutSession(
      routine: routine,
      order: [for (final o in (j['order'] as List)) (o as num).toInt()],
      startedAt: _time(j['started_at'])!,
      dumbbells: [
        for (final d in (j['dumbbells'] as List? ?? const []))
          (d as num).toDouble(),
      ],
      plates: [
        for (final p in (j['plates'] as List? ?? const []))
          Plate.fromJson((p as Map).cast<String, Object?>()),
      ],
      lastUsedKg: {
        for (final e in ((j['last_used_kg'] as Map?) ?? const {}).entries)
          int.parse(e.key as String): (e.value as num).toDouble(),
      },
      stepIndex: (j['step_index'] as num).toInt(),
      phase: SessionPhase.values.byName(j['phase'] as String),
      restEndsAt: _time(j['rest_ends_at']),
      holdEndsAt: _time(j['hold_ends_at']),
      holdSeconds: (j['hold_seconds'] as num?)?.toInt(),
      completedAt: _time(j['completed_at']),
      pausedAt: _time(j['paused_at']),
      infos: {
        for (final e in ((j['infos'] as Map?) ?? const {}).entries)
          int.parse(e.key as String): ExerciseInfo.fromJson(
            (e.value as Map).cast<String, Object?>(),
          ),
      },
      values: {
        for (final e in ((j['values'] as Map?) ?? const {}).entries)
          e.key as String: (e.value as num).toInt(),
      },
      kgs: {
        for (final e in ((j['kgs'] as Map?) ?? const {}).entries)
          e.key as String: (e.value as num).toDouble(),
      },
      done: {for (final d in (j['done'] as List? ?? const [])) d as String},
    );
    if (session.stepIndex < 0 || session.stepIndex >= session.steps.length) {
      throw const FormatException('Saved workout does not fit its routine');
    }
    return session;
  }
}
