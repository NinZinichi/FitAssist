import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:fitassist/admin/workouts/admin_workouts_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// Pretend exercises and routines (made-up TEST ones): no server.
class FakeAdminWorkouts implements AdminWorkoutsRepository {
  final exercises_ = <AdminExercise>[
    _exercise(1, 'TEST Squat', muscles: ['Legs'], routines: 1),
    _exercise(2, 'TEST Plank', muscles: ['Abs'], addedBy: 'Ana Cruz'),
    _exercise(3, 'TEST Curl', dumbbells: 2, muscles: ['Biceps'], routines: 1),
    _exercise(4, 'TEST Bridge', addedBy: null),
    _exercise(
      5,
      'TEST Pulldown',
      equipment: 'cable',
      bodyPart: 'back',
      rules: 3,
      pains: ['back', 'arms'],
    ),
  ];

  static AdminExercise _exercise(
    int id,
    String name, {
    String? equipment,
    String? bodyPart,
    int? dumbbells,
    List<String> muscles = const [],
    int routines = 0,
    int rules = 0,
    List<String> pains = const [],
    String? addedBy = 'admin',
  }) => AdminExercise(
    id: id,
    name: name,
    equipment: equipment ?? (dumbbells == null ? 'bodyweight' : 'dumbbell'),
    bodyPart: bodyPart,
    dumbbells: dumbbells,
    muscles: muscles,
    routineCount: routines,
    ruleCount: rules,
    painAreas: pains,
    addedBy: addedBy,
    version: 'v1',
  );

  static AdminRoutine _routine(
    int id,
    int number, {
    String equipment = 'bodyweight',
    String? title,
    bool shown = false,
  }) => AdminRoutine(
    id: id,
    level: 'beginner',
    equipment: equipment,
    number: number,
    title: title,
    shown: shown,
    exerciseCount: 1,
    setCount: 3,
    addedBy: 'admin',
    version: 'v1',
  );

  final routines_ = <AdminRoutine>[
    _routine(11, 1, shown: true),
    _routine(12, 1, equipment: 'dumbbells', title: 'TEST Arms', shown: true),
    _routine(13, 2, title: 'TEST Saved only'),
  ];

  /// Beginner: every plan's first days belong to its Routine 1.
  AdminRoutine _owner(String equipment) =>
      equipment == 'bodyweight' ? routines_[0] : routines_[1];

  final rules = <int, List<SafetyRule>>{};
  List<String> replacementFor = const [];

  AuthFailure? failure;
  ListQuery? lastExercises;
  ListQuery? lastRoutines;
  ExerciseInput? savedExercise;
  RoutineInput? savedRoutine;
  final deleted = <int>[];
  int actions = 0;

  void _check() {
    if (failure != null) throw failure!;
  }

  void _act() {
    actions++;
    _check();
  }

  static PageOf<T> _page<T>(List<T> all, ListQuery q) => PageOf(
    all.skip(q.page * q.pageSize).take(q.pageSize).toList(),
    all.length,
  );

  static bool _named(String name, ListQuery q) =>
      name.toLowerCase().contains(q.search.trim().toLowerCase());

  @override
  Future<PageOf<AdminExercise>> exercises(ListQuery q) async {
    lastExercises = q;
    _check();
    final e = q.filters['equipment'];
    return _page([
      for (final x in exercises_)
        if (_named(x.name, q) &&
            (e == null ||
                e == x.equipment ||
                e == '${x.dumbbells}' ||
                (e == 'no_dumbbell' && x.dumbbells == null)) &&
            (q.filters['body'] == null || q.filters['body'] == x.bodyPart) &&
            (q.filters['safety'] == null ||
                x.painAreas.contains(q.filters['safety']) ||
                (q.filters['safety'] == 'no' && x.ruleCount == 0)) &&
            (q.yes('used') == null || q.yes('used') == x.routineCount > 0))
          x,
    ], q);
  }

  @override
  Future<ExerciseDetails?> exercise(int id) async {
    _check();
    final e = exercises_.where((x) => x.id == id).firstOrNull;
    return e == null
        ? null
        : ExerciseDetails(
            e,
            routines: [if (id == 1) routines_[0], if (id == 3) routines_[1]],
            replacementFor: replacementFor,
            rules: rules[id] ?? const [],
            otherMuscles: [
              if (id == 5) ...['biceps', 'delts'],
            ],
            steps: [
              if (id == 5) ...['Sit down.', 'Pull the bar.'],
            ],
            pictures:
                pictures_[id] ??
                ExercisePictures(original: id == 5 ? 'videos/5.gif' : null),
          );
  }

  @override
  Future<void> saveExercise(AdminExercise? old, ExerciseInput d) async {
    _act();
    savedExercise = d;
  }

  @override
  Future<void> deleteExercise(int id, {String? ownPicture}) async {
    _act();
    deletedPicture = ownPicture;
    deleted.add(id);
    exercises_.removeWhere((e) => e.id == id);
  }

  final pictures_ = <int, ExercisePictures>{};
  String? deletedPicture;
  bool pictureWorks = true;
  final picturesAsked = <String>[];

  @override
  Future<Uint8List> picture(String path) async {
    picturesAsked.add(path);
    if (!pictureWorks) throw const AuthFailure(AuthMessages.noInternet);
    // One see-through dot.
    return base64Decode(
      'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
    );
  }

  @override
  Future<PageOf<AdminRoutine>> routines(ListQuery q) async {
    lastRoutines = q;
    _check();
    return _page([
      for (final r in routines_)
        if (_named(r.name, q) &&
            (q.yes('shown') == null || q.yes('shown') == r.shown))
          r,
    ], q);
  }

  @override
  Future<RoutineDetails?> routine(int id) async {
    _check();
    final r = routines_.where((x) => x.id == id).firstOrNull;
    if (r == null) return null;
    RoutineItem item(AdminExercise e, Target t) => RoutineItem(
      exerciseId: e.id,
      name: e.name,
      equipment: e.equipment,
      dumbbells: e.dumbbells,
      muscle: e.muscles.first,
      sets: 3,
      target: t,
    );
    return RoutineDetails(r, [
      if (id == 12)
        item(exercises_[2], const Target(10, 12))
      else ...[
        item(exercises_[0], const Target(8, 10, perSide: 'leg')),
        item(exercises_[1], const Target(30, 45, seconds: true)),
      ],
    ]);
  }

  @override
  Future<List<PlanDay>> days(String level, String equipment) async {
    _check();
    return [
      for (var plan = 3; plan <= 7; plan++)
        for (var day = 1; day <= 7; day++)
          PlanDay(plan, day, day <= plan ? _owner(equipment) : null),
    ];
  }

  @override
  Future<void> saveRoutine(AdminRoutine? old, RoutineInput d) async {
    _act();
    savedRoutine = d;
  }

  @override
  Future<void> deleteRoutine(int id) async {
    _act();
    deleted.add(id);
    routines_.removeWhere((r) => r.id == id);
  }
}
