import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../../onboarding/presentation/widgets/choice_widgets.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/presentation/profile_dialogs.dart';
import '../data/nutrition_providers.dart';
import '../domain/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import '../data/supabase_nutrition_repository.dart' show MealMessages;
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// Log a food (from search) or edit a log (from the food log).
/// The user enters only the amount (grams; cups for rice A020) and the
/// date (today or an earlier day back to sign-up, never the future).
/// The preview uses formula 6 on the food's per-100 g values; the saved
/// numbers are worked out by the database. An edit changes only the
/// amount and the date; Delete asks first.
class FoodLogScreen extends ConsumerStatefulWidget {
  const FoodLogScreen({super.key, this.food, this.dish, this.meal, this.log})
    : assert(
        (food != null ? 1 : 0) +
                (dish != null ? 1 : 0) +
                (log != null ? 1 : 0) ==
            1,
      );

  /// A new log of this food.
  final Food? food;

  /// A new log of this recommended meal, in servings (step 2.7l).
  final Dish? dish;

  /// The meal picked on the search screen (new log).
  final Meal? meal;

  /// Editing this log.
  final FoodLog? log;

  @override
  ConsumerState<FoodLogScreen> createState() => _FoodLogScreenState();
}

class _FoodLogScreenState extends ConsumerState<FoodLogScreen> {
  late final NutritionController _controller;
  late final TextEditingController _grams;
  late bool _useCups;
  late double _cups;

  /// Servings of a dish (step 2.7l).
  late double _servings;

  /// The size tapped ("1 piece") and how many; null = typing grams. Only
  /// for a new log: it is saved in grams.
  Portion? _portion;
  double _portionCount = 1;
  late DateTime _date;

  /// Meal and time eaten (step 2.7e); an old log may have no meal.
  Meal? _meal;
  late int _minute;
  bool _amountTouched = false;
  bool _busy = false;
  String? _error;
  String? _gramsError;

  /// Allergen tags: from the food (new log) or looked up for an edit.
  FoodAllergens _allergens = FoodAllergens.none;

  bool get _isEdit => widget.log != null;

  /// A dish is logged in servings, not grams (step 2.7l).
  bool get _isDish => widget.dish != null || (widget.log?.isDish ?? false);

  // A new log uses the food or dish; an edit uses the log's saved copies.
  Food? get _food => widget.food;
  Dish? get _dish => widget.dish;

  /// Filipino name big, English name small under it.
  String get _name =>
      _food?.displayName ?? _dish?.displayName ?? widget.log!.displayName;
  String? get _smallName => _food != null
      ? _food!.smallName
      : _dish != null
      ? (_dish!.altName == null ? null : _dish!.name)
      : (widget.log!.foodAltName == null ? null : widget.log!.foodName);

  /// Sizes to tap (rice keeps its own cups).
  List<Portion> get _portions =>
      _cupGrams == null ? _food?.portions ?? const [] : const [];
  Nutrients get _per100 => _food?.per100 ?? _dish?.per100 ?? widget.log!.per100;
  double? get _cupGrams =>
      _isDish ? null : (_food != null ? _food!.cupGrams : widget.log!.cupGrams);

  /// Grams in one serving (dish only).
  double get _servingGrams => _dish?.servingGrams ?? widget.log!.servingGrams!;

