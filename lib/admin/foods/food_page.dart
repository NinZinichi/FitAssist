import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/features.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/back_pill.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../admin_router.dart';
import '../auth/admin_card.dart' show AdminLink;
import '../shell/admin_widgets.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_foods_repository.dart';
import 'food_form_parts.dart';
import 'food_rules.dart';

/// One food: change it, tag its allergens, delete it. [id] null = Add Food.
/// The fields are the FNRI table's own columns (Allen, 2026-12-21).
class FoodPage extends ConsumerStatefulWidget {
  const FoodPage({super.key, this.id});

  final int? id;

  /// For an address with something that is not a number.
  static const unknown = -1;

  @override
  ConsumerState<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends ConsumerState<FoodPage> {
  final _name = TextEditingController();
  final _alt = TextEditingController();
  final _edible = TextEditingController();
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();
  final _fiber = TextEditingController();
  final _sugars = TextEditingController();
  final _sodium = TextEditingController();
  final _portion = TextEditingController();
  final _portionName = TextEditingController();
  final _sizes = TextEditingController();
  final _big = TextEditingController();
  final _small = TextEditingController();
  final _words = TextEditingController();
  bool _common = false;
  bool _shown = true;
  String? _group;
  FoodAllergens _tags = FoodAllergens.none;

  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);
  FoodDetails? _details;

  /// The form as it was opened, to know whether something changed.
  String _opened = '';
  bool _ready = false;
  bool _tried = false;
  bool _busy = false;
  String? _loadError;
  String? _problem;

  bool get _isNew => widget.id == null;
  AdminFood? get _food => _details?.food;
  bool get _hasCups => _food?.cupGrams != null;

  List<TextEditingController> get _boxes => [
    _name, _alt, _edible, _kcal, _protein, //
    _carbs, _fat, _fiber, _sugars, _sodium, _portion, _portionName,
    _sizes, _big, _small, _words,
  ];

