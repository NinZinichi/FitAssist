import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../auth/domain/auth_repository.dart';
import '../data/library_providers.dart';
import '../data/workout_providers.dart';
import '../domain/exercise_info.dart';
import '../domain/exercise_library.dart';
import 'library_screen.dart';
import 'widgets/exercise_how_to.dart';

/// One group's exercises, A to Z, with search and an equipment filter.
class LibraryListScreen extends ConsumerStatefulWidget {
  const LibraryListScreen({super.key, required this.group});
  final LibraryGroup group;

  @override
  ConsumerState<LibraryListScreen> createState() => _LibraryListScreenState();
}

class _LibraryListScreenState extends ConsumerState<LibraryListScreen> {
  final _search = TextEditingController();
  String? _equipment;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickEquipment(ExerciseLibrary library) async {
    // '' = all.
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: AppColors.border),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          key: const Key('equipment-list'),
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            _option(context, '', 'All equipment', null),
            for (final (name, n) in library.equipmentOf(widget.group))
              _option(context, name, LibraryExercise.capital(name), n),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _equipment = picked.isEmpty ? null : picked);
  }

  Widget _option(BuildContext context, String value, String label, int? n) =>
      ListTile(
        key: Key('equipment-$value'),
        title: Text(label),
        trailing: (_equipment ?? '') == value
            ? const Icon(Icons.check, color: AppColors.accent)
            : n == null
            ? null
            : Text(
                '$n',
                style: const TextStyle(color: AppColors.glowTextMuted),
              ),
        onTap: () => Navigator.pop(context, value),
      );

  void _open(LibraryExercise e) {
    FocusScope.of(context).unfocus();
    showExerciseCard(context, (_) => _LibraryCard(e));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(libraryPicturesProvider);
    return GlowScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: BackPill(onPressed: () => context.pop()),
              ),
              const SizedBox(height: 12),
              Text(
                widget.group.label,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: LibraryLoader(
                  builder: (library) => _list(
                    library,
                    library.of(
                      widget.group,
                      search: _search.text,
                      equipment: _equipment,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(ExerciseLibrary library, List<LibraryExercise> found) {
    final equipment = _equipment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('library-search'),
          controller: _search,
          maxLength: 60,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: 'Search an exercise',
            counterText: '',
            isDense: true,
            prefixIcon: const Icon(
              Icons.search,
              color: AppColors.glowTextMuted,
              size: 20,
            ),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(_search.clear),
                  ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                exercisesText(found.length),
                key: const Key('library-count'),
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12.5,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('library-equipment'),
              onPressed: () => _pickEquipment(library),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_drop_down),
              label: Text(
                equipment == null
                    ? 'All equipment'
                    : LibraryExercise.capital(equipment),
              ),
            ),
          ],
        ),
        Expanded(
          child: found.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(
                    'No exercise found.',
                    key: Key('library-empty'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.glowTextMuted),
                  ),
                )
              // A new search or filter is a new list, so it starts at the top.
              : _Rows(
                  found,
                  key: ValueKey((_search.text.trim(), equipment)),
                  onTap: _open,
                ),
        ),
      ],
    );
  }
}

class _Rows extends StatefulWidget {
  const _Rows(this.exercises, {super.key, required this.onTap});
  final List<LibraryExercise> exercises;
  final ValueChanged<LibraryExercise> onTap;

  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    interactive: true,
    child: ListView.builder(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: widget.exercises.length,
      itemBuilder: (context, i) {
        final e = widget.exercises[i];
        return _Row(e, key: ValueKey(e.id), onTap: () => widget.onTap(e));
      },
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.exercise, {super.key, required this.onTap});
  final LibraryExercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = exercise;
    return InkWell(
      key: Key('exercise-${e.id}'),
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            _Thumbnail(e.thumbnail),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.name,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    e.about,
                    style: const TextStyle(
                      color: AppColors.glowTextMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row's small still picture; an icon when there is none (yet).
class _Thumbnail extends ConsumerStatefulWidget {
  const _Thumbnail(this.path);
  final String? path;

  @override
  ConsumerState<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends ConsumerState<_Thumbnail> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    final path = widget.path;
    if (path == null) return;
    _bytes = ref.read(libraryPicturesProvider).known(path);
    if (_bytes == null) _load(path);
  }

  Future<void> _load(String path) async {
    // Rows that only fly past while scrolling are not loaded.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    try {
      final b = await ref.read(libraryPicturesProvider).get(path);
      if (mounted) setState(() => _bytes = b);
    } on AuthFailure {
      // Keeps the icon; the row still opens.
    }
  }

  static const _icon = Icon(
    Icons.fitness_center,
    color: AppColors.glowTextFaint,
    size: 22,
  );

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 56,
        height: 56,
        color: AppColors.buttonFill,
        child: bytes == null
            ? _icon
            : Image.memory(
                bytes,
                excludeFromSemantics: true,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                cacheWidth: 180,
                errorBuilder: (_, _, _) => _icon,
              ),
      ),
    );
  }
}

/// The exercise card; the steps and picture are looked up when it opens.
class _LibraryCard extends ConsumerStatefulWidget {
  const _LibraryCard(this.exercise);
  final LibraryExercise exercise;

  @override
  ConsumerState<_LibraryCard> createState() => _LibraryCardState();
}

class _LibraryCardState extends ConsumerState<_LibraryCard> {
  ExerciseInfo? _info;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.exercise.id;
    try {
      final all = await ref.read(workoutControllerProvider).repo.exerciseInfo([
        id,
      ]);
      if (mounted) setState(() => _info = all[id] ?? const ExerciseInfo());
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    return ExerciseCard(
      name: e.name,
      detailLabel: 'EQUIPMENT',
      detail: LibraryExercise.capital(e.equipment ?? '-'),
      info: _info,
      controller: ref.read(workoutControllerProvider),
      problem: _problem,
      onAgain: () {
        setState(() => _problem = null);
        _load();
      },
    );
  }
}
