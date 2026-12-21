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
import '../admin_router.dart';
import '../shell/admin_page_frame.dart';
import '../shell/admin_widgets.dart';
import 'account_list.dart';
import 'admin_users_repository.dart';
import 'user_dialogs.dart';

/// Users (SPEC section 9): search, filter and open accounts; add admins.
class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  late final _search = TextEditingController(text: _query.search);
  Timer? _typing;
  AccountPage? _page;

  /// The query [_page] belongs to.
  UsersQuery? _shown;
  String? _error;
  bool _loading = true;
  int _loadNo = 0;

  UsersQuery get _query => ref.read(usersQueryProvider);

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

  void _go(UsersQuery q) {
    _typing?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    ref.read(usersQueryProvider.notifier).set(q);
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
      final page = await ref.read(adminUsersRepositoryProvider).list(q);
      if (!mounted || no != _loadNo) return;
      if (page.rows.isEmpty && q.page > 0) {
        // This page is gone (e.g. its last account was deleted).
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

  void _pickRole(AccountRole role) {
    if (role == _query.role) return;
    _search.clear();
    _page = null;
    _go(UsersQuery(role: role, pageSize: _query.pageSize));
  }

  void _clear() {
    _search.clear();
    _go(UsersQuery(role: _query.role, pageSize: _query.pageSize));
  }

  Future<void> _addAdmin() async {
    await showAddAdmin(context);
    // Also after Cancel: a try that took too long may still have worked.
    if (mounted) _go(_query);
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(usersQueryProvider);
    final users = q.role == AccountRole.user;
    return AdminPageFrame(
      title: AdminPage.users.title,
      subtitle: AdminPage.users.subtitle,
      child: Builder(
        builder: (context) {
          final table = MediaQuery.sizeOf(context).width >= wideWindow;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RoleAndAdd(role: q.role, onRole: _pickRole, onAdd: _addAdmin),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: table ? 280 : double.infinity,
                      child: TextField(
                        key: const Key('user-search'),
                        controller: _search,
                        onChanged: _typed,
                        onSubmitted: (t) => _go(_query.change(search: t)),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search name or email',
                          prefixIcon: Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    if (users) ..._filters(q),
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
        },
      ),
    );
  }

  List<Widget> _filters(UsersQuery q) => [
    AdminFilter(
      key: const Key('filter-sex'),
      name: 'Sex',
      value: q.sex,
      choices: [for (final c in Sexes.all) (c.value, c.label)],
      onChanged: (v) => _go(_query.change(sex: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-age'),
      name: 'Age',
      value: q.age,
      choices: [
        for (final a in UsersQuery.ageGroups) (a, a.replaceAll('-', '–')),
      ],
      onChanged: (v) => _go(_query.change(age: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-goal'),
      name: 'Goal',
      value: q.goal,
      choices: [for (final c in Goals.all) (c.value, c.label)],
      onChanged: (v) => _go(_query.change(goal: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-level'),
      name: 'Level',
      value: q.level,
      choices: [for (final c in FitnessLevels.all) (c.value, c.label)],
      onChanged: (v) => _go(_query.change(level: () => v)),
    ),
  ];

  List<Widget> _results(UsersQuery q, bool table) {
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
    final users = q.role == AccountRole.user;
    final what = '${users ? 'user' : 'admin'}${page.total == 1 ? '' : 's'}';
    void open(AccountRow r) => context.go(AdminRoutes.user(r.id));
    return [
      Row(
        children: [
          Text(
            '${page.total} $what',
            key: const Key('user-count'),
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
            q.hasFilters
                ? 'No $what match your search or filters.'
                : 'No $what yet.',
            style: const TextStyle(color: AppColors.textMuted),
          ),
        )
      else if (table)
        AccountTable(rows: page.rows, users: users, onOpen: open)
      else
        for (final r in page.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AccountCard(r, onTap: () => open(r)),
          ),
      const SizedBox(height: 14),
      AdminPager(
        pageSize: (_shown ?? q).pageSize,
        page: (_shown ?? q).page,
        shown: page.rows.length,
        total: page.total,
        onPageSize: (n) => _go((_shown ?? q).change(pageSize: n)),
        onPage: (n) => _go((_shown ?? q).onPage(n)),
      ),
    ];
  }
}

/// Users | Admins on the left, Add Admin on the right (admins only).
class _RoleAndAdd extends StatelessWidget {
  const _RoleAndAdd({
    required this.role,
    required this.onRole,
    required this.onAdd,
  });

  final AccountRole role;
  final ValueChanged<AccountRole> onRole;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    alignment: WrapAlignment.spaceBetween,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (r, label) in const [
            (AccountRole.user, 'Users'),
            (AccountRole.admin, 'Admins'),
          ]) ...[
            Semantics(
              selected: r == role,
              child: AdminPillButton(
                key: Key('role-${r.name}'),
                label: label,
                main: r == role,
                onPressed: () => onRole(r),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      if (role == AccountRole.admin)
        AdminPillButton(
          key: const Key('add-admin'),
          label: 'Add Admin',
          icon: Icons.add_rounded,
          main: true,
          onPressed: onAdd,
        ),
    ],
  );
}
