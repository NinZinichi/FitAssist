import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/back_pill.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/nutrition/presentation/widgets/meal_widgets.dart'
    show AllergenPills;
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../admin_router.dart';
import '../auth/admin_card.dart' show AdminLink;
import '../foods/admin_foods_repository.dart';
import '../foods/food_form_parts.dart';
import '../foods/food_rules.dart';
import '../shell/admin_widgets.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_dishes_repository.dart';
import 'ingredient_search.dart';
import 'own_ingredient_dialog.dart';

/// One line of the recipe while it is being typed.
class _Line {
  _Line(this.ingredient, {double? grams})
    : grams = TextEditingController(text: FoodRules.text(grams));

  Ingredient ingredient;
  final TextEditingController grams;
  final focus = FocusNode();

  String? get error =>
      FoodRules.amount(grams.text, max: 5000, required: true, aboveZero: true);

  DishLine? get value => error == null
      ? DishLine(ingredient, FoodRules.number(grams.text)!)
      : null;

  /// To know whether something changed. A food from the list is its id.
  String get state {
    final i = ingredient;
    return [
      grams.text.trim(),
      if (i.isOwn) ...[
        i.name, i.kcal, i.protein, i.carbs, i.fat, //
        i.fiber, i.sugars, i.sodium,
        i.allergens.contains, i.allergens.mayContain,
      ] else
        i.foodId,
    ].join('|');
  }

  void dispose() {
    grams.dispose();
    focus.dispose();
  }
}

/// One dish: its names and its recipe (one serving), with what a serving
/// comes to while typing. [id] null = Add Dish.
class DishPage extends ConsumerStatefulWidget {
  const DishPage({super.key, this.id, this.foodId});

  final int? id;

  /// Add Dish only: the food it starts with (Add to Dishes on a food's page).
  final int? foodId;

  /// For an address with something that is not a number.
  static const unknown = -1;

  /// Above these a serving is probably a typing mistake (still allowed).
  static const oddGrams = 1000;
  static const oddKcal = 1500;

  /// What a dish made from a food without a usual portion starts with: the
  /// FNRI table's own amount. The table has no serving sizes (Allen,
  /// 2026-12-21).
  static const tableGrams = 100.0;

  @override
  ConsumerState<DishPage> createState() => _DishPageState();
}

