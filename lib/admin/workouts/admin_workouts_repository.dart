import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/onboarding/domain/onboarding_options.dart';

String _addedBy(String? name) => 'Added by ${name ?? 'a deleted admin'}';

/// The muscle groups a routine line can have (same as the database).
const muscleGroups = [
  'Legs', 'Calves', 'Back', 'Chest', 'Shoulders', 'Biceps', 'Triceps', 'Abs', //
];

/// What an exercise can need besides dumbbells (same as the database).
const otherEquipment = [
  Equipments.bodyweight, 'assisted', 'band', 'barbell', 'bosu ball', //
  'cable', 'elliptical machine', 'ez barbell', 'hammer', 'kettlebell',
  'leverage machine', 'medicine ball', 'olympic barbell',
  'resistance band', 'roller', 'rope', 'skierg machine', 'sled machine',
  'smith machine', 'stability ball', 'stationary bike', 'stepmill machine',
  'tire', 'trap bar', 'upper body ergometer', 'weighted', 'wheel roller',
];

/// Every equipment choice: its code ('1' and '2' = dumbbells) and label.
final equipmentChoices = [
  (Equipments.bodyweight, 'Bodyweight'),
  ('1', '1 dumbbell'),
  ('2', '2 dumbbells'),
  for (final e in otherEquipment.skip(1)) (e, capital(e)),
];

const bodyParts = [
  'back', 'cardio', 'chest', 'lower arms', 'lower legs', 'neck', //
  'shoulders', 'upper arms', 'upper legs', 'waist',
];

const targetMuscles = [
  'abductors', 'abs', 'adductors', 'biceps', 'calves', //
  'cardiovascular system', 'delts', 'forearms', 'glutes', 'hamstrings',
  'lats', 'levator scapulae', 'pectorals', 'quads', 'serratus anterior',
  'spine', 'traps', 'triceps', 'upper back',
];

/// "smith machine" → "Smith machine".
String capital(String s) => switch (s) {
  'ez barbell' => 'EZ barbell',
  '' => '',
  _ => s[0].toUpperCase() + s.substring(1),
};

/// "Bodyweight", "Cable", "1 dumbbell", "2 dumbbells".
String equipmentText(String equipment, int? dumbbells) => switch (dumbbells) {
  null => capital(equipment),
  1 => '1 dumbbell',
  _ => '$dumbbells dumbbells',
};

/// How much of an exercise: "8–10 reps each leg", "30–45 seconds".
@immutable
class Target {
  const Target(this.min, this.max, {this.seconds = false, this.perSide});
  final int min;
  final int max;

  /// A hold; otherwise reps.
  final bool seconds;

  /// 'leg', 'side' or 'arm'; only for reps.
  final String? perSide;

  Map<String, dynamic> toJson() => {
    'target_min': min,
    'target_max': max,
    'unit': seconds ? 'seconds' : 'reps',
    'per_side': perSide,
  };

  factory Target.fromJson(Map<String, dynamic> j) => Target(
    (j['target_min'] as num).toInt(),
    (j['target_max'] as num).toInt(),
    seconds: j['unit'] == 'seconds',
    perSide: j['per_side'] as String?,
  );
}

/// An exercise in the list and on its page.
class AdminExercise {
  const AdminExercise({
    required this.id,
    required this.name,
    this.equipment = Equipments.bodyweight,
    this.dumbbells,
    this.bodyPart,
    this.target,
    this.muscles = const [],
    this.routineCount = 0,
    this.ruleCount = 0,
    this.painAreas = const [],
    this.addedBy,
    required this.version,
  });

  final int id;
  final String name;

  /// 'bodyweight', 'dumbbell', 'cable' …
  final String equipment;

  /// 1 or 2; null = not a dumbbell exercise.
  final int? dumbbells;

  /// Null = not filled in.
  final String? bodyPart;
  final String? target;

  /// The groups it has in the routines that use it.
  final List<String> muscles;
  final int routineCount;

  /// Pain areas with a safety rule.
  final int ruleCount;

  /// The pain areas it is removed or replaced for, in the usual order.
  final List<String> painAreas;
  final String? addedBy;

  /// When it was last saved, exactly as the database wrote it. Sent back on
  /// saving, so another admin's change is never overwritten.
  final String version;

  String get equipmentLabel => equipmentText(equipment, dumbbells);
  String get addedByText => _addedBy(addedBy);
}

/// A routine's name and place, where another one is mentioned.
@immutable
class RoutineRef {
  const RoutineRef({
    required this.id,
    required this.level,
    required this.equipment,
    required this.number,
    this.title,
  });

  final int id;
  final String level;
  final String equipment;
  final int number;
  final String? title;

  /// "Routine 2".
  String get short => 'Routine $number';
  String get plan =>
      '${labelOf(FitnessLevels.all, level)} • '
      '${equipment == Equipments.bodyweight ? 'Bodyweight' : 'Dumbbells'}';

