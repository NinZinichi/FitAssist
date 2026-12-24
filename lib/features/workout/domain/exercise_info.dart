/// Must be shown with every picture of the exercise dataset (its license),
/// and never with an admin's own picture.
const pictureCredit = '© Gym visual — https://gymvisual.com/';

/// How an exercise is done: its picture, steps and muscles (tweak 4).
class ExerciseInfo {
  const ExerciseInfo({
    this.picture,
    this.thumbnail,
    this.credit,
    this.steps = const [],
    this.mainMuscle,
    this.otherMuscles = const [],
  });

  /// Its place in the private online picture folder; null = no picture.
  final String? picture;

  /// Still picture for the routine list, by the same rule.
  final String? thumbnail;

  /// The line under the picture; null = nothing to say.
  final String? credit;
  final List<String> steps;
  final String? mainMuscle;
  final List<String> otherMuscles;

  /// Without a picture and steps there is nothing to open.
  bool get hasHowTo => picture != null || steps.isNotEmpty;

  static List<String> _list(Object? v) => [
    for (final x in (v as List? ?? const [])) '$x',
  ];

  /// A row of the exercises table. The own picture wins, then nothing when
  /// an admin took the picture away, then the dataset's.
  factory ExerciseInfo.fromDb(Map<String, Object?> r) {
    final own = r['own_picture_path'] as String?;
    final by = r['picture_credit'] as String?;
    final original = r['picture_hidden'] == true
        ? null
        : r['gif_path'] as String?;
    return ExerciseInfo(
      picture: own ?? original,
      thumbnail:
          own ??
          (r['picture_hidden'] == true ? null : r['image_path'] as String?),
      credit: own != null
          ? (by == null ? null : 'Picture by $by')
          : (original == null ? null : pictureCredit),
      steps: _list(r['instruction_steps']),
      mainMuscle: r['target_muscle'] as String?,
      otherMuscles: _list(r['secondary_muscles']),
    );
  }

  /// Kept with the workout in progress, so the steps work without internet.
  Map<String, Object?> toJson() => {
    'picture': picture,
    'thumbnail': thumbnail,
    'credit': credit,
    'steps': steps,
    'main_muscle': mainMuscle,
    'other_muscles': otherMuscles,
  };

  factory ExerciseInfo.fromJson(Map<String, Object?> j) => ExerciseInfo(
    picture: j['picture'] as String?,
    thumbnail: j['thumbnail'] as String?,
    credit: j['credit'] as String?,
    steps: _list(j['steps']),
    mainMuscle: j['main_muscle'] as String?,
    otherMuscles: _list(j['other_muscles']),
  );
}