  // Tags are only a hint: if they cannot load, the screen works without them.
  Future<void> _loadAllergens(int id, {bool dish = false}) async {
    try {
      final a = dish
          ? await _controller.dishAllergensOf(id)
          : await _controller.allergensOf(id);
      if (mounted) setState(() => _allergens = a);
    } on Object {
      return;
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = ref.read(nutritionControllerProvider);
    final log = widget.log;
    _allergens =
        widget.food?.allergens ?? widget.dish?.allergens ?? FoodAllergens.none;
    final foodId = log?.foodId;
    final dishId = log?.dishId;
    if (log != null && foodId != null) _loadAllergens(foodId);
    if (log != null && dishId != null) _loadAllergens(dishId, dish: true);
    _servings = log?.servings ?? 1;
    _date = log?.date ?? _controller.today;
    // An old log keeps "no meal" until the user picks one (no guessing).
    _meal = log != null
        ? log.meal
        : widget.meal ?? Meal.forMinute(_controller.nowMinute);
    _minute = log?.eatenMinute ?? _controller.nowMinute;
    _useCups = _cupGrams != null && (log == null || log.cups != null);
    _cups = log?.cups ?? 1;
    _portion = _portions.firstOrNull;
    // A food without a usual portion starts at 100 g, the amount the FNRI
    // values are given for.
    _grams = TextEditingController(
      text: log == null
          ? (_useCups ? '' : '100')
          : (log.cups != null ? '' : _gramsField(log.grams)),
    );
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  static String _gramsField(double g) {
    final r = (g * 10).round() / 10;
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
  }

  /// Grams for the preview, or null when the box is not filled in right.
  double? get _previewGrams {
    if (_isDish) return _servings * _servingGrams;
    if (_useCups) return NutritionRules.cupsToGrams(_cups, _cupGrams!);
    final portion = _portion;
    if (portion != null) {
      return NutritionRules.portionGrams(_portionCount, portion.grams);
    }
    final log = widget.log;
    if (log != null && log.cups == null && !_amountTouched) return log.grams;
    return NutritionRules.parseGrams(_grams.text);
  }

  Future<void> _pickDate() async {
    final today = _controller.today;
    final first = _controller.firstDay ?? DateTime.utc(today.year - 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_date.year, _date.month, _date.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: 'Which day did you eat it?',
    );
    if (picked != null && mounted) {
      setState(
        () => _date = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
      helpText: 'What time did you eat it?',
    );
    if (picked == null || !mounted) return;
    final minute = picked.hour * 60 + picked.minute;
    setState(() {
      if (NutritionRules.timeIsLater(_date, minute, _controller.now())) {
        _error = MealMessages.laterTime;
      } else {
        _minute = minute;
        _error = null;
      }
    });
  }

  Future<void> _save() async {
    double? grams;
    double? cups;
    if (_isDish) {
      // Servings only: the database works out the grams.
    } else if (_useCups) {
      cups = _cups;
    } else if (_portion != null) {
      grams = _previewGrams;
    } else {
      final log = widget.log;
      if (log != null && log.cups == null && !_amountTouched) {
        grams = log.grams; // only the date changed
      } else {
        final err = NutritionRules.gramsError(_grams.text);
        if (err != null) {
          setState(() => _gramsError = err);
          return;
        }
        grams = NutritionRules.parseGrams(_grams.text);
      }
    }
    if (!NutritionRules.dateOk(
      _date,
      _controller.today,
      _controller.firstDay,
    )) {
      setState(() => _error = 'Pick today or an earlier day.');
      return;
    }
    final meal = _meal;
    if (meal == null && !_isEdit) {
      setState(() => _error = MealMessages.noMeal);
      return;
    }
    if (NutritionRules.timeIsLater(_date, _minute, _controller.now())) {
      setState(() => _error = MealMessages.laterTime);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        await _controller.update(
          log: widget.log!,
          date: _date,
          eatenMinute: _minute,
          meal: meal,
          grams: grams,
          cups: cups,
          servings: _isDish ? _servings : null,
        );
      } else if (_dish != null) {
        await _controller.addDish(
          dish: _dish!,
          date: _date,
          meal: meal!,
          eatenMinute: _minute,
          servings: _servings,
        );
      } else {
        await _controller.add(
          food: widget.food!,
          date: _date,
          meal: meal!,
          eatenMinute: _minute,
          grams: grams,
          cups: cups,
        );
      }
      if (mounted) context.pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _delete() async {
    final log = widget.log!;
    final ok = await confirmDialog(
      context,
      title: _isDish ? 'Delete this meal?' : 'Delete this food?',
      message:
          '${log.displayName} (${_isDish ? NutritionRules.servingsText(log.servings!) : NutritionRules.amountText(log.grams, log.cups)}) '
          'will be removed from your food log. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _controller.delete(log);
      if (mounted) context.pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final grams = _previewGrams;
    final eaten = grams == null ? null : _per100.scaled(grams);
    final log = widget.log;
    final bottom = <Widget>[
      if (_error != null) ...[FormMessage(_error!), const SizedBox(height: 12)],
      GradientButton(
        key: const Key('save-food-log'),
        label: _isEdit ? 'Save Changes' : 'Save Food Log',
        busy: _busy,
        onPressed: _busy ? null : _save,
      ),
      if (_isEdit) ...[
        const SizedBox(height: 10),
        SecondaryButton(
          key: const Key('delete-food-log'),
          label: 'Delete',
          danger: true,
          onPressed: _busy ? null : _delete,
        ),
      ],
    ];
    return AuthPage(
      title: _isEdit ? 'Edit Food Log' : (_isDish ? 'Log Meal' : 'Log Food'),
      onBack: () => context.pop(),
      bottom: bottom,
      children: [
        Text(
          _name,
          key: const Key('log-food-name'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (_smallName != null) ...[
          const SizedBox(height: 2),
          Text(
            _smallName!,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        if (!_allergens.isEmpty) ...[
          const SizedBox(height: 8),
          AllergenPills(
            key: const Key('log-allergens'),
            allergens: _allergens,
            userAllergens:
                ref.read(profileControllerProvider).profile?.allergens ??
                const {},
          ),
        ],
        if (log != null && log.foodRemoved) ...[
          const SizedBox(height: 6),
          Text(
            _isDish
                ? 'No longer a recommended meal. This log keeps the values '
                      'saved when you logged it.'
                : 'No longer in the food list. This log keeps the values '
                      'saved when you logged it.',
            key: Key('food-removed-note'),
            style: TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ],
        const SizedBox(height: 14),
        if (_isDish)
          _ServingPanel(per100: _per100, servingGrams: _servingGrams)
        else
          _Per100Panel(per100: _per100, cupGrams: _cupGrams, food: _food),
        const SizedBox(height: 18),
        const Text(
          'Meal',
          style: TextStyle(
            color: AppColors.accent,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        MealPills(
          selected: _meal,
          onPick: (m) => setState(() {
            _meal = m;
            if (_error == MealMessages.noMeal) _error = null;
          }),
        ),
        const SizedBox(height: 18),
        if (_cupGrams != null) ...[
          Row(
            children: [
              Expanded(
                child: PillChoice(
                  key: const Key('unit-cups'),
                  label: 'Cups',
                  height: 42,
                  selected: _useCups,
                  onTap: () => setState(() {
                    _useCups = true;
                    _amountTouched = true;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillChoice(
                  key: const Key('unit-grams'),
                  label: 'Grams',
                  height: 42,
                  selected: !_useCups,
                  onTap: () => setState(() {
                    if (_useCups && _grams.text.isEmpty) {
                      _grams.text = _gramsField(
                        NutritionRules.cupsToGrams(_cups, _cupGrams!),
                      );
                    }
                    _useCups = false;
                    _amountTouched = true;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (_portions.isNotEmpty) ...[
          _PortionPills(
            portions: _portions,
            selected: _portion,
            onPick: (p) => setState(() {
              final before = _previewGrams;
              if (p == null && _portion != null && before != null) {
                _grams.text = _gramsField(before);
              }
              if (p != _portion) _portionCount = 1;
              _portion = p;
              _gramsError = null;
            }),
          ),
          const SizedBox(height: 14),
        ],
        if (_isDish)
          _ServingsPicker(
            count: _servings,
            grams: _servings * _servingGrams,
            onChanged: (v) => setState(() => _servings = v),
          )
        else if (_portion != null)
          _ServingsPicker(
            title: 'How many?',
            text: NutritionRules.portionText(_portionCount, _portion!.name),
            count: _portionCount,
            grams: _previewGrams!,
            onChanged: (v) => setState(() => _portionCount = v),
          )
        else if (_useCups)
          _CupsPicker(
            cups: _cups,
            cupGrams: _cupGrams!,
            onChanged: (c) => setState(() {
              _cups = c;
              _amountTouched = true;
            }),
          )
        else ...[
          LabeledField(
            label: 'Grams eaten',
            controller: _grams,
            fieldKey: const Key('grams'),
            hint: 'e.g. 150',
            error: _gramsError,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (_) => setState(() {
              _amountTouched = true;
              _gramsError = null;
            }),
          ),
          const SizedBox(height: 6),
          const Text(
            'Weigh only the part you eat (no bones, shells or peel).',
            key: Key('weigh-hint'),
            style: TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ],
        const SizedBox(height: 16),
        _DateRow(date: _date, today: _controller.today, onTap: _pickDate),
        const SizedBox(height: 10),
        _PickRow(
          rowKey: const Key('log-time'),
          valueKey: const Key('log-time-text'),
          icon: Icons.schedule,
          label: 'Time',
          value: NutritionRules.timeText(_minute),
          onTap: _pickTime,
        ),
        const SizedBox(height: 16),
        _PreviewPanel(eaten: eaten),
      ],
    );
  }
}

class _Per100Panel extends StatelessWidget {
  const _Per100Panel({required this.per100, required this.cupGrams, this.food});
  final Nutrients per100;
  final double? cupGrams;

  /// A new log's food: shows its FNRI name and ID as the source.
  final Food? food;

  @override
  Widget build(BuildContext context) {
    final cup = cupGrams == null ? null : per100.scaled(cupGrams!).kcal;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${whole(per100.kcal)} kcal / 100 g'
            '${cup == null ? '' : '  ·  ${whole(cup)} kcal / cup'}',
            key: const Key('per-100'),
            style: const TextStyle(
              color: AppColors.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Per 100 g: protein ${_g(per100.proteinG)} · carbs '
            '${_g(per100.carbsG)} · fat ${_g(per100.fatG)}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          if (cupGrams != null)
            Text(
              '1 cup = ${NutritionRules.gramsText(cupGrams!)}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          if (food?.fctId != null)
            Text(
              'Source: FNRI ${food!.fctId}, ${food!.fnriName ?? food!.name}',
              key: const Key('fnri-source'),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
        ],
      ),
    );
  }

  static String _g(double v) => '${v.toStringAsFixed(1)} g';
}

/// A dish's one serving: kcal and macros (formula 6 on its grams).
class _ServingPanel extends StatelessWidget {
  const _ServingPanel({required this.per100, required this.servingGrams});
  final Nutrients per100;
  final double servingGrams;

  @override
  Widget build(BuildContext context) {
    final s = per100.scaled(servingGrams);
    String g(double v) => '${v.toStringAsFixed(1)} g';
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${whole(s.kcal)} kcal / serving',
            key: const Key('per-serving'),
            style: const TextStyle(
              color: AppColors.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Per serving: protein ${g(s.proteinG)} · carbs '
            '${g(s.carbsG)} · fat ${g(s.fatG)}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          Text(
            '1 serving = ${NutritionRules.gramsText(servingGrams)}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// The sizes of a food ("1 piece (60 g)") and "Type grams".
class _PortionPills extends StatelessWidget {
  const _PortionPills({
    required this.portions,
    required this.selected,
    required this.onPick,
  });

  final List<Portion> portions;

  /// Null = typing grams.
  final Portion? selected;
  final ValueChanged<Portion?> onPick;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, p) in portions.indexed) ...[
        PillChoice(
          key: Key('portion-$i'),
          label: '${p.name} (${NutritionRules.gramsText(p.grams)})',
          height: 42,
          selected: selected == p,
          onTap: () => onPick(p),
        ),
        const SizedBox(height: 8),
      ],
      PillChoice(
        key: const Key('portion-grams'),
        label: 'Type my own grams',
        height: 42,
        selected: selected == null,
        onTap: () => onPick(null),
      ),
    ],
  );
}

/// How many servings or pieces: − and + in halves (0.5 to 10), with quick
/// picks.
class _ServingsPicker extends StatelessWidget {
  const _ServingsPicker({
    required this.count,
    required this.grams,
    required this.onChanged,
    this.title = 'Servings eaten',
    this.text,
  });

  final double count;

  /// What [count] weighs.
  final double grams;
  final String title;

  /// The big text; null = "1½ servings".
  final String? text;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    const step = NutritionRules.servingStep;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _RoundButton(
              key: const Key('servings-minus'),
              icon: Icons.remove,
              onTap: count - step >= NutritionRules.minServings
                  ? () => onChanged(count - step)
                  : null,
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    text ?? NutritionRules.servingsText(count),
                    key: const Key('servings-value'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    NutritionRules.gramsText(grams),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            _RoundButton(
              key: const Key('servings-plus'),
              icon: Icons.add,
              // Also never above the most grams one log can hold.
              onTap:
                  count + step <= NutritionRules.maxServings &&
                      grams / count * (count + step) <= NutritionRules.maxGrams
                  ? () => onChanged(count + step)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final q in NutritionRules.quickServings) ...[
              if (q != NutritionRules.quickServings.first)
                const SizedBox(width: 8),
              Expanded(
                child: PillChoice(
                  key: Key('servings-quick-$q'),
                  label: NutritionRules.halvesText(q),
                  height: 38,
                  fontSize: 13,
                  selected: count == q,
                  onTap: () => onChanged(q),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _CupsPicker extends StatelessWidget {
  const _CupsPicker({
    required this.cups,
    required this.cupGrams,
    required this.onChanged,
  });

  final double cups;
  final double cupGrams;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    const step = NutritionRules.cupStep;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Cups eaten',
          style: TextStyle(
            color: AppColors.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _RoundButton(
              key: const Key('cups-minus'),
              icon: Icons.remove,
              onTap: cups - step >= NutritionRules.minCups
                  ? () => onChanged(cups - step)
                  : null,
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    NutritionRules.cupsText(cups),
                    key: const Key('cups-value'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    NutritionRules.gramsText(
                      NutritionRules.cupsToGrams(cups, cupGrams),
                    ),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            _RoundButton(
              key: const Key('cups-plus'),
              icon: Icons.add,
              onTap: cups + step <= NutritionRules.maxCups
                  ? () => onChanged(cups + step)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final q in NutritionRules.quickCups) ...[
              if (q != NutritionRules.quickCups.first) const SizedBox(width: 8),
              Expanded(
                child: PillChoice(
                  key: Key('cups-quick-$q'),
                  label: NutritionRules.cupsText(q).split(' ').first,
                  height: 38,
                  fontSize: 13,
                  selected: cups == q,
                  onTap: () => onChanged(q),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.35 : 1,
    child: Material(
      color: AppColors.buttonFill,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 46, height: 46, child: Icon(icon)),
      ),
    ),
  );
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.date,
    required this.today,
    required this.onTap,
  });
  final DateTime date;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = NutritionRules.sameDay(date, today)
        ? 'Today, ${DateFormat('MMM d').format(date)}'
        : DateFormat('EEE, MMM d, y').format(date);
    return _PickRow(
      rowKey: const Key('log-date'),
      valueKey: const Key('log-date-text'),
      icon: Icons.calendar_today_outlined,
      label: 'Date',
      value: label,
      onTap: onTap,
    );
  }
}

/// A tappable row: icon, label, value and ">" (date and time).
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.rowKey,
    required this.valueKey,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final Key rowKey;
  final Key valueKey;
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: rowKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 18, color: AppColors.textMuted),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                Text(
                  value,
                  key: valueKey,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppColors.textFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the amount adds up to. Fiber, sugars and sodium the FNRI table
/// does not have show "no data", never 0.
class _PreviewPanel extends StatelessWidget {
  const _PreviewPanel({required this.eaten});
  final Nutrients? eaten;

  @override
  Widget build(BuildContext context) {
    final e = eaten;
    String g(double? v, [String unit = 'g']) => e == null
        ? '–'
        : (v == null ? 'no data' : '${v.toStringAsFixed(1)} $unit');
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'You ate',
            style: TextStyle(
              color: AppColors.accent,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            e == null ? '– kcal' : '${whole(e.kcal)} kcal',
            key: const Key('preview-kcal'),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Cell('Protein', g(e?.proteinG), 'preview-protein'),
              _Cell('Carbs', g(e?.carbsG), 'preview-carbs'),
              _Cell('Fat', g(e?.fatG), 'preview-fat'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Cell('Fiber', g(e?.fiberG), 'preview-fiber'),
              _Cell('Sugars', g(e?.sugarsG), 'preview-sugars'),
              _Cell('Sodium', g(e?.sodiumMg, 'mg'), 'preview-sodium'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.label, this.value, this.keyName);
  final String label;
  final String value;
  final String keyName;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
        Text(
          value,
          key: Key(keyName),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: value == 'no data' ? AppColors.textFaint : AppColors.text,
          ),
        ),
      ],
    ),
  );
}
