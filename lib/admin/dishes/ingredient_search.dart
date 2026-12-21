import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../foods/admin_foods_repository.dart';
import '../foods/food_form_parts.dart' show adminMuted;
import '../foods/food_rules.dart';
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;

/// Search the food list and click a food to put it in the dish, or type in
/// an ingredient that is not there.
class IngredientSearch extends ConsumerStatefulWidget {
  const IngredientSearch({
    super.key,
    required this.onPick,
    required this.onOwn,
  });

  final ValueChanged<AdminFood> onPick;

  /// "Add my own ingredient", with what is in the search box. True = added.
  final Future<bool> Function(String typed) onOwn;

  @override
  ConsumerState<IngredientSearch> createState() => _IngredientSearchState();
}

class _IngredientSearchState extends ConsumerState<IngredientSearch> {
  static const _most = 8;

  final _box = TextEditingController();
  Timer? _typing;
  FoodsPageData? _found;

  /// What [_found] was searched with.
  String _searched = '';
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

  void _show(FoodsPageData? found, {String? error}) => setState(() {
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
          .read(adminFoodsRepositoryProvider)
          .list(FoodsQuery(search: text, pageSize: _most));
      if (!mounted || no != _searchNo) return;
      _searched = text;
      _show(found);
    } on AuthFailure catch (e) {
      if (!mounted || no != _searchNo) return;
      _show(null, error: e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _clear() {
    _typing?.cancel();
    _searchNo++;
    _box.clear();
    _show(null);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('ingredient-search'),
          controller: _box,
          onChanged: _typed,
          onSubmitted: (_) => _search(),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(
            hintText: 'Search a food to add',
            prefixIcon: Icon(Icons.search_rounded, size: 20),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          FormMessage(_error!),
        ],
        if (found != null) ...[
          const SizedBox(height: 6),
          if (found.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('No food found for "$_searched".', style: adminMuted),
            ),
          for (final f in found.rows)
            InkWell(
              key: Key('pick-${f.id}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                _clear();
                widget.onPick(f);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.add_rounded, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AdminNames(f.values.name, f.values.altName),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${FoodRules.text(f.values.kcal)} kcal / 100 g',
                      style: adminMuted,
                    ),
                  ],
                ),
              ),
            ),
          if (found.total > found.rows.length)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${found.total - found.rows.length} more. '
                'Type another word to narrow it down.',
                style: adminMuted,
              ),
            ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('own-ingredient'),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Not in the list? Add my own ingredient'),
            onPressed: () async {
              if (await widget.onOwn(_box.text) && mounted) _clear();
            },
          ),
        ),
      ],
    );
  }
}