  /// "Beginner • Bodyweight • Routine 1".
  String get full => '$plan • $short';
}

enum SafetyAction { allow, replace, remove }

/// What a user with one pain area gets instead of an exercise.
@immutable
class SafetyRule {
  const SafetyRule(
    this.area,
    this.action, {
    this.replacementId,
    this.replacementName,
    this.target,
  });

  final String area;
  final SafetyAction action;

  /// Only for replace.
  final int? replacementId;
  final String? replacementName;
  final Target? target;
}

/// A file an admin picked, not online yet.
class PictureFile {
  const PictureFile._(this.bytes, this.type);

  /// Null when it is not a JPG, PNG, WebP or GIF. The file's own first bytes
  /// decide, not its name.
  static PictureFile? of(Uint8List b) {
    bool has(int at, String text) =>
        b.length >= at + text.length &&
        String.fromCharCodes(b, at, at + text.length) == text;
    final type = switch (null) {
      _ when has(0, 'GIF8') => 'gif',
      _ when has(0, '\u0089PNG') => 'png',
      _ when has(0, '\u00ff\u00d8\u00ff') => 'jpg',
      _ when has(0, 'RIFF') && has(8, 'WEBP') => 'webp',
      _ => null,
    };
    return type == null ? null : PictureFile._(b, type);
  }

  /// 5 MB, the same limit as the online folder.
  static const maxBytes = 5 * 1024 * 1024;

  final Uint8List bytes;

  /// gif, png, jpg or webp.
  final String type;
}

/// An exercise's picture: an admin's own one, else the dataset's
/// ([original], © Gym visual) unless an admin removed it.
class ExercisePictures {
  const ExercisePictures({
    this.original,
    this.own,
    this.credit,
    this.hidden = false,
  });

  /// Never changed or deleted, so it can come back.
  final String? original;
  final String? own;

  /// Who made the own picture.
  final String? credit;
  final bool hidden;
}

/// How the picture is saved.
class PictureInput {
  const PictureInput({
    this.file,
    this.own,
    this.credit,
    this.hidden = false,
    this.before,
  });

  /// A new own picture; it goes online when the exercise is saved.
  final PictureFile? file;

  /// The own picture that stays.
  final String? own;
  final String? credit;
  final bool hidden;

  /// The own picture until now; deleted when it is no longer used.
  final String? before;
}

/// An exercise's page.
class ExerciseDetails {
  const ExerciseDetails(
    this.exercise, {
    this.routines = const [],
    this.replacementFor = const [],
    this.rules = const [],
    this.otherMuscles = const [],
    this.steps = const [],
    this.pictures = const ExercisePictures(),
  });

  final AdminExercise exercise;
  final List<RoutineRef> routines;

  /// Exercises whose safety filter gives this one instead.
  final List<String> replacementFor;
  final List<SafetyRule> rules;
  final List<String> otherMuscles;

  /// How to do it; empty = no how-to yet.
  final List<String> steps;

  final ExercisePictures pictures;
}

class ExerciseInput {
  const ExerciseInput({
    required this.name,
    this.equipment = Equipments.bodyweight,
    this.dumbbells,
    this.bodyPart,
    this.target,
    this.otherMuscles = const [],
    this.steps = const [],
    required this.rules,
    this.picture = const PictureInput(),
  });
  final String name;
  final String equipment;

  /// Only (and always) for equipment 'dumbbell'.
  final int? dumbbells;
  final String? bodyPart;
  final String? target;
  final List<String> otherMuscles;
  final List<String> steps;
  final List<SafetyRule> rules;
  final PictureInput picture;
}

/// A routine in the list and on its page.
class AdminRoutine extends RoutineRef {
  const AdminRoutine({
    required super.id,
    required super.level,
    required super.equipment,
    required super.number,
    super.title,
    this.restSeconds = 30,
    this.exerciseCount = 0,
    this.setCount = 0,
    this.shown = false,
    this.addedBy,
    required this.version,
  });

  final int restSeconds;
  final int exerciseCount;
  final int setCount;

  /// It has days, so users get it.
  final bool shown;
  final String? addedBy;
  final String version;

  String get name => title ?? short;
  String get addedByText => _addedBy(addedBy);
}

/// One exercise of a routine.
class RoutineItem {
  const RoutineItem({
    required this.exerciseId,
    required this.name,
    this.equipment = Equipments.bodyweight,
    this.dumbbells,
    required this.muscle,
    required this.sets,
    required this.target,
  });

  final int exerciseId;
  final String name;
  final String equipment;
  final int? dumbbells;
  final String muscle;
  final int sets;
  final Target target;
}

class RoutineDetails {
  const RoutineDetails(this.routine, this.items);
  final AdminRoutine routine;
  final List<RoutineItem> items;
}

