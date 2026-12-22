import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../core/theme/app_colors.dart';
import '../admin_router.dart';
import '../foods/food_form_parts.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';
import 'exercise_search.dart';
import 'workout_form_parts.dart';

/// One pain area's rule while it is being chosen.
class _Rule {
  _Rule([SafetyRule? r])
    : action = r?.action,
      replacementId = r?.replacementId,
      replacementName = r?.replacementName,
      target = TargetForm(r?.target);

  /// Null = not set.
  SafetyAction? action;
  int? replacementId;
  String? replacementName;
  final TargetForm target;

  bool get ok =>
      action != SafetyAction.replace ||
      (replacementId != null && target.value != null);

  String get state => action == SafetyAction.replace
      ? 'replace $replacementId ${target.state}'
      : '$action';

  SafetyRule? value(String area) => switch (action) {
    null => null,
    SafetyAction.replace => SafetyRule(
      area,
      SafetyAction.replace,
      replacementId: replacementId,
      replacementName: replacementName,
      target: target.value,
    ),
    final a => SafetyRule(area, a),
  };
}

/// One exercise: its name, dumbbells and safety filter. [id] null = Add
/// Exercise.
class ExercisePage extends ConsumerStatefulWidget {
  const ExercisePage({super.key, this.id});
  final int? id;

  @override
  ConsumerState<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends ConsumerState<ExercisePage> {
  final _name = TextEditingController();
  int? _dumbbells;
  final _rules = {for (final a in PainAreas.all) a.value: _Rule()};

  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);
  ExerciseDetails? _old;
  String _opened = '';
  bool _ready = false;
  bool _tried = false;
  bool _busy = false;
  String? _loadError;
  String? _problem;