class _DishPageState extends ConsumerState<DishPage> {
  final _name = TextEditingController();
  final _alt = TextEditingController();
  final _lines = <_Line>[];

  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);
  AdminDish? _dish;

  /// The line that came with the food of [DishPage.foodId].
  _Line? _foodLine;

  /// Whether that food has a usual portion.
  bool _usualPortion = false;

  /// The form as it was opened, to know whether something changed.
  String _opened = '';
  bool _ready = false;
  bool _tried = false;
  bool _busy = false;
  String? _loadError;
  String? _problem;

  // What one serving comes to, worked out by the database.
  Timer? _typing;
  int _countNo = 0;
  bool _counting = false;
  DishServing? _serving;
  String? _countError;

  /// The recipe [_serving] belongs to.
  String _counted = '';

  bool get _isNew => widget.id == null;

  String get _recipe => _lines.map((l) => l.state).join('\n');
  String get _state =>
      [_name.text.trim(), _alt.text.trim(), _recipe].join('\n');
  bool get _changed => _ready && _state != _opened;

  @override
  void initState() {
    super.initState();
    if (widget.foodId != null) {
      _loadFood();
    } else if (_isNew) {
      _opened = _state;
      _ready = true;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _name.dispose();
    _alt.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final d = await ref
          .read(adminDishesRepositoryProvider)
          .details(widget.id!);
      if (!mounted) return;
      setState(() {
        if (d == null) {
          _loadError = 'This dish no longer exists.';
        } else {
          _fill(d);
        }
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  Future<void> _loadFood() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final d = await ref
          .read(adminFoodsRepositoryProvider)
          .details(widget.foodId!);
      if (!mounted) return;
      setState(() {
        if (d == null) {
          _loadError = 'This food no longer exists.';
          return;
        }
        final i = Ingredient.food(d.food);
        _name.text = i.name;
        _alt.text = i.altName ?? '';
        _lines.add(
          _foodLine = _Line(
            i,
            grams: d.food.values.portionGrams ?? DishPage.tableGrams,
          ),
        );
        _usualPortion = d.food.values.portionGrams != null;
        _opened = _state;
        _ready = true;
        _counting = true;
      });
      if (d != null) await _count();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _fill(DishDetails d) {
    _dish = d.dish;
    _name.text = d.dish.name;
    _alt.text = d.dish.altName ?? '';
    _lines.addAll([
      for (final l in d.lines) _Line(l.ingredient, grams: l.grams),
    ]);
    _serving = d.dish.serving;
    _counted = _recipe;
    _opened = _state;
    _ready = true;
  }

  void _retry() {
    setState(() => _loadError = null);
    widget.foodId == null ? _load() : _loadFood();
  }

  void _edited([String? _]) {
    setState(() {
      _problem = null;
      _unsaved.any = _changed;
    });
    if (_recipe != _counted || _countError != null) {
      _countSoon();
    } else {
      // Only a name changed, or the recipe is back to what was counted.
      _typing?.cancel();
      _countNo++;
      setState(() => _counting = false);
    }
  }

  // ---------- one serving ----------

  void _countSoon() {
    _typing?.cancel();
    _countNo++;
    setState(() => _counting = true);
    _typing = Timer(const Duration(milliseconds: 400), _count);
  }

  Future<void> _count() async {
    final no = ++_countNo;
    final recipe = _recipe;
    final lines = [for (final l in _lines) ?l.value];
    void done(DishServing? serving) => setState(() {
      _serving = serving;
      _countError = null;
      _counted = recipe;
      _counting = false;
    });
    if (lines.isEmpty) return done(null);
    final auth = ref.read(authRepositoryProvider);
    try {
      final s = await ref.read(adminDishesRepositoryProvider).preview(lines);
      if (!mounted || no != _countNo) return;
      done(s);
    } on AuthFailure catch (e) {
      if (!mounted || no != _countNo) return;
      setState(() {
        _countError = e.message;
        _counting = false;
      });
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  // ---------- the recipe ----------

  void _add(Ingredient i, {double? grams}) {
    final line = _Line(i, grams: grams);
    _lines.add(line);
    _edited();
    // Next: type its grams, over the usual portion when there is one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_lines.contains(line)) return;
      line.focus.requestFocus();
      line.grams.selection = TextSelection(
        baseOffset: 0,
        extentOffset: line.grams.text.length,
      );
    });
  }

  void _remove(_Line line) {
    _lines.remove(line);
    _edited();
    // Its boxes are gone after the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
  }

  Future<bool> _own(String typed, {_Line? line}) async {
    final i = await showDialog<Ingredient>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OwnIngredientDialog(old: line?.ingredient, name: typed),
    );
    if (i == null || !mounted) return false;
    if (line == null) {
      _add(i);
    } else {
      line.ingredient = i;
      _edited();
    }
    return true;
  }

  // ---------- save and delete ----------

  String? get _nameError => FoodRules.name(_name.text);
  String? get _altError => FoodRules.name(_alt.text, required: false);

  bool get _formOk =>
      _nameError == null &&
      _altError == null &&
      _lines.isNotEmpty &&
      _lines.every((l) => l.error == null);

  void _toList() => context.go(AdminPage.dishes.route);

  /// Back to where it was opened from.
  void _back() {
    final food = widget.foodId;
    food == null || food == DishPage.unknown
        ? _toList()
        : context.go(AdminRoutes.food(food));
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _problem = _formOk
          ? null
          : _lines.isEmpty
          ? 'Add at least one ingredient.'
          : 'Check the boxes marked in red.';
    });
    if (!_formOk) return;
    final repo = ref.read(adminDishesRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final alt = _alt.text.trim();
    final input = DishInput(
      name: _name.text.trim(),
      altName: alt.isEmpty ? null : alt,
      lines: [for (final l in _lines) l.value!],
    );
    setState(() => _busy = true);
    try {
      if (_isNew) {
        await repo.add(input);
      } else {
        await repo.save(_dish!, input);
      }
      if (!mounted) return;
      _unsaved.any = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text('${input.name} was ${_isNew ? 'added' : 'saved'}.'),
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
    final d = _dish!;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteDishDialog(d),
    );
    if (done != true || !mounted) return;
    _unsaved.any = false;
    messenger.showSnackBar(SnackBar(content: Text('${d.name} was deleted.')));
    _toList();
  }

  // ---------- what it shows ----------

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BackPill(onPressed: _back),
          ),
          const SizedBox(height: 18),
          if (_loadError != null) ...[
            FormMessage(_loadError!),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: AdminPillButton(label: 'Try Again', onPressed: _retry),
            ),
          ] else if (!_ready)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            _header(),
            const SizedBox(height: 18),
            _cards(twoColumns: box.maxWidth >= wideWindow),
            if (_problem != null) ...[
              FormMessage(_problem!),
              const SizedBox(height: 14),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: GradientButton(
                  key: const Key('save-dish'),
                  label: _isNew ? 'Add Dish' : 'Save Changes',
                  busy: _busy,
                  onPressed: _isNew || _changed ? _save : null,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _header() {
    final d = _dish;
    const title = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);
    if (d == null) return const Text('Add Dish', style: title);
    return Wrap(
      spacing: 20,
      runSpacing: 14,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(d.name, style: title),
            const SizedBox(height: 6),
            LevelBadge(d.addedByText),
          ],
        ),
        AdminPillButton(
          key: const Key('delete-dish'),
          label: 'Delete Dish',
          icon: Icons.delete_outline_rounded,
          danger: true,
          onPressed: _busy ? null : _delete,
        ),
      ],
    );
  }

  Widget _cards({required bool twoColumns}) {
    Widget column(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in cards)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: c),
      ],
    );
    if (!twoColumns) {
      return column([_namesCard(), _ingredientsCard(), _servingCard()]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: column([_namesCard(), _ingredientsCard()])),
        const SizedBox(width: 14),
        Expanded(flex: 2, child: column([_servingCard()])),
      ],
    );
  }

  Widget _namesCard() => FormCard('Dish', [
    LabeledField(
      label: 'English Name',
      controller: _name,
      fieldKey: const Key('dish-name'),
      error: _tried ? _nameError : null,
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Filipino Name',
      optional: true,
      controller: _alt,
      fieldKey: const Key('dish-alt-name'),
      error: _tried ? _altError : null,
      onChanged: _edited,
    ),
  ]);

  Widget _ingredientsCard() => FormCard('Ingredients for one serving', [
    const Text(
      'Pick each food the way it was weighed: raw and cooked have very '
      'different calories. A food\'s usual portion is filled in by itself; '
      'change it when this dish has more or less.',
      style: adminMuted,
    ),
    for (final (index, l) in _lines.indexed)
      _LineRow(
        l,
        key: ObjectKey(l),
        index: index,
        tried: _tried,
        onChanged: _edited,
        onEdit: l.ingredient.isOwn ? () => _own('', line: l) : null,
        onRemove: () => _remove(l),
      ),
    if (_lines.contains(_foodLine) &&
        !_usualPortion &&
        FoodRules.number(_foodLine!.grams.text) == DishPage.tableGrams)
      const Text(
        '100 g is the food list\'s amount, not a real serving size (FNRI gives '
        'none). Change it if you know the real one.',
        style: adminMuted,
      ),
    IngredientSearch(
      onPick: (f) => _add(Ingredient.food(f), grams: f.values.portionGrams),
      onOwn: _own,
    ),
  ]);

  Widget _servingCard() {
    final s = _serving;
    final missing = _lines.where((l) => l.error != null).length;
    return FormCard('One serving', [
      if (_countError != null) ...[
        FormMessage(_countError!),
        Align(
          alignment: Alignment.centerLeft,
          child: AdminPillButton(label: 'Try Again', onPressed: _countSoon),
        ),
      ] else if (s == null)
        const Text(
          'Add an ingredient and its grams to see the numbers.',
          style: adminMuted,
        )
      else ...[
        // Faded while newer numbers are on their way.
        Opacity(
          opacity: _counting ? 0.45 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _value('Total', '${FoodRules.text(s.grams)} g'),
              _value('Calories', '${FoodRules.text(s.kcal)} kcal'),
              _value('Protein', '${FoodRules.text(s.protein)} g'),
              _value('Carbs', '${FoodRules.text(s.carbs)} g'),
              _value('Fat', '${FoodRules.text(s.fat)} g'),
              if (s.allergens.isEmpty)
                _value('Allergens', 'None known')
              else ...[
                const SizedBox(height: 8),
                AllergenPills(allergens: s.allergens),
              ],
            ],
          ),
        ),
        if (missing > 0)
          Text(
            '$missing ingredient${missing == 1 ? '' : 's'} without grams '
            '${missing == 1 ? 'is' : 'are'} not counted yet.',
            style: adminMuted,
          ),
        if (s.grams > DishPage.oddGrams || s.kcal > DishPage.oddKcal)
          const WarningText(
            'That is a lot for one serving. Check the grams for a typing '
            'mistake.',
          ),
      ],
      const Text(
        'Allergens come only from the ingredients\' tags. "None known" does '
        'not mean the dish is safe.',
        style: adminMuted,
      ),
    ]);
  }

  static Widget _value(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: adminMuted)),
        Text(
          value,
          key: Key('serving-${label.toLowerCase()}'),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// An ingredient with its grams.
class _LineRow extends StatelessWidget {
  const _LineRow(
    this.line, {
    super.key,
    required this.index,
    required this.tried,
    required this.onChanged,
    required this.onEdit,
    required this.onRemove,
  });

  final _Line line;
  final int index;
  final bool tried;
  final ValueChanged<String> onChanged;

  /// Only for a typed-in ingredient.
  final VoidCallback? onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final i = line.ingredient;
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminNames(i.name, i.altName),
        Text(
          '${FoodRules.text(i.kcal)} kcal / 100 g'
          '${i.isOwn ? ' • Typed in' : ''}',
          style: adminMuted,
        ),
      ],
    );
    final controls = [
      SizedBox(
        width: 120,
        child: TextField(
          key: Key('grams-$index'),
          controller: line.grams,
          focusNode: line.focus,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: amountFormatters,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: 'Grams',
            suffixText: 'g',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            errorText: tried || line.grams.text.isNotEmpty ? line.error : null,
            errorMaxLines: 3,
          ),
        ),
      ),
      if (onEdit != null)
        IconButton(
          key: Key('edit-line-$index'),
          tooltip: 'Edit ingredient',
          icon: const Icon(Icons.edit_outlined, size: 20),
          onPressed: onEdit,
        ),
      IconButton(
        key: Key('remove-line-$index'),
        tooltip: 'Remove',
        icon: const Icon(Icons.close_rounded, size: 20),
        onPressed: onRemove,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < 420
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                names,
                const SizedBox(height: 6),
                Row(children: controls),
              ],
            )
          : Row(
              children: [
                Expanded(child: names),
                const SizedBox(width: 12),
                ...controls,
              ],
            ),
    );
  }
}