  String get _state => [
    for (final b in _boxes) b.text.trim(),
    _group,
    _shown,
    _common,
    for (final a in Allergens.all) AllergenTag.of(_tags, a.value).name,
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
    for (final b in _boxes) {
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final d = await ref
          .read(adminFoodsRepositoryProvider)
          .details(widget.id!);
      if (!mounted) return;
      setState(() {
        if (d == null) {
          _loadError = 'This food no longer exists.';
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

  void _fill(FoodDetails d) {
    final v = d.food.values;
    _details = d;
    _name.text = v.name;
    _alt.text = v.altName ?? '';
    _group = v.group;
    _edible.text = FoodRules.text(v.ediblePct);
    _kcal.text = FoodRules.text(v.kcal);
    _protein.text = FoodRules.text(v.protein);
    _carbs.text = FoodRules.text(v.carbs);
    _fat.text = FoodRules.text(v.fat);
    _fiber.text = FoodRules.text(v.fiber);
    _sugars.text = FoodRules.text(v.sugars);
    _sodium.text = FoodRules.text(v.sodium);
    _portion.text = FoodRules.text(v.portionGrams);
    _portionName.text = v.portionName ?? '';
    _sizes.text = FoodRules.sizesText(v.morePortions);
    _big.text = v.everydayName ?? '';
    _small.text = v.everydayNameEn ?? '';
    _words.text = v.searchWords ?? '';
    _common = v.common;
    _shown = v.showToUsers;
    _tags = v.allergens;
    _opened = _state;
    _ready = true;
  }

  void _retry() {
    setState(() => _loadError = null);
    _load();
  }

  void _edited([String? _]) => setState(() {
    _problem = null;
    _unsaved.any = _changed;
  });

  void _back() => context.go(AdminPage.foods.route);

  // ---------- checks ----------

  String? get _nameError => FoodRules.name(_name.text);
  String? get _altError => FoodRules.name(_alt.text, required: false);
  String? get _groupError => _group == null ? 'Pick a food group' : null;
  String? get _edibleError =>
      FoodRules.amount(_edible.text, max: 100, aboveZero: true);
  String? get _kcalError =>
      FoodRules.amount(_kcal.text, max: 900, required: true);
  String? get _portionError => FoodRules.amount(
    _portion.text,
    max: 1000,
    required: _hasCups,
    aboveZero: true,
  );
  String? get _portionNameError {
    final t = _portionName.text.trim();
    if (t.length > 40) return 'Use at most 40 letters';
    return t.isNotEmpty && _portion.text.trim().isEmpty
        ? 'Enter its grams too'
        : null;
  }

  String? get _sizesError => FoodRules.sizes(_sizes.text) == null
      ? 'Write it like this: 1 small piece = 30; 1 big piece = 90'
      : null;
  String? get _bigError =>
      _big.text.trim().isEmpty && _small.text.trim().isNotEmpty
      ? 'Enter the big name too'
      : FoodRules.name(_big.text, required: false);
  String? get _smallError => FoodRules.name(_small.text, required: false);
  String? get _wordsError =>
      _words.text.trim().length > 300 ? 'Use at most 300 letters' : null;

  String? get _sodiumError => FoodRules.amount(_sodium.text, max: 100000);

  static String? _grams(TextEditingController c, {bool required = false}) =>
      FoodRules.amount(c.text, max: 100, required: required);

  String? get _totalError {
    final p = FoodRules.number(_protein.text);
    final c = FoodRules.number(_carbs.text);
    final f = FoodRules.number(_fat.text);
    return p == null || c == null || f == null
        ? null
        : FoodRules.total(p, c, f);
  }

  bool get _formOk => [
    _nameError,
    _altError,
    _groupError,
    _edibleError,
    _kcalError,
    _grams(_protein, required: true),
    _grams(_carbs, required: true),
    _grams(_fat, required: true),
    _grams(_fiber),
    _grams(_sugars),
    _sodiumError,
    _portionError,
    _portionNameError,
    _sizesError,
    _bigError,
    _smallError,
    _wordsError,
    _totalError,
  ].every((e) => e == null);

  // ---------- save and delete ----------

  static String? _textOf(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  FoodInput _input() {
    final alt = _alt.text.trim();
    final portionName = _portionName.text.trim();
    return FoodInput(
      name: _name.text.trim(),
      altName: alt.isEmpty ? null : alt,
      group: _group!,
      ediblePct: FoodRules.number(_edible.text),
      kcal: FoodRules.number(_kcal.text)!,
      protein: FoodRules.number(_protein.text)!,
      carbs: FoodRules.number(_carbs.text)!,
      fat: FoodRules.number(_fat.text)!,
      fiber: FoodRules.number(_fiber.text),
      sugars: FoodRules.number(_sugars.text),
      sodium: FoodRules.number(_sodium.text),
      allergens: _tags,
      portionGrams: FoodRules.number(_portion.text),
      portionName: portionName.isEmpty ? null : portionName,
      showToUsers: _shown,
      everydayName: _textOf(_big),
      everydayNameEn: _textOf(_small),
      searchWords: _textOf(_words),
      common: _common,
      morePortions: FoodRules.sizes(_sizes.text)!,
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _problem = _formOk ? null : 'Check the boxes marked in red.';
    });
    if (!_formOk) return;
    final repo = ref.read(adminFoodsRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final input = _input();
    setState(() => _busy = true);
    try {
      if (_isNew) {
        await repo.add(input);
      } else {
        await repo.save(_food!, input);
      }
      if (!mounted) return;
      _unsaved.any = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text('${input.name} was ${_isNew ? 'added' : 'saved'}.'),
        ),
      );
      _back();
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
    final d = _details!;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteFoodDialog(d),
    );
    if (done != true || !mounted) return;
    _unsaved.any = false;
    messenger.showSnackBar(
      SnackBar(content: Text('${d.food.values.name} was deleted.')),
    );
    _back();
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
            ..._cards(twoColumns: box.maxWidth >= wideWindow),
            if (_problem != null) ...[
              FormMessage(_problem!),
              const SizedBox(height: 14),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: GradientButton(
                  key: const Key('save-food'),
                  label: _isNew ? 'Add Food' : 'Save Changes',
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
    final f = _food;
    const title = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);
    if (f == null) return const Text('Add Food', style: title);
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
            Text(f.values.name, style: title),
            const SizedBox(height: 6),
            LevelBadge(switch (f.source) {
              FoodSource.fnri => 'FNRI ${f.fctId}',
              FoodSource.edited => 'FNRI ${f.fctId}, edited',
              FoodSource.added => f.addedByText,
            }),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            // With unsaved changes, leaving asks "Discard changes?" first.
            if (Features.dishes)
              AdminPillButton(
                key: const Key('add-to-dishes'),
                label: 'Add to Dishes',
                icon: Icons.ramen_dining_outlined,
                onPressed: _busy
                    ? null
                    : () => context.go(AdminRoutes.newDishFrom(f.id)),
              ),
            AdminPillButton(
              key: const Key('delete-food'),
              label: 'Delete Food',
              icon: Icons.delete_outline_rounded,
              danger: true,
              onPressed: _busy ? null : _delete,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _cards({required bool twoColumns}) {
    Widget column(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in cards)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: c),
      ],
    );
    final left = [
      _foodCard(),
      _usersCard(),
      if (!_isNew && Features.dishes) _usesCard(),
    ];
    if (!twoColumns) {
      return [
        column([
          ...left.take(2),
          _portionsCard(),
          _valuesCard(),
          _allergensCard(),
          ...left.skip(2),
        ]),
      ];
    }
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: column([...left.take(2), _allergensCard()])),
          const SizedBox(width: 14),
          Expanded(
            child: column([_valuesCard(), _portionsCard(), ...left.skip(2)]),
          ),
        ],
      ),
    ];
  }