/// One day of a plan: "3 days a week, Day 1", and who has it.
@immutable
class PlanDay {
  const PlanDay(this.plan, this.day, this.routine);

  /// Days per week, 3 to 7.
  final int plan;

  /// 1 to 7.
  final int day;

  /// Null = rest day.
  final RoutineRef? routine;
}

class RoutineInput {
  const RoutineInput({
    this.title,
    required this.level,
    required this.equipment,
    required this.restSeconds,
    required this.items,
    required this.days,
  });

  final String? title;
  final String level;
  final String equipment;
  final int restSeconds;
  final List<RoutineItem> items;

  /// The days it gets, as the admin saw them ([PlanDay.routine] = who had
  /// the day), so another admin's change of the days is noticed.
  final List<PlanDay> days;
}

/// One page of a list, and how many match in all.
class PageOf<T> {
  const PageOf(this.rows, this.total);
  final List<T> rows;
  final int total;
}

/// Search, page and filters of one list. Filters by name; missing = all.
@immutable
class ListQuery {
  const ListQuery({
    this.search = '',
    this.filters = const {},
    this.pageSize = 10,
    this.page = 0,
  });

  final String search;
  final Map<String, String> filters;
  final int pageSize;

  /// 0 = the first page.
  final int page;

  bool get hasFilters => search.trim().isNotEmpty || filters.isNotEmpty;

  /// A yes / no filter.
  bool? yes(String name) => switch (filters[name]) {
    'yes' => true,
    'no' => false,
    _ => null,
  };

  ListQuery onPage(int page) => ListQuery(
    search: search,
    filters: filters,
    pageSize: pageSize,
    page: page,
  );

  /// Back to the first page.
  ListQuery change({String? search, int? pageSize}) => ListQuery(
    search: search ?? this.search,
    filters: filters,
    pageSize: pageSize ?? this.pageSize,
  );

  ListQuery filter(String name, String? value) => ListQuery(
    search: search,
    filters: {...filters, name: ?value}
      ..removeWhere((k, _) => k == name && value == null),
    pageSize: pageSize,
  );
}

/// The Workouts page's server calls. Every method throws an AuthFailure
/// with plain words when it fails.
abstract class AdminWorkoutsRepository {
  /// Filters: equipment (one of [equipmentChoices] or 'no_dumbbell'), body,
  /// muscle, used, safety (a pain area, or 'no' = no rule at all).
  Future<PageOf<AdminExercise>> exercises(ListQuery query);

  /// Null when it no longer exists.
  Future<ExerciseDetails?> exercise(int id);

  /// [old] null = a new one. Refused when someone else changed [old].
  Future<void> saveExercise(AdminExercise? old, ExerciseInput input);

  /// [ownPicture] is deleted with it.
  Future<void> deleteExercise(int id, {String? ownPicture});

  /// A picture or GIF of an exercise.
  Future<Uint8List> picture(String path);

  /// Filters: level, equipment, shown.
  Future<PageOf<AdminRoutine>> routines(ListQuery query);
  Future<RoutineDetails?> routine(int id);

  /// The 5 plans (3 to 7 days a week) of a level and equipment, 7 days each.
  Future<List<PlanDay>> days(String level, String equipment);
  Future<void> saveRoutine(AdminRoutine? old, RoutineInput input);
  Future<void> deleteRoutine(int id);
}

/// admin_app.dart gives the real one; tests give a pretend one.
final adminWorkoutsRepositoryProvider = Provider<AdminWorkoutsRepository>(
  (ref) => throw UnimplementedError('Set adminWorkoutsRepositoryProvider'),
);

/// What the page shows; kept while an exercise or routine is open.
@immutable
class WorkoutsView {
  const WorkoutsView({
    this.routines = false,
    this.exerciseQuery = const ListQuery(),
    this.routineQuery = const ListQuery(),
  });

  /// The Routines button is chosen; otherwise Exercises.
  final bool routines;
  final ListQuery exerciseQuery;
  final ListQuery routineQuery;

  ListQuery get query => routines ? routineQuery : exerciseQuery;
}

final workoutsViewProvider =
    NotifierProvider<WorkoutsViewNotifier, WorkoutsView>(
      WorkoutsViewNotifier.new,
    );

class WorkoutsViewNotifier extends Notifier<WorkoutsView> {
  @override
  WorkoutsView build() => const WorkoutsView();

  void show({required bool routines}) => state = WorkoutsView(
    routines: routines,
    exerciseQuery: state.exerciseQuery,
    routineQuery: state.routineQuery,
  );

  /// The chosen list's search, filters and page.
  void set(ListQuery q) => state = WorkoutsView(
    routines: state.routines,
    exerciseQuery: state.routines ? state.exerciseQuery : q,
    routineQuery: state.routines ? q : state.routineQuery,
  );
}
