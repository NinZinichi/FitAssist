import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../admin_router.dart';
import '../foods/food_form_parts.dart';
import '../shell/admin_widgets.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';
import 'days_card.dart';
import 'exercise_search.dart';
import 'workout_form_parts.dart';
import 'workouts_page.dart' show shownText;

/// One exercise of the routine while it is being typed.
class _Item {
  _Item(
    this.id,
    this.name,
    this.equipment,
    this.dumbbells, {
    this.muscle,
    int? sets,
    Target? t,
  }) : sets = TextEditingController(text: sets == null ? '' : '$sets'),
       target = TargetForm(t);

  final int id;
  final String name;
  final String equipment;
  final int? dumbbells;
  String? muscle;
  final TextEditingController sets;
  final TargetForm target;

  String? get setsError => NumberBox.check(sets, min: 1, max: 10);
  bool get ok => muscle != null && setsError == null && target.value != null;
  String get state => '$id $muscle ${sets.text.trim()} ${target.state}';

  RoutineItem get value => RoutineItem(
    exerciseId: id,
    name: name,
    equipment: equipment,
    dumbbells: dumbbells,
    muscle: muscle!,
    sets: wholeNumber(sets)!,
    target: target.value!,
  );

  void dispose() {
    sets.dispose();
    target.dispose();
  }
}

/// One routine: name, level, equipment, rest, exercises in order and days.
/// [id] null = Add Routine.
class RoutinePage extends ConsumerStatefulWidget {
  const RoutinePage({super.key, this.id});
  final int? id;

  static const maxItems = 30;

  @override
  ConsumerState<RoutinePage> createState() => _RoutinePageState();
}

class _RoutinePageState extends ConsumerState<RoutinePage> {
  final _title = TextEditingController();
  final _rest = TextEditingController(text: '30');
  String _level = FitnessLevels.all.first.value;
  String _equipment = Equipments.bodyweight;
  final _items = <_Item>[];