  Widget _foodCard() => FormCard('Food', [
    if (!_isNew)
      const Text(
        'Keep it the same food. For a different one, use Add Food.',
        style: adminMuted,
      ),
    LabeledField(
      label: 'English Name',
      controller: _name,
      fieldKey: const Key('food-name'),
      error: _tried ? _nameError : null,
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Filipino Name',
      optional: true,
      controller: _alt,
      fieldKey: const Key('food-alt-name'),
      error: _tried ? _altError : null,
      onChanged: _edited,
    ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Food Group',
          style: TextStyle(
            color: AppColors.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: const Key('food-group'),
          initialValue: _group,
          isExpanded: true,
          dropdownColor: AppColors.cardGradient.colors.first,
          borderRadius: BorderRadius.circular(16),
          style: const TextStyle(
            fontFamily: 'Inter',
            color: AppColors.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            errorText: _tried ? _groupError : null,
          ),
          hint: const Text('Pick one'),
          items: [
            for (final g in FoodGroups.all)
              DropdownMenuItem(
                value: g.value,
                child: Text(
                  g.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (g) {
            _group = g;
            _edited();
          },
        ),
      ],
    ),
    _number('Edible Portion (%)', 'edible', _edible, _edibleError),
  ]);

  Widget _valuesCard() {
    final warnings = FoodRules.warnings(
      kcal: FoodRules.number(_kcal.text),
      protein: FoodRules.number(_protein.text),
      carbs: FoodRules.number(_carbs.text),
      fat: FoodRules.number(_fat.text),
      fiber: FoodRules.number(_fiber.text),
      sugars: FoodRules.number(_sugars.text),
    );
    return FormCard('Values per 100 g', [
      const Text(
        'For 100 g of the part you eat. Leave a box empty when there is no '
        'data; 0 means it really has none.',
        style: adminMuted,
      ),
      _number('Calories (kcal)', 'kcal', _kcal, _kcalError, required: true),
      _number(
        'Protein (g)',
        'protein',
        _protein,
        _grams(_protein, required: true),
        required: true,
      ),
      _number(
        'Carbohydrate, total (g)',
        'carbs',
        _carbs,
        _grams(_carbs, required: true),
        required: true,
      ),
      _number(
        'Fat (g)',
        'fat',
        _fat,
        _grams(_fat, required: true),
        required: true,
      ),
      _number('Fiber (g)', 'fiber', _fiber, _grams(_fiber)),
      _number('Sugars (g)', 'sugars', _sugars, _grams(_sugars)),
      _number('Sodium (mg)', 'sodium', _sodium, _sodiumError),
      if (_totalError != null) FormMessage(_totalError!),
      for (final w in warnings) WarningText(w),
    ]);
  }

  /// Our own settings, not FNRI's: how users find the food and see it.
  Widget _usersCard() => FormCard('What users see', [
    const Text(
      'The app shows these names instead of the ones above. Food already '
      'logged keeps its old name.',
      style: adminMuted,
    ),
    LabeledField(
      label: 'Big Name, e.g. Kanin',
      optional: true,
      controller: _big,
      fieldKey: const Key('food-big-name'),
      error: _bigError,
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Small Name, e.g. White rice, cooked',
      optional: true,
      controller: _small,
      fieldKey: const Key('food-small-name'),
      error: _smallError,
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Search Words, with commas between',
      optional: true,
      controller: _words,
      fieldKey: const Key('food-words'),
      hint: 'kanin, sinaing, white rice',
      error: _wordsError,
      onChanged: _edited,
    ),
    const Text(
      'Search words only help people find the food. Users never see them.',
      style: adminMuted,
    ),
    _switch('Common food', 'food-common', _common, (v) => _common = v),
    const Text('Common foods come first in the search.', style: adminMuted),
    _switch('Show to users', 'food-shown', _shown, (v) => _shown = v),
    Text(
      _shown
          ? 'Users can find it when they log food.'
          : 'Users cannot find it when they log food. You can still use it '
                'in dishes, and users can still pick it as a food to avoid.',
      style: adminMuted,
    ),
  ]);

  Widget _switch(
    String label,
    String key,
    bool value,
    ValueChanged<bool> set,
  ) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      Semantics(
        label: label,
        child: Switch(
          key: Key(key),
          value: value,
          onChanged: (v) {
            set(v);
            _edited();
          },
        ),
      ),
    ],
  );

