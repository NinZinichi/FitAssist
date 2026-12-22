import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../admin_router.dart';
import '../shell/admin_page_frame.dart';
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_notes_repository.dart';
import 'note_list.dart';
import 'try_question_dialog.dart';

/// RAG Documents (SPEC section 9): the AI coach's notes. Search, filter, open,
/// add, and try which notes a question finds.
class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({super.key});

  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  late final _search = TextEditingController(text: _query.search);
  Timer? _typing;
  NotesPageData? _page;

  /// The query [_page] belongs to.
  NotesQuery? _shown;
  String? _error;
  bool _loading = true;
  int _loadNo = 0;

  NotesQuery get _query => ref.read(notesQueryProvider);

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

  void _go(NotesQuery q) {
    _typing?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    ref.read(notesQueryProvider.notifier).set(q);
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
      final page = await ref.read(adminNotesRepositoryProvider).list(q);
      if (!mounted || no != _loadNo) return;
      if (page.rows.isEmpty && q.page > 0) {
        // This page is gone (e.g. its last note was deleted).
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
    _go(NotesQuery(pageSize: _query.pageSize));
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(notesQueryProvider);
    final table = MediaQuery.sizeOf(context).width >= wideWindow;
    return AdminPageFrame(
      title: AdminPage.documents.title,
      subtitle: AdminPage.documents.subtitle,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.end,
              children: [
                AdminPillButton(
                  key: const Key('try-question'),
                  label: 'Try a Question',
                  icon: Icons.manage_search_rounded,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const TryQuestionDialog(),
                  ),
                ),
                AdminPillButton(
                  key: const Key('add-note'),
                  label: 'Add Note',
                  icon: Icons.add_rounded,
                  main: true,
                  onPressed: () => context.go(AdminRoutes.newNote),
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
                    key: const Key('note-search'),
                    controller: _search,
                    onChanged: _typed,
                    onSubmitted: (t) => _go(_query.change(search: t)),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Search notes',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                ..._filters(q),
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
      ),
    );
  }

  List<Widget> _filters(NotesQuery q) => [
    AdminFilter(
      key: const Key('filter-status'),
      name: 'Status',
      value: switch (q.active) {
        null => null,
        true => 'on',
        false => 'off',
      },
      choices: const [('on', 'On'), ('off', 'Off')],
      onChanged: (v) =>
          _go(_query.change(active: () => v == null ? null : v == 'on')),
    ),
  ];

  List<Widget> _results(NotesQuery q, bool table) {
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
    void open(AdminNote d) => context.go(AdminRoutes.note(d.id));
    return [
      Row(
        children: [
          Flexible(
            child: Text(
              '${page.total} note${page.total == 1 ? '' : 's'}',
              key: const Key('note-count'),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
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
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Text(
            'No notes match your search or filter.',
            style: TextStyle(color: AppColors.textMuted),
          ),
        )
      else if (table)
        NoteTable(rows: page.rows, onOpen: open)
      else
        for (final d in page.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NoteCard(d, onTap: () => open(d)),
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