class _DeleteDishDialog extends ConsumerStatefulWidget {
  const _DeleteDishDialog(this.dish);
  final AdminDish dish;

  @override
  ConsumerState<_DeleteDishDialog> createState() => _DeleteDishDialogState();
}

class _DeleteDishDialogState extends ConsumerState<_DeleteDishDialog> {
  bool _busy = false;
  String? _problem;

  Future<void> _submit() async {
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await ref.read(adminDishesRepositoryProvider).delete(widget.dish.id);
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = e.message;
      });
      await leaveIfAccessLost(e, auth, messenger);
    }
  }

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: 'Delete this dish?',
    busy: _busy,
    children: [
      Text(
        widget.dish.name,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 14),
      const Text(
        '•  Nobody gets it in Recommended Meals any more\n'
        '•  Its typed-in ingredients go with it; foods from the food list '
        'stay\n'
        '•  Food already logged stays as it was',
        style: adminMuted,
      ),
      const SizedBox(height: 10),
      const Text(
        'This cannot be undone.',
        style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 20),
      if (_problem != null) ...[
        FormMessage(_problem!),
        const SizedBox(height: 14),
      ],
      AdminDeleteButton(
        key: const Key('confirm-delete-dish'),
        label: 'Delete Dish',
        busy: _busy,
        onPressed: _submit,
      ),
      const SizedBox(height: 6),
      AdminLink(
        label: 'Cancel',
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
    ],
  );
}
