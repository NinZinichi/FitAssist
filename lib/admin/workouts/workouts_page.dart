import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../admin_router.dart';
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_page_frame.dart';
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';
import 'workout_form_parts.dart';

/// Workouts (SPEC section 9): the exercises and the routines, each with
/// search, filters and Add.
class WorkoutsPage extends ConsumerWidget {
  const WorkoutsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routines = ref.watch(workoutsViewProvider.select((v) => v.routines));
    final repo = ref.read(adminWorkoutsRepositoryProvider);
    final top = ChoiceRow<bool>(
      name: 'tab',
      value: routines,
      choices: const [(false, 'Exercises'), (true, 'Routines')],
      onChanged: (v) =>
          ref.read(workoutsViewProvider.notifier).show(routines: v),
    );
    return AdminPageFrame(
      title: AdminPage.workouts.title,
      subtitle: AdminPage.workouts.subtitle,
      child: routines
          ? _WorkoutList<AdminRoutine>(
              key: const ValueKey('routines'),
              top: top,
              load: repo.routines,
              one: 'routine',
              addRoute: AdminRoutes.newRoutine,
              addLabel: 'Add Routine',
              hint: 'Search name or exercise',
              filters: [
                (
                  'level',
                  'Level',
                  [for (final c in FitnessLevels.all) (c.value, c.label)],
                ),
                (
                  'equipment',
                  'Equipment',
                  const [
                    (Equipments.bodyweight, 'Bodyweight'),
                    (Equipments.dumbbells, 'Dumbbells'),
                  ],
                ),
                (
                  'shown',
                  'Users',
                  const [('yes', 'Shown'), ('no', 'Not shown')],
                ),
              ],
              columns: const [
                ('Name', 9),
                ('Level', 4),
                ('Equipment', 4),
                ('Exercises', 3),
                ('Sets', 2),
                ('Rest', 2),
                ('Users', 4),
                ('Added by', 5),
              ],
              row: (r) => AdminTableRow(
                key: Key('routine-${r.id}'),
                onTap: () => context.go(AdminRoutes.routine(r.id)),
                cells: [
                  AdminNames(r.name, r.title == null ? null : r.short),
                  AdminTable.cell(labelOf(FitnessLevels.all, r.level)),
                  AdminTable.cell(r.plan.split(' • ').last),
                  AdminTable.cell('${r.exerciseCount}'),
                  AdminTable.cell('${r.setCount}'),
                  AdminTable.cell('${r.restSeconds} s'),
                  AdminTable.cell(shownText(r.shown)),
                  Text(r.addedByText, style: adminMuted),
                ],
              ),
              card: (r) => _Card(
                key: Key('routine-${r.id}'),
                name: r.name,
                lines: [
                  r.full,
                  '${r.exerciseCount} exercises • ${r.setCount} sets • '
                      '${r.restSeconds} s rest',
                  shownText(r.shown),
                  r.addedByText,
                ],
                onTap: () => context.go(AdminRoutes.routine(r.id)),
              ),
            )
          : _WorkoutList<AdminExercise>(
              key: const ValueKey('exercises'),
              top: top,
              load: repo.exercises,
              one: 'exercise',
              addRoute: AdminRoutes.newExercise,
              addLabel: 'Add Exercise',
              hint: 'Search name',
              filters: [
                ('equipment', 'Equipment', equipmentChoices),
                (
                  'body',
                  'Body part',
                  [for (final b in bodyParts) (b, capital(b))],
                ),
                (
                  'muscle',
                  'Muscle in routines',
                  [for (final m in muscleGroups) (m, m)],
                ),
                (
                  'used',
                  'Routines',
                  const [('yes', 'Used'), ('no', 'Not used')],
                ),
                (
                  'safety',
                  'Safety filter',
                  [
                    for (final a in PainAreas.all) (a.value, a.label),
                    ('no', 'Not set'),
                  ],
                ),
              ],
              columns: const [
                ('Name', 9),
                ('Equipment', 5),
                ('Body part', 4),
                ('Muscle groups', 6),
                ('In routines', 4),
                ('Safety filter', 6),
                ('Added by', 5),
              ],
              row: (e) => AdminTableRow(
                key: Key('exercise-${e.id}'),
                onTap: () => context.go(AdminRoutes.exercise(e.id)),
                cells: [
                  AdminNames(e.name, null),
                  AdminTable.cell(e.equipmentLabel, lines: 2),
                  AdminTable.cell(
                    e.bodyPart == null ? '–' : capital(e.bodyPart!),
                  ),
                  AdminTable.cell(
                    e.muscles.isEmpty ? '–' : e.muscles.join(', '),
                    lines: 2,
                  ),
                  AdminTable.cell(
                    e.routineCount == 0 ? 'Not used' : '${e.routineCount}',
                  ),
                  AdminTable.cell(safetyText(e), lines: 2),
                  Text(e.addedByText, style: adminMuted),
                ],
              ),
              card: (e) => _Card(
                key: Key('exercise-${e.id}'),
                name: e.name,
                lines: [
                  [
                    e.equipmentLabel,
                    if (e.bodyPart != null) capital(e.bodyPart!),
                    ...e.muscles,
                  ].join(' • '),
                  e.routineCount == 0
                      ? 'Not used in a routine'
                      : 'In ${e.routineCount} '
                            'routine${e.routineCount == 1 ? '' : 's'}',
                  'Safety filter: ${safetyText(e)}',
                  e.addedByText,
                ],
                onTap: () => context.go(AdminRoutes.exercise(e.id)),
              ),
            ),
    );
  }
}