  bool get _isNew => widget.id == null;
  String get _state => [
    _name.text.trim(),
    _dumbbells,
    for (final r in _rules.values) r.state,
  ].join('\n');
  bool get _changed => _ready && _state != _opened;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      _opened = _state;
      _ready = true;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final r in _rules.values) {
      r.target.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final d = await ref
          .read(adminWorkoutsRepositoryProvider)
          .exercise(widget.id!);
      if (!mounted) return;
      setState(() {
        if (d == null) {
          _loadError = 'This exercise no longer exists.';
          return;
        }
        _old = d;
        _name.text = d.exercise.name;
        _dumbbells = d.exercise.dumbbells;
        for (final r in d.rules) {
          _rules[r.area] = _Rule(r);
        }
        _opened = _state;
        _ready = true;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _edited([String? _]) => setState(() {
    _problem = null;
    _unsaved.any = _changed;
  });

  // ---------- rules of the form ----------

  String? get _nameError {
    final t = _name.text.trim();
    if (t.isEmpty) return 'Enter a name';
    return t.length > 80 ? 'Use at most 80 letters' : null;
  }

  /// Bodyweight routines that use it: then it cannot need a dumbbell.
  List<RoutineRef> get _bodyweightRoutines => _dumbbells == null
      ? const []
      : [
          for (final r in _old?.routines ?? const <RoutineRef>[])
            if (r.equipment == Equipments.bodyweight) r,
        ];

  bool get _formOk =>
      _nameError == null &&
      _bodyweightRoutines.isEmpty &&
      _rules.values.every((r) => r.ok);

  // ---------- save and delete ----------

  void _toList() => context.go(AdminPage.workouts.route);

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _problem = _formOk ? null : 'Check the parts marked in red.';
    });
    if (!_formOk) return;
    final repo = ref.read(adminWorkoutsRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    setState(() => _busy = true);
    try {
      await repo.saveExercise(
        _old?.exercise,
        ExerciseInput(
          name: name,
          dumbbells: _dumbbells,
          rules: [for (final e in _rules.entries) ?e.value.value(e.key)],
        ),
      );
      if (!mounted) return;
      _unsaved.any = false;
      messenger.showSnackBar(
        SnackBar(content: Text('$name was ${_isNew ? 'added' : 'saved'}.')),
      );
      _toList();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = e.message;
      });
      await leaveIfAccessLost(e, auth, messenger);
    }
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(adminWorkoutsRepositoryProvider);
    final d = _old!;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteWorkoutDialog(
        what: 'exercise',
        name: d.exercise.name,
        blocked: exerciseUses(d),
        points: bulletList(const [
          'It can no longer be put in a routine',
          'Its safety filter goes with it',
          'Old workouts stay as they were',
        ]),
        onDelete: () => repo.deleteExercise(d.exercise.id),
      ),
    );
    if (done != true || !mounted) return;
    _unsaved.any = false;
    messenger.showSnackBar(
      SnackBar(content: Text('${d.exercise.name} was deleted.')),
    );
    _toList();
  }

  // ---------- what it shows ----------

  @override
  Widget build(BuildContext context) => WorkoutFormFrame(
    onBack: _toList,
    loadError: _loadError,
    onRetry: () {
      setState(() => _loadError = null);
      _load();
    },
    ready: _ready,
    header: () => WorkoutFormHeader(
      title: _old?.exercise.name ?? 'Add Exercise',
      badges: [?_old?.exercise.addedByText],
      deleteKey: _isNew ? null : const Key('delete-exercise'),
      deleteLabel: 'Delete Exercise',
      onDelete: _busy ? null : _delete,
    ),
    left: () => [_exerciseCard(), if (!_isNew) _usedCard()],
    right: () => [_safetyCard()],
    problem: _problem,
    saveKey: const Key('save-exercise'),
    saveLabel: _isNew ? 'Add Exercise' : 'Save Changes',
    busy: _busy,
    onSave: _isNew || _changed ? _save : null,
  );

  Widget _exerciseCard() {
    final old = _old;
    final wrong = _bodyweightRoutines;
    return FormCard('Exercise', [
      LabeledField(
        label: 'Name',
        controller: _name,
        fieldKey: const Key('exercise-name'),
        error: _tried ? _nameError : null,
        onChanged: _edited,
      ),
      ChoiceRow<int?>(
        name: 'dumbbells',
        value: _dumbbells,
        choices: const [
          (null, 'Bodyweight'),
          (1, '1 dumbbell'),
          (2, '2 dumbbells'),
        ],
        onChanged: (v) {
          _dumbbells = v;
          // A bodyweight exercise never gets a dumbbell replacement, and
          // the picked one may be one: pick again.
          if (v == null) {
            for (final r in _rules.values) {
              if (r.replacementId != null) {
                r.replacementId = null;
                r.replacementName = null;
              }
            }
          }
          _edited();
        },
      ),
      if (wrong.isNotEmpty)
        Text(
          'It cannot need a dumbbell while these bodyweight routines use it:\n'
          '${bulletList(wrong.map((r) => r.full))}',
          key: const Key('in-bodyweight'),
          style: const TextStyle(color: AppColors.error, fontSize: 13),
        )
      else if (old != null &&
          old.exercise.dumbbells != _dumbbells &&
          old.routines.isNotEmpty)
        WarningText(
          'This changes for users in ${old.routines.length} '
          'routine${old.routines.length == 1 ? '' : 's'}.',
        ),
    ]);
  }

  Widget _usedCard() {
    final d = _old!;
    return FormCard('Used in', [
      Text(
        d.routines.isEmpty
            ? 'No routine uses it.'
            : bulletList(d.routines.map((r) => r.full)),
        style: adminMuted,
      ),
      if (d.replacementFor.isNotEmpty)
        Text(
          'Safety filter replacement for:\n${bulletList(d.replacementFor)}',
          style: adminMuted,
        ),
    ]);
  }

  Widget _safetyCard() => FormCard('Safety filter', [
    const Text(
      'What a user with this pain area gets. "Not set" keeps the exercise '
      'and does not mean it is safe, only that nobody checked it.',
      style: adminMuted,
    ),
    for (final a in PainAreas.all) _area(a.value, a.label),
  ]);

  Widget _area(String area, String label) {
    final r = _rules[area]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ChoiceRow<SafetyAction?>(
              name: 'safety-$area',
              value: r.action,
              choices: const [
                (null, 'Not set'),
                (SafetyAction.allow, 'Allow'),
                (SafetyAction.replace, 'Replace'),
                (SafetyAction.remove, 'Remove'),
              ],
              onChanged: (v) {
                r.action = v;
                _edited();
              },
            ),
          ],
        ),
        if (r.action == SafetyAction.replace) ...[
          const SizedBox(height: 10),
          if (r.replacementId == null) ...[
            ExerciseSearch(
              name: area,
              hint: 'Search the exercise they get instead',
              bodyweightOnly: _dumbbells == null,
              without: {?widget.id},
              onPick: (e) {
                r.replacementId = e.id;
                r.replacementName = e.name;
                _edited();
              },
            ),
            if (_tried)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Pick an exercise',
                  style: TextStyle(color: AppColors.error, fontSize: 12.5),
                ),
              ),
          ] else
            Row(
              children: [
                const Icon(Icons.swap_horiz_rounded, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r.replacementName ?? '',
                    key: Key('replacement-$area'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('clear-$area'),
                  tooltip: 'Pick another',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    r.replacementId = null;
                    r.replacementName = null;
                    _edited();
                  },
                ),
              ],
            ),
          const SizedBox(height: 8),
          TargetFields(r.target, name: area, tried: _tried, onChanged: _edited),
          const SizedBox(height: 4),
          const Text('The number of sets stays the same.', style: adminMuted),
        ],
      ],
    );
  }
}