  /// Null while loading (or when it failed: [_daysError]).
  DaysForm? _days;
  String? _daysError;
  int _daysNo = 0;

  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);
  AdminRoutine? _old;
  String _opened = '';
  bool _ready = false;
  bool _tried = false;
  bool _busy = false;
  String? _loadError;
  String? _problem;

  bool get _isNew => widget.id == null;
  String get _state => [
    _title.text.trim(),
    _rest.text.trim(),
    _level,
    _equipment,
    for (final i in _items) i.state,
    _days?.state ?? '',
  ].join('\n');
  bool get _changed => _ready && _state != _opened;

  /// Users have it: its level and equipment stay (its days belong to them).
  bool get _locked => _old?.shown ?? false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _rest.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    final repo = ref.read(adminWorkoutsRepositoryProvider);
    try {
      RoutineDetails? d;
      if (!_isNew) {
        d = await repo.routine(widget.id!);
        if (!mounted) return;
        if (d == null) {
          setState(() => _loadError = 'This routine no longer exists.');
          return;
        }
      }
      final days = await repo.days(
        d?.routine.level ?? _level,
        d?.routine.equipment ?? _equipment,
      );
      if (!mounted) return;
      setState(() {
        if (d != null) {
          final r = d.routine;
          _old = r;
          _title.text = r.title ?? '';
          _rest.text = '${r.restSeconds}';
          _level = r.level;
          _equipment = r.equipment;
          _items.addAll([
            for (final i in d.items)
              _Item(
                i.exerciseId,
                i.name,
                i.equipment,
                i.dumbbells,
                muscle: i.muscle,
                sets: i.sets,
                t: i.target,
              ),
          ]);
        }
        _days = DaysForm(days, routineId: widget.id);
        _opened = _state;
        _ready = true;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  /// Another level or equipment has other days.
  Future<void> _loadDays() async {
    final no = ++_daysNo;
    final auth = ref.read(authRepositoryProvider);
    _days = null;
    _daysError = null;
    _edited();
    try {
      final days = await ref
          .read(adminWorkoutsRepositoryProvider)
          .days(_level, _equipment);
      if (!mounted || no != _daysNo) return;
      _days = DaysForm(days, routineId: widget.id);
      _edited();
    } on AuthFailure catch (e) {
      if (!mounted || no != _daysNo) return;
      setState(() => _daysError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _edited([String? _]) => setState(() {
    _problem = null;
    _unsaved.any = _changed;
  });

  // ---------- rules of the form ----------

  String? get _titleError {
    final t = _title.text.trim();
    // The two Beginner routines never had a name.
    if (t.isEmpty) {
      return _old != null && _old!.title == null ? null : 'Enter a name';
    }
    return t.length > 80 ? 'Use at most 80 letters' : null;
  }

  String? get _restError => NumberBox.check(_rest, min: 10, max: 300);
  bool _needsDumbbell(_Item i) =>
      i.dumbbells != null && _equipment == Equipments.bodyweight;

  String? get _formProblem {
    if (_items.isEmpty) return 'Add at least one exercise.';
    if (_titleError != null ||
        _restError != null ||
        _items.any((i) => !i.ok || _needsDumbbell(i))) {
      return 'Check the parts marked in red.';
    }
    final days = _days;
    if (days == null) return 'The days are not loaded yet.';
    for (final p in DaysForm.plans) {
      if (days.error(p) != null) {
        return 'The $p-day plan needs $p workout days; it now has '
            '${days.workouts(p)}. Check the days.';
      }
    }
    return null;
  }

  // ---------- the exercises ----------

  void _add(AdminExercise e) {
    _items.add(
      _Item(
        e.id,
        e.name,
        e.equipment,
        e.dumbbells,
        muscle: e.muscles.firstOrNull,
      ),
    );
    _edited();
  }

  void _remove(_Item i) {
    _items.remove(i);
    _edited();
    // Its boxes are gone after the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => i.dispose());
  }

  // ---------- save and delete ----------

  void _toList() => context.go(AdminPage.workouts.route);

  Future<void> _save() async {
    if (_busy) return;
    final problem = _formProblem;
    setState(() {
      _tried = true;
      _problem = problem;
    });
    if (problem != null) return;
    final repo = ref.read(adminWorkoutsRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    setState(() => _busy = true);
    try {
      await repo.saveRoutine(
        _old,
        RoutineInput(
          title: title.isEmpty ? null : title,
          level: _level,
          equipment: _equipment,
          restSeconds: wholeNumber(_rest)!,
          items: [for (final i in _items) i.value],
          days: _days!.value,
        ),
      );
      if (!mounted) return;
      _unsaved.any = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${title.isEmpty ? _old!.name : title} was '
            '${_isNew ? 'added' : 'saved'}.',
          ),
        ),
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
    final r = _old!;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteWorkoutDialog(
        what: 'routine',
        name: '${r.name}\n${r.full}',
        blocked: r.shown
            ? 'Users have this routine. First open another routine of the '
                  'same level and equipment and give it these days.'
            : null,
        points: bulletList(const [
          'Its exercises stay in the exercise list',
          'Old workouts stay as they were',
        ]),
        onDelete: () => repo.deleteRoutine(r.id),
      ),
    );
    if (done != true || !mounted) return;
    _unsaved.any = false;
    messenger.showSnackBar(SnackBar(content: Text('${r.name} was deleted.')));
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
      title: _old?.name ?? 'Add Routine',
      badges: [
        if (_old != null) ...[
          _old!.full,
          shownText(_old!.shown),
          _old!.addedByText,
        ],
      ],
      deleteKey: _isNew ? null : const Key('delete-routine'),
      deleteLabel: 'Delete Routine',
      onDelete: _busy ? null : _delete,
    ),
    left: () => [_routineCard(), _itemsCard()],
    right: () => [_daysCard()],
    problem: _problem,
    saveKey: const Key('save-routine'),
    saveLabel: _isNew ? 'Add Routine' : 'Save Changes',
    busy: _busy,
    onSave: _isNew || _changed ? _save : null,
  );

  Widget _routineCard() => FormCard('Routine', [
    LabeledField(
      label: 'Name',
      optional: _old != null && _old!.title == null,
      controller: _title,
      fieldKey: const Key('routine-name'),
      error: _tried ? _titleError : null,
      onChanged: _edited,
    ),
    ChoiceRow<String>(
      name: 'level',
      value: _level,
      choices: [for (final c in FitnessLevels.all) (c.value, c.label)],
      onChanged: _locked
          ? null
          : (v) {
              if (v == _level) return;
              _level = v;
              _loadDays();
            },
    ),
    ChoiceRow<String>(
      name: 'equipment',
      value: _equipment,
      choices: const [
        (Equipments.bodyweight, 'Bodyweight'),
        (Equipments.dumbbells, 'Dumbbells'),
      ],
      onChanged: _locked
          ? null
          : (v) {
              if (v == _equipment) return;
              _equipment = v;
              _loadDays();
            },
    ),
    if (_locked)
      const Text(
        'Level and equipment can be changed after its days are given to '
        'another routine.',
        style: adminMuted,
      ),
    Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(top: 6),
      child: NumberBox(
        fieldKey: const Key('rest-seconds'),
        label: 'Rest between sets (seconds)',
        controller: _rest,
        error: _restError,
        tried: _tried,
        onChanged: _edited,
        width: 230,
      ),
    ),
  ]);

  Widget _itemsCard() => FormCard('Exercises (${_items.length})', [
    if (_items.isNotEmpty)
      ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: _items.length,
        onReorderItem: (from, to) {
          _items.insert(to, _items.removeAt(from));
          _edited();
        },
        itemBuilder: (context, n) => _itemRow(_items[n], n),
      ),
    if (_items.length < RoutinePage.maxItems)
      ExerciseSearch(
        name: 'exercise',
        noDumbbell: _equipment == Equipments.bodyweight,
        without: {for (final i in _items) i.id},
        onPick: _add,
      )
    else
      const Text('A routine has at most 30 exercises.', style: adminMuted),
  ]);

  Widget _itemRow(_Item i, int n) => Padding(
    key: ObjectKey(i),
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ReorderableDragStartListener(
              index: n,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.drag_handle,
                    key: Key('drag-$n'),
                    color: AppColors.textMuted,
                    semanticLabel: 'Drag to change the order',
                  ),
                ),
              ),
            ),
            Expanded(
              child: AdminNames(
                '${n + 1}. ${i.name}',
                equipmentText(i.equipment, i.dumbbells),
              ),
            ),
            IconButton(
              key: Key('remove-$n'),
              tooltip: 'Remove',
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: () => _remove(i),
            ),
          ],
        ),
        if (_needsDumbbell(i))
          const Padding(
            padding: EdgeInsets.only(left: 40, bottom: 6),
            child: Text(
              'A bodyweight routine cannot have a dumbbell exercise.',
              style: TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 40),
          child: TargetFields(
            i.target,
            name: '$n',
            tried: _tried,
            onChanged: _edited,
            before: [
              FormDropdown<String>(
                key: Key('muscle-$n'),
                value: i.muscle,
                hint: 'Muscle group',
                wrong: _tried,
                choices: [for (final m in muscleGroups) (m, m)],
                onChanged: (v) {
                  i.muscle = v;
                  _edited();
                },
              ),
              NumberBox(
                fieldKey: Key('sets-$n'),
                label: 'Sets',
                controller: i.sets,
                error: i.setsError,
                tried: _tried,
                onChanged: _edited,
                width: 80,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _daysCard() {
    final days = _days;
    if (days != null) return DaysCard(days, onChanged: _edited);
    return FormCard('Days', [
      if (_daysError == null)
        const Center(child: CircularProgressIndicator())
      else ...[
        FormMessage(_daysError!),
        Align(
          alignment: Alignment.centerLeft,
          child: AdminPillButton(label: 'Try Again', onPressed: _loadDays),
        ),
      ],
    ]);
  }
}
