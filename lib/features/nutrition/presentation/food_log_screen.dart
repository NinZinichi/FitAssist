import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/popup.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../../onboarding/presentation/widgets/choice_widgets.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/presentation/profile_dialogs.dart';
import '../data/nutrition_providers.dart';
import '../data/supabase_nutrition_repository.dart' show MealMessages;
import '../domain/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// Log a food (from search) or edit a log (from the food log).
/// The user enters only the amount (a number and a size: serving, cup, piece
/// or grams; Allen, 2026-12-23) and the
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
  late final TextEditingController _amount;

  /// The sizes this food really has, the usual one first; grams last.
  late final List<_Unit> _units;
  late _Unit _unit;
  late DateTime _date;

  /// Meal and time eaten (step 2.7e); an old log may have no meal.
  Meal? _meal;
  late int _minute;
  bool _amountTouched = false;
  bool _busy = false;
  String? _error;
  String? _amountError;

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

  /// Rice keeps its own cups and a dish its servings (both saved as such);
  /// every other size is saved in grams.
  List<_Unit> _unitsOf() {
    if (_isDish) return [_Unit(_UnitKind.serving, 'serving', _servingGrams)];
    return [
      if (_cupGrams != null)
        _Unit(_UnitKind.cup, 'cup', _cupGrams!)
      else
        for (final p in _food?.portions ?? const <Portion>[])
          _Unit(_UnitKind.portion, NutritionRules.unitName(p.name), p.grams),
      _Unit.inGrams,
    ];
  }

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
    _date = log?.date ?? _controller.today;
    // An old log keeps "no meal" until the user picks one (no guessing).
    _meal = log != null
        ? log.meal
        : widget.meal ?? Meal.forMinute(_controller.nowMinute);
    _minute = log?.eatenMinute ?? _controller.nowMinute;
    _units = _unitsOf();
    // An edit opens the way the log was saved: cups, servings or grams.
    _unit = log == null || _isDish || log.cups != null
        ? _units.first
        : _Unit.inGrams;
    _amount = TextEditingController(
      text: log == null
          ? _unit.startText
          : NutritionRules.numberText(
              log.servings ?? log.cups ?? (log.grams * 10).round() / 10,
            ),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// An edited grams log whose amount was not changed keeps its exact grams.
  bool get _keepsGrams =>
      _isEdit && !_amountTouched && _unit.kind == _UnitKind.grams;

  /// Grams for the preview, or null when the box is not filled in right.
  double? get _previewGrams {
    if (_keepsGrams) return widget.log!.grams;
    final n = _unit.parse(_amount.text);
    return n == null ? null : _unit.toGrams(n);
  }

  void _pickUnit(_Unit u) {
    if (u == _unit) return;
    setState(() {
      _unit = u;
      _amount.text = u.startText;
      _amountTouched = true;
      _amountError = null;
    });
  }

  void _setAmount(double n) {
    _amount.text = NutritionRules.numberText(n);
    _amountChanged();
  }

  void _amountChanged() => setState(() {
    _amountTouched = true;
    _amountError = null;
  });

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
    final amountError = _keepsGrams ? null : _unit.error(_amount.text);
    if (amountError != null) {
      setState(() => _amountError = amountError);
      return;
    }
    final count = _unit.parse(_amount.text);
    final cups = _unit.kind == _UnitKind.cup ? count : null;
    final servings = _isDish ? count : null;
    // Cups and servings: the database works out the grams.
    final grams = cups == null && servings == null ? _previewGrams : null;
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
          servings: servings,
        );
      } else if (_dish != null) {
        await _controller.addDish(
          dish: _dish!,
          date: _date,
          meal: meal!,
          eatenMinute: _minute,
          servings: servings!,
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
              color: AppColors.glowTextMuted,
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
                ? 'No longer in the list. This log keeps the values '
                      'saved when you logged it.'
                : 'No longer in the food list. This log keeps the values '
                      'saved when you logged it.',
            key: Key('food-removed-note'),
            style: TextStyle(color: AppColors.glowTextFaint, fontSize: 12),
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
        _QuantityPanel(
          units: _units,
          unit: _unit,
          controller: _amount,
          kcalPerUnit: _per100.scaled(_unit.kcalGrams).kcal,
          totalGrams: grams,
          error: _amountError,
          onUnit: _pickUnit,
          onStep: _setAmount,
          onTyped: _amountChanged,
        ),
        const SizedBox(height: 16),
        _DateRow(date: _date, today: _controller.today, onTap: _pickDate),
        const SizedBox(height: 10),
        PickRow(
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
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12,
            ),
          ),
          if (cupGrams != null)
            Text(
              '1 cup = ${NutritionRules.gramsText(cupGrams!)}',
              style: const TextStyle(
                color: AppColors.glowTextMuted,
                fontSize: 12,
              ),
            ),
          if (food?.fctId != null)
            Text(
              'Source: FNRI ${food!.fctId}, ${food!.fnriName ?? food!.name}',
              key: const Key('fnri-source'),
              style: const TextStyle(
                color: AppColors.glowTextFaint,
                fontSize: 12,
              ),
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
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12,
            ),
          ),
          Text(
            '1 serving = ${NutritionRules.gramsText(servingGrams)}',
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

enum _UnitKind { cup, serving, portion, grams }

/// A size in the dropdown: "serving" = 90 g, or grams.
class _Unit {
  const _Unit(this.kind, this.name, this.grams);

  static const inGrams = _Unit(_UnitKind.grams, 'grams', 1);

  final _UnitKind kind;
  final String name;

  /// What one of it weighs.
  final double grams;

  bool get _isGrams => kind == _UnitKind.grams;

  /// "Serving (90 g)", "Grams".
  String get label {
    final n = name[0].toUpperCase() + name.substring(1);
    return _isGrams ? n : '$n (${NutritionRules.gramsText(grams)})';
  }

  /// "per serving", "per 100 g".
  String get perText => _isGrams ? 'per 100 g' : 'per $name';
  double get kcalGrams => _isGrams ? 100 : grams;

  /// A food without a usual size starts at 100 g, the amount the FNRI
  /// values are given for.
  String get startText => _isGrams ? '100' : '1';

  /// What − and + change it by.
  double get step => switch (kind) {
    _UnitKind.grams => NutritionRules.gramsStep,
    _UnitKind.cup => NutritionRules.cupStep,
    _ => NutritionRules.servingStep,
  };

  /// Why [text] cannot be saved, or null when it is fine.
  String? error(String text) => switch (kind) {
    _UnitKind.grams => NutritionRules.gramsError(text),
    _UnitKind.cup => NutritionRules.cupsError(text),
    _UnitKind.serving => NutritionRules.servingsError(text),
    _UnitKind.portion => NutritionRules.countError(text, grams),
  };

  double? parse(String text) =>
      error(text) == null ? double.parse(text.trim()) : null;

  double toGrams(double n) => switch (kind) {
    _UnitKind.grams => n,
    _UnitKind.portion => NutritionRules.portionGrams(n, grams),
    _ => n * grams,
  };

  /// The number after one tap on − or +, or null when that is not allowed.
  double? stepped(String text, int direction) {
    final now = double.tryParse(text.trim()) ?? 0;
    final next = ((now + direction * step) * 100).round() / 100;
    return error(NutritionRules.numberText(next)) == null ? next : null;
  }
}

/// Quantity: −, the number, + and the size, with the calories of one of
/// that size as text (never typed: they come from the FNRI values).
class _QuantityPanel extends StatelessWidget {
  const _QuantityPanel({
    required this.units,
    required this.unit,
    required this.controller,
    required this.kcalPerUnit,
    required this.totalGrams,
    required this.error,
    required this.onUnit,
    required this.onStep,
    required this.onTyped,
  });

  final List<_Unit> units;
  final _Unit unit;
  final TextEditingController controller;
  final double kcalPerUnit;
  final double? totalGrams;
  final String? error;
  final ValueChanged<_Unit> onUnit;
  final ValueChanged<double> onStep;
  final VoidCallback onTyped;

  @override
  Widget build(BuildContext context) {
    final less = unit.stepped(controller.text, -1);
    final more = unit.stepped(controller.text, 1);
    const small = TextStyle(color: AppColors.glowTextFaint, fontSize: 12);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'Quantity',
                style: TextStyle(
                  color: AppColors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${whole(kcalPerUnit)} kcal ${unit.perText}',
                  key: const Key('kcal-per-unit'),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _RoundButton(
                key: const Key('amount-minus'),
                icon: Icons.remove,
                label: 'Less',
                onTap: less == null ? null : () => onStep(less),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 62,
                child: TextField(
                  key: const Key('amount'),
                  controller: controller,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onChanged: (_) => onTyped(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _RoundButton(
                key: const Key('amount-plus'),
                icon: Icons.add,
                label: 'More',
                onTap: more == null ? null : () => onStep(more),
              ),
              const SizedBox(width: 10),
              Expanded(child: _unitChoice(context)),
            ],
          ),
          const SizedBox(height: 8),
          if (error != null)
            Text(
              error!,
              key: const Key('amount-error'),
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            )
          else if (unit.kind == _UnitKind.grams)
            const Text(
              'Weigh only the part you eat (no bones, shells or peel).',
              key: Key('weigh-hint'),
              style: small,
            )
          else
            Text(
              totalGrams == null
                  ? 'Total: –'
                  : 'Total: ${NutritionRules.gramsText(totalGrams!)}',
              key: const Key('amount-total'),
              style: small,
            ),
        ],
      ),
    );
  }

  /// One size only: plain text, so nobody taps it looking for more.
  Widget _unitChoice(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium!.copyWith(
      color: AppColors.text,
      fontSize: 13.5,
      fontWeight: FontWeight.w700,
    );
    if (units.length == 1) {
      return Text(
        unit.kind == _UnitKind.grams ? 'grams' : unit.label,
        key: const Key('amount-unit-text'),
        style: style,
      );
    }
    return Container(
      height: 44,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<_Unit>(
          key: const Key('amount-unit'),
          value: unit,
          isExpanded: true,
          dropdownColor: Popup.color,
          borderRadius: BorderRadius.circular(14),
          style: style,
          selectedItemBuilder: (_) => [
            for (final u in units)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(u.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          items: [
            for (final (i, u) in units.indexed)
              DropdownMenuItem(
                key: Key('unit-$i'),
                value: u,
                child: Text(u.label),
              ),
          ],
          onChanged: (u) {
            if (u != null) onUnit(u);
          },
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;

  /// For screen readers.
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.35 : 1,
    child: Material(
      color: AppColors.pillFill,
      shape: const CircleBorder(side: AppColors.pillLine),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, semanticLabel: label),
        ),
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
    return PickRow(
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
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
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
                Icon(icon, size: 18, color: AppColors.glowTextMuted),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.glowTextMuted,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value,
                    key: valueKey,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppColors.glowTextFaint),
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
          style: const TextStyle(
            color: AppColors.glowTextMuted,
            fontSize: 11.5,
          ),
        ),
        Text(
          value,
          key: Key(keyName),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: value == 'no data'
                ? AppColors.glowTextFaint
                : AppColors.text,
          ),
        ),
      ],
    ),
  );
}
