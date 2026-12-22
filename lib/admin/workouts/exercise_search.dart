import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';

/// Search the exercises and click one to pick it.
class ExerciseSearch extends ConsumerStatefulWidget {
  const ExerciseSearch({
    super.key,
    required this.name,
    required this.onPick,
    required this.noDumbbell,
    this.without = const {},
    this.hint = 'Search an exercise to add',
  });

  /// For the keys: "search-name", "pick-name-5".
  final String name;
  final ValueChanged<AdminExercise> onPick;

  /// For a bodyweight routine or exercise: everything but dumbbells.
  final bool noDumbbell;

  /// Exercises that cannot be picked (already there).
  final Set<int> without;
  final String hint;

  @override
  ConsumerState<ExerciseSearch> createState() => _ExerciseSearchState();
}

class _ExerciseSearchState extends ConsumerState<ExerciseSearch> {
  static const _most = 8;

  final _box = TextEditingController();
  Timer? _typing;
  PageOf<AdminExercise>? _found;
  String? _error;
  int _searchNo = 0;

  @override
  void dispose() {
    _typing?.cancel();
    _box.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), _search);
  }

  void _show(PageOf<AdminExercise>? found, {String? error}) => setState(() {
    _found = found;
    _error = error;
  });

  Future<void> _search() async {
    _typing?.cancel();
    final no = ++_searchNo;
    final text = _box.text.trim();
    if (text.length < 2) {
      _show(null);
      return;
    }
    final auth = ref.read(authRepositoryProvider);
    try {
      final found = await ref
          .read(adminWorkoutsRepositoryProvider)
          .exercises(
            ListQuery(
              search: text,
              pageSize: 50,
              filters: {if (widget.noDumbbell) 'equipment': 'no_dumbbell'},
            ),
          );
      if (!mounted || no != _searchNo) return;
      _show(found);
    } on AuthFailure catch (e) {
      if (!mounted || no != _searchNo) return;
      _show(null, error: e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _pick(AdminExercise e) {
    _typing?.cancel();
    _searchNo++;
    _box.clear();
    _show(null);
    widget.onPick(e);
  }

  @override
  Widget build(BuildContext context) {
    final all = _found;
    final found = all?.rows
        .where((e) => !widget.without.contains(e.id))
        .toList();
    // The ones on the server that are not shown here.
    final more = all == null
        ? 0
        : all.total - (all.rows.length - found!.length) - _most;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('search-${widget.name}'),
          controller: _box,
          onChanged: _typed,
          onSubmitted: (_) => _search(),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          FormMessage(_error!),
        ],
        if (found != null) ...[
          const SizedBox(height: 6),
          if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                widget.noDumbbell
                    ? 'No other exercise without dumbbells found.'
                    : 'No other exercise found.',
                style: adminMuted,
              ),
            ),
          for (final e in found.take(_most))
            InkWell(
              key: Key('pick-${widget.name}-${e.id}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _pick(e),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.add_rounded, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: AdminNames(e.name, null)),
                    const SizedBox(width: 10),
                    Text(e.equipmentLabel, style: adminMuted),
                  ],
                ),
              ),
            ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '$more more. '
                'Type another word to narrow it down.',
                style: adminMuted,
              ),
            ),
        ],
      ],
    );
  }
}
