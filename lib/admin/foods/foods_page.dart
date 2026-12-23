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
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_foods_repository.dart';
import 'food_list.dart';

/// Foods (SPEC section 9): search, filter, open and add foods.
class FoodsPage extends ConsumerStatefulWidget {
  const FoodsPage({super.key});

  @override
  ConsumerState<FoodsPage> createState() => _FoodsPageState();
}

class _FoodsPageState extends ConsumerState<FoodsPage> {
  late final _search = TextEditingController(text: _query.search);
  Timer? _typing;
  FoodsPageData? _page;

  /// The query [_page] belongs to.
  FoodsQuery? _shown;
  String? _error;
  bool _loading = true;
  int _loadNo = 0;

  FoodsQuery get _query => ref.read(foodsQueryProvider);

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

  void _go(FoodsQuery q) {
    _typing?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    ref.read(foodsQueryProvider.notifier).set(q);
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
      final page = await ref.read(adminFoodsRepositoryProvider).list(q);
      if (!mounted || no != _loadNo) return;
      if (page.rows.isEmpty && q.page > 0) {
        // This page is gone (e.g. its last food was deleted).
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
    _go(FoodsQuery(pageSize: _query.pageSize));
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(foodsQueryProvider);
    final table = MediaQuery.sizeOf(context).width >= wideWindow;
    return AdminPageFrame(
      title: AdminPage.foods.title,
      subtitle: AdminPage.foods.subtitle,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: AdminPillButton(
                key: const Key('add-food'),
                label: 'Add Food',
                icon: Icons.add_rounded,
                main: true,
                onPressed: () => context.go(AdminRoutes.newFood),
              ),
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
                    key: const Key('food-search'),
                    controller: _search,
                    onChanged: _typed,
                    onSubmitted: (t) => _go(_query.change(search: t)),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Search name or FNRI ID',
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

  List<Widget> _filters(FoodsQuery q) => [
    AdminFilter(
      key: const Key('filter-group'),
      name: 'Food group',
      value: q.group,
      choices: [for (final c in FoodGroups.all) (c.value, c.label)],
      onChanged: (v) => _go(_query.change(group: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-allergen'),
      name: 'Allergen',
      value: q.allergen,
      choices: [
        for (final c in Allergens.all) (c.value, c.label),
        (FoodsQuery.noTags, 'No allergen tags'),
      ],
      onChanged: (v) => _go(_query.change(allergen: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-source'),
      name: 'Source',
      value: q.source,
      choices: [for (final s in FoodSource.values) (s.name, s.label)],
      onChanged: (v) => _go(_query.change(source: () => v)),
    ),
    AdminFilter(
      key: const Key('filter-shown'),
      name: 'Users see it',
      value: switch (q.shown) {
        true => 'shown',
        false => 'hidden',
        null => null,
      },
      choices: const [('shown', 'Shown'), ('hidden', 'Hidden')],
      onChanged: (v) =>
          _go(_query.change(shown: () => v == null ? null : v == 'shown')),
    ),
    AdminFilter(
      key: const Key('filter-common'),
      name: 'Common',
      value: switch (q.common) {
        true => 'common',
        false => 'other',
        null => null,
      },
      choices: const [('common', 'Common foods'), ('other', 'Not common')],
      onChanged: (v) =>
          _go(_query.change(common: () => v == null ? null : v == 'common')),
    ),
  ];

  List<Widget> _results(FoodsQuery q, bool table) {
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
    void open(AdminFood f) => context.go(AdminRoutes.food(f.id));
    return [
      Row(
        children: [
          Flexible(
            child: Text(
              '${page.total} food${page.total == 1 ? '' : 's'} • '
              'values per 100 g',
              key: const Key('food-count'),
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
            'No foods match your search or filters.',
            style: TextStyle(color: AppColors.textMuted),
          ),
        )
      else if (table)
        FoodTable(rows: page.rows, onOpen: open)
      else
        for (final f in page.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FoodCard(f, onTap: () => open(f)),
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