String shownText(bool shown) => shown ? 'Shown to users' : 'Not shown yet';

/// Whose workouts leave it out: "Arms, Chest" = users with pain there.
/// "Not set" = no rule; "Allowed" = checked, and it stays for everyone.
String safetyText(AdminExercise e) => e.painAreas.isNotEmpty
    ? e.painAreas.map((a) => labelOf(PainAreas.all, a)).join(', ')
    : e.ruleCount == 0
    ? 'Not set'
    : 'Allowed';

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.name,
    required this.lines,
    required this.onTap,
  });

  final String name;
  final List<String> lines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InfoCard(
    onTap: onTap,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminNames(name, null),
        const SizedBox(height: 4),
        for (final l in lines) Text(l, style: adminMuted),
      ],
    ),
  );
}

/// One of the two lists. Its search, filters and page are in
/// [workoutsViewProvider].
class _WorkoutList<T> extends ConsumerStatefulWidget {
  const _WorkoutList({
    super.key,
    required this.top,
    required this.load,
    required this.one,
    required this.addRoute,
    required this.addLabel,
    required this.hint,
    required this.filters,
    required this.columns,
    required this.row,
    required this.card,
  });

  final Widget top;
  final Future<PageOf<T>> Function(ListQuery q) load;

  /// "exercise" or "routine".
  final String one;
  final String addRoute;
  final String addLabel;
  final String hint;

  /// Name in the query, label, choices.
  final List<(String, String, List<(String, String)>)> filters;
  final List<(String, int)> columns;
  final AdminTableRow Function(T) row;
  final Widget Function(T) card;

  @override
  ConsumerState<_WorkoutList<T>> createState() => _WorkoutListState<T>();
}

class _WorkoutListState<T> extends ConsumerState<_WorkoutList<T>> {
  late final _search = TextEditingController(text: _query.search);
  Timer? _typing;
  PageOf<T>? _page;

  /// The query [_page] belongs to.
  ListQuery? _shown;
  String? _error;
  bool _loading = true;
  int _loadNo = 0;

  ListQuery get _query => ref.read(workoutsViewProvider).query;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _go(ListQuery q) {
    _typing?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    ref.read(workoutsViewProvider.notifier).set(q);
    _load();
  }

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 350),
      () => _go(_query.change(search: text)),
    );
  }

  Future<void> _load() async {
    final no = ++_loadNo;
    final q = _query;
    final auth = ref.read(authRepositoryProvider);
    try {
      final page = await widget.load(q);
      if (!mounted || no != _loadNo) return;
      if (page.rows.isEmpty && q.page > 0) {
        // This page is gone (e.g. its last line was deleted).
        _go(q.onPage(0));
        return;
      }
      setState(() {
        _page = page;
        _shown = q;
        _loading = false;
      });
    } on AuthFailure catch (e) {
      if (!mounted || no != _loadNo) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _clear() {
    _search.clear();
    _go(ListQuery(pageSize: _query.pageSize));
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(workoutsViewProvider).query;
    final table = MediaQuery.sizeOf(context).width >= wideWindow;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              widget.top,
              AdminPillButton(
                key: Key('add-${widget.one}'),
                label: widget.addLabel,
                icon: Icons.add_rounded,
                main: true,
                onPressed: () => context.go(widget.addRoute),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: table ? 280 : double.infinity,
                child: TextField(
                  key: const Key('workout-search'),
                  controller: _search,
                  onChanged: _typed,
                  onSubmitted: (t) => _go(_query.change(search: t)),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              for (final (name, label, choices) in widget.filters)
                AdminFilter(
                  key: Key('filter-$name'),
                  name: label,
                  value: q.filters[name],
                  choices: choices,
                  onChanged: (v) => _go(_query.filter(name, v)),
                ),
              if (q.hasFilters)
                TextButton(
                  key: const Key('clear-filters'),
                  onPressed: _clear,
                  child: const Text('Clear filters'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          ..._results(q, table),
        ],
      ),
    );
  }

  List<Widget> _results(ListQuery q, bool table) {
    if (_error != null) {
      return [
        FormMessage(_error!),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AdminPillButton(label: 'Try Again', onPressed: () => _go(q)),
        ),
      ];
    }
    final page = _page;
    if (page == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final shown = _shown ?? q;
    return [
      Row(
        children: [
          Text(
            '${page.total} ${widget.one}${page.total == 1 ? '' : 's'}',
            key: const Key('workout-count'),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
          const SizedBox(width: 10),
          if (_loading)
            const SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (page.rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Text(
            'No ${widget.one}s match your search or filters.',
            style: const TextStyle(color: AppColors.textMuted),
          ),
        )
      else if (table)
        AdminTable(
          columns: widget.columns,
          rows: [for (final r in page.rows) widget.row(r)],
        )
      else
        for (final r in page.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: widget.card(r),
          ),
      const SizedBox(height: 14),
      AdminPager(
        pageSize: shown.pageSize,
        page: shown.page,
        shown: page.rows.length,
        total: page.total,
        onPageSize: (n) => _go(shown.change(pageSize: n)),
        onPage: (n) => _go(shown.onPage(n)),
      ),
    ];
  }
}