  /// Also our own: the sizes users tap, and what the AI coach counts in.
  Widget _portionsCard() {
    final grams = _portionError == null
        ? FoodRules.number(_portion.text)
        : null;
    final kcal = FoodRules.number(_kcal.text);
    return FormCard('Portions', [
      Text(
        _hasCups
            ? 'Users log this food in cups. The AI coach uses 1 cup as one '
                  'portion in its meals.'
            : 'Users start with the usual portion when they log this food. '
                  'The AI coach only puts common foods that have one in its '
                  'meals.',
        style: adminMuted,
      ),
      _number(
        _hasCups ? 'Grams in 1 Cup' : 'Usual Portion (g)',
        'portion',
        _portion,
        _portionError,
        required: _hasCups,
      ),
      if (!_hasCups)
        LabeledField(
          label: 'What That Is, e.g. 1 piece',
          optional: true,
          controller: _portionName,
          fieldKey: const Key('food-portion-name'),
          error: _tried || _portionName.text.isNotEmpty
              ? _portionNameError
              : null,
          onChanged: _edited,
        ),
      if (grams != null && kcal != null)
        Text(
          '${FoodRules.text(grams)} g = ${(kcal * grams / 100).round()} kcal',
          key: const Key('portion-kcal'),
          style: adminMuted,
        ),
      if (!_hasCups)
        LabeledField(
          label: 'Other Sizes, in grams',
          optional: true,
          controller: _sizes,
          fieldKey: const Key('food-sizes'),
          hint: '1 small piece = 30; 1 big piece = 90',
          error: _sizesError,
          onChanged: _edited,
        ),
    ]);
  }

  Widget _number(
    String label,
    String key,
    TextEditingController controller,
    String? error, {
    bool required = false,
  }) => AmountField(
    label: label,
    controller: controller,
    fieldKey: Key('food-$key'),
    error: error,
    tried: _tried,
    required: required,
    onChanged: _edited,
  );

  Widget _allergensCard() => FormCard('Allergens', [
    AllergenTagPicker(
      value: _tags,
      onChanged: (t) {
        _tags = t;
        _edited();
      },
    ),
  ]);

  Widget _usesCard() {
    final dishes = _details!.dishes;
    return FormCard('Used in dishes', [
      Text(
        dishes.isEmpty ? 'None' : dishes.join('\n'),
        style: const TextStyle(fontSize: 13, height: 1.5),
      ),
      if (dishes.isNotEmpty)
        const Text(
          'A change here also changes these dishes. Food already logged '
          'stays as it was.',
          style: adminMuted,
        ),
    ]);
  }
}

/// Says what deleting does; a food used in a dish cannot be deleted.
class _DeleteFoodDialog extends ConsumerStatefulWidget {
  const _DeleteFoodDialog(this.details);
  final FoodDetails details;

  @override
  ConsumerState<_DeleteFoodDialog> createState() => _DeleteFoodDialogState();
}

class _DeleteFoodDialogState extends ConsumerState<_DeleteFoodDialog> {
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
      await ref
          .read(adminFoodsRepositoryProvider)
          .delete(widget.details.food.id);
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
  Widget build(BuildContext context) {
    final d = widget.details;
    final n = d.avoidedBy;
    final name = Text(
      d.food.values.name,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    );
    if (d.dishes.isNotEmpty) {
      return AdminDialog(
        title: "This food can't be deleted yet",
        children: [
          name,
          const SizedBox(height: 14),
          Text(
            'It is used in:\n'
            '${d.dishes.map((x) => '•  $x').join('\n')}\n\n'
            'Take it out of the dish first.',
            style: adminMuted,
          ),
          const SizedBox(height: 20),
          GradientButton(
            label: 'OK',
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      );
    }
    return AdminDialog(
      title: 'Delete this food?',
      busy: _busy,
      children: [
        name,
        const SizedBox(height: 14),
        Text(
          '•  Nobody can search or log it any more\n'
          '•  Food already logged stays as it was'
          '${n == 0 ? '' : '\n•  It comes off the foods to avoid of $n '
                    'user${n == 1 ? '' : 's'}'}'
          '${d.food.cupGrams == null ? '' : '\n•  It is the only food with '
                    'cups: nobody can log rice in cups any more'}',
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
          key: const Key('confirm-delete-food'),
          label: 'Delete Food',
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
}
