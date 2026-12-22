/// The Workout Library (tweak 3; Allen, 2026-12-22): every exercise, to look
/// at only.
library;

/// The library's cards, in the order shown. The exercises without a body
/// part (our own 14) are only under All (Allen).
enum LibraryGroup {
  all('All', null),
  back('Back', {'back'}),
  cardio('Cardio', {'cardio'}),
  chest('Chest', {'chest'}),
  arms('Arms', {'upper arms', 'lower arms'}),
  neck('Neck', {'neck'}),
  legs('Legs', {'upper legs', 'lower legs'}),
  waist('Waist', {'waist'}),
  shoulders('Shoulders', {'shoulders'});

  const LibraryGroup(this.label, this.bodyParts);
  final String label;

  /// Null = every exercise.
  final Set<String>? bodyParts;

  bool has(LibraryExercise e) =>
      bodyParts == null || bodyParts!.contains(e.bodyPart);
}

/// One row of the library.
class LibraryExercise {
  LibraryExercise({
    required this.id,
    required this.name,
    this.bodyPart,
    this.mainMuscle,
    this.equipment,
    this.thumbnail,
  });

  final int id;
  final String name;
  final String? bodyPart;
  final String? mainMuscle;
  final String? equipment;

  /// Small still picture, by the same rule as the big one.
  final String? thumbnail;

  factory LibraryExercise.fromDb(Map<String, Object?> r) => LibraryExercise(
    id: (r['id'] as num).toInt(),
    name: r['name'] as String,
    bodyPart: r['body_part'] as String?,
    mainMuscle: r['target_muscle'] as String?,
    equipment: r['equipment'] as String?,
    thumbnail:
        r['own_picture_path'] as String? ??
        (r['picture_hidden'] == true ? null : r['image_path'] as String?),
  );

  /// "Glutes • Barbell".
  String get about => [
    for (final t in [mainMuscle, equipment])
      if (t != null) capital(t),
  ].join(' • ');

  static String capital(String t) =>
      t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

  /// Small letters, and only a space between words: "Push-up" -> "push up".
  static String _plain(String t) =>
      t.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ');

  late final String _words = _plain(name);
  late final String _joined = _words.replaceAll(' ', '');

  /// Every typed word is in the name; "pushup" also finds "Push-up".
  bool matches(String typed) {
    final t = _plain(typed).trim();
    return t.split(' ').every(_words.contains) ||
        _joined.contains(t.replaceAll(' ', ''));
  }
}

/// Every exercise, A to Z.
class ExerciseLibrary {
  ExerciseLibrary(Iterable<LibraryExercise> exercises)
    : exercises = [...exercises]
        ..sort((a, b) {
          final c = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          return c != 0 ? c : a.id.compareTo(b.id);
        });

  final List<LibraryExercise> exercises;

  List<LibraryExercise> of(
    LibraryGroup group, {
    String search = '',
    String? equipment,
  }) => [
    for (final e in exercises)
      if (group.has(e) &&
          (equipment == null || e.equipment == equipment) &&
          e.matches(search))
        e,
  ];

  /// The equipment used in [group] with its number of exercises, most first.
  List<(String, int)> equipmentOf(LibraryGroup group) {
    final n = <String, int>{};
    for (final e in of(group)) {
      final q = e.equipment;
      if (q != null) n[q] = (n[q] ?? 0) + 1;
    }
    return [for (final x in n.entries) (x.key, x.value)]..sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  }
}
