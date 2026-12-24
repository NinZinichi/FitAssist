import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/dumbbell_plates.dart';
import '../domain/onboarding_options.dart';
import 'step_host.dart';
import 'widgets/choice_widgets.dart';

/// Adjustable dumbbells (Allen, 2026-12-19): the plates the user owns,
/// each size with how many pieces. Only plates count, not the handle.
/// Used in sign-up step 4 and in Profile > Fitness Level & Schedule.
class PlatesPanel extends StatefulWidget {
  const PlatesPanel({super.key, required this.flow});
  final StepHost flow;

  @override
  State<PlatesPanel> createState() => _PlatesPanelState();
}

class _PlatesPanelState extends State<PlatesPanel> {
  final _custom = TextEditingController();
  String? _customError;

  StepHost get flow => widget.flow;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  static String _kg(double w) => kgText(w);

  void _toggle(double kg) => flow.edit((d) {
    if (d.plates.any((p) => p.kg == kg)) {
      d.plates = [...d.plates]..removeWhere((p) => p.kg == kg);
    } else if (d.plates.length < PlateLimits.maxSizes) {
      d.plates = [...d.plates, Plate(kg, PlateLimits.startCount)]
        ..sort((a, b) => b.kg.compareTo(a.kg));
    }
  });

  void _setCount(double kg, int count) => flow.edit((d) {
    d.plates = [
      for (final p in d.plates)
        p.kg == kg ? Plate(kg, count.clamp(1, PlateLimits.maxCount)) : p,
    ];
  });

  void _addCustom() {
    final v = double.tryParse(_custom.text.trim());
    String? error;
    if (v == null) {
      error = 'Type a plate size in kg, e.g. 0.75';
    } else if (v < PlateLimits.minKg || v > PlateLimits.maxKg) {
      error = 'A plate must be 0.25 to 50 kg';
    } else if ((v * 100).roundToDouble() != v * 100) {
      error = 'Use at most 2 decimals';
    } else if (flow.draft.plates.any((p) => p.kg == v)) {
      error = 'Already in your list';
    } else if (flow.draft.plates.length >= PlateLimits.maxSizes) {
      error = 'You can list up to ${PlateLimits.maxSizes} plate sizes';
    }
    setState(() => _customError = error);
    if (error != null) return;
    _toggle(v!);
    _custom.clear();
  }

  /// "2.5 to 13 kg (12 weights)"
  static String _range(List<double> w) {
    if (w.isEmpty) return '';
    final n = '${w.length} weight${w.length == 1 ? '' : 's'}';
    if (w.length == 1) return '${_kg(w.first)} kg ($n)';
    return '${_kg(w.first)} to ${_kg(w.last)} kg ($n)';
  }

  @override
  Widget build(BuildContext context) {
    final plates = flow.draft.plates;
    final extra = plates
        .map((p) => p.kg)
        .where((kg) => !PlateLimits.quickPicks.contains(kg))
        .toList();
    final one = DumbbellPlates.weights(plates, 1);
    final two = DumbbellPlates.weights(plates, 2);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Your Plates'),
          const SizedBox(height: 4),
          const Text(
            'Only the plates count, not the handle. Tap each plate size you '
            'own, then set how many pieces you have.',
            style: TextStyle(color: AppColors.glowTextMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kg in [...PlateLimits.quickPicks, ...extra])
                PillChoice(
                  key: Key('plate-${_kg(kg)}'),
                  label: '${_kg(kg)} kg',
                  height: 38,
                  fontSize: 13,
                  selected: plates.any((p) => p.kg == kg),
                  onTap: () => _toggle(kg),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('plate-custom'),
                  controller: _custom,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Other size, e.g. 0.75',
                    isDense: true,
                    errorText: _customError,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                  onSubmitted: (_) => _addCustom(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  key: const Key('plate-add'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.pillFill,
                    side: AppColors.pillLine,
                    minimumSize: const Size(72, 46),
                  ),
                  onPressed: _addCustom,
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
          if (plates.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final p in plates)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_kg(p.kg)} kg plates',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _SmallRound(
                      key: Key('plate-less-${_kg(p.kg)}'),
                      icon: Icons.remove,
                      label: 'One less ${_kg(p.kg)} kg plate',
                      onTap: p.count > 1
                          ? () => _setCount(p.kg, p.count - 1)
                          : null,
                    ),
                    SizedBox(
                      width: 92,
                      child: Text(
                        '${p.count} piece${p.count == 1 ? '' : 's'}',
                        key: Key('plate-count-${_kg(p.kg)}'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _SmallRound(
                      key: Key('plate-more-${_kg(p.kg)}'),
                      icon: Icons.add,
                      label: 'One more ${_kg(p.kg)} kg plate',
                      onTap: p.count < PlateLimits.maxCount
                          ? () => _setCount(p.kg, p.count + 1)
                          : null,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(
              one.isEmpty
                  ? 'One dumbbell: add 2 plates of one size'
                  : 'One dumbbell: ${_range(one)}',
              key: const Key('plates-one'),
              style: const TextStyle(color: AppColors.accent, fontSize: 12.5),
            ),
            const SizedBox(height: 2),
            Text(
              two.isEmpty
                  ? 'Two dumbbells: add 4 plates of one size'
                  : 'Two dumbbells: ${_range(two)}',
              key: const Key('plates-two'),
              style: const TextStyle(color: AppColors.accent, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _SmallRound extends StatelessWidget {
  const _SmallRound({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.pillFill,
      shape: const CircleBorder(side: AppColors.pillLine),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            size: 20,
            semanticLabel: label,
            color: onTap == null ? AppColors.glowTextFaint : AppColors.text,
          ),
        ),
      ),
    );
  }
}
