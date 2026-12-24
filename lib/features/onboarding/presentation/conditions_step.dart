import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../auth/domain/auth_repository.dart';
import '../data/onboarding_providers.dart';
import '../domain/onboarding_options.dart';
import '../domain/sign_up_draft.dart';
import 'onboarding_frame.dart';
import 'step_host.dart';
import 'widgets/choice_widgets.dart';

/// Mockup 05: Physical Conditions & Allergies (Step 5 of 7).
/// SPEC changes: no "Other" physical condition. "None" grays out the other
/// choices in its list (Allen 2026-12-18), for pain areas and allergies.
/// A typed "Others" allergy can get foods to avoid (optional).
class ConditionsStep extends StatefulWidget {
  const ConditionsStep({super.key, required this.flow});
  final StepHost flow;

  @override
  State<ConditionsStep> createState() => _ConditionsStepState();
}

class _ConditionsStepState extends State<ConditionsStep> {
  final _other = TextEditingController();
  String? _otherError;

  StepHost get flow => widget.flow;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _togglePain(String code) => flow.edit((d) {
    d.painAreas = {...d.painAreas};
    if (!d.painAreas.remove(code)) d.painAreas.add(code);
  });

  void _toggleNoPain() => flow.edit((d) {
    d.noPain = !d.noPain;
    if (d.noPain) d.painAreas = {};
  });

  void _toggleAllergen(String code) => flow.edit((d) {
    d.allergens = {...d.allergens};
    if (!d.allergens.remove(code)) d.allergens.add(code);
  });

  void _toggleOthers() => flow.edit((d) {
    d.othersOn = !d.othersOn;
    if (!d.othersOn) d.otherAllergies = [];
  });

  void _toggleNoAllergies() {
    flow.edit((d) {
      d.noAllergies = !d.noAllergies;
      if (d.noAllergies) {
        d.allergens = {};
        d.othersOn = false;
        d.otherAllergies = [];
      }
    });
    _other.clear();
    setState(() => _otherError = null);
  }

  void _addOther() {
    final name = _other.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    String? error;
    if (name.isEmpty) {
      error = 'Type the allergy name';
    } else if (name.length > Allergens.otherMaxLength) {
      error = 'Use at most 60 letters';
    } else if (flow.draft.otherAllergies.any(
          (o) => o.name.toLowerCase() == name.toLowerCase(),
        ) ||
        Allergens.all.any((a) => a.label.toLowerCase() == name.toLowerCase())) {
      error = 'Already in your list';
    }
    setState(() => _otherError = error);
    if (error != null) return;
    flow.edit(
      (d) => d.otherAllergies = [...d.otherAllergies, OtherAllergy(name)],
    );
    _other.clear();
  }

  void _removeOther(OtherAllergy o) =>
      flow.edit((d) => d.otherAllergies = [...d.otherAllergies]..remove(o));

  Future<void> _pickFoods(OtherAllergy o) async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<List<FoodChoice>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (_) => FoodSearchSheet(allergy: o.name, initial: o.foods),
    );
    if (picked == null) return;
    flow.edit((d) {
      d.otherAllergies = [
        for (final x in d.otherAllergies)
          x == o ? OtherAllergy(x.name, picked) : x,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    return OnboardingFrame(
      flow: flow,
      title: 'Physical Conditions',
      subtitle: 'Check all pain points or limitations that apply',
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            children: [
              for (final p in PainAreas.all)
                CheckRow(
                  key: Key('pain-${p.value}'),
                  label: p.label,
                  checked: d.painAreas.contains(p.value),
                  enabled: !d.noPain,
                  onTap: () => _togglePain(p.value),
                ),
              const Divider(height: 8),
              CheckRow(
                key: const Key('pain-none'),
                label: 'None',
                checked: d.noPain,
                onTap: _toggleNoPain,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Food Allergies',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in Allergens.all)
              PillChoice(
                key: Key('allergy-${a.value}'),
                label: a.label,
                height: 40,
                fontSize: 13,
                selected: d.allergens.contains(a.value),
                enabled: !d.noAllergies,
                onTap: () => _toggleAllergen(a.value),
              ),
            PillChoice(
              key: const Key('allergy-others'),
              label: 'Others',
              height: 40,
              fontSize: 13,
              selected: d.othersOn,
              enabled: !d.noAllergies,
              onTap: _toggleOthers,
            ),
            PillChoice(
              key: const Key('allergy-none'),
              label: 'None',
              height: 40,
              fontSize: 13,
              selected: d.noAllergies,
              onTap: _toggleNoAllergies,
            ),
          ],
        ),
        if (d.othersOn) ...[
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('other-allergy'),
                  controller: _other,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Specify other allergy (e.g. Sesame)',
                    isDense: true,
                    errorText: _otherError,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                  onSubmitted: (_) => _addOther(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  key: const Key('other-allergy-add'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(72, 46),
                  ),
                  onPressed: _addOther,
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
          for (final o in d.otherAllergies) ...[
            const SizedBox(height: 10),
            _OtherAllergyCard(
              allergy: o,
              onFoods: () => _pickFoods(o),
              onRemove: () => _removeOther(o),
            ),
          ],
        ],
      ],
    );
  }
}

class _OtherAllergyCard extends StatelessWidget {
  const _OtherAllergyCard({
    required this.allergy,
    required this.onFoods,
    required this.onRemove,
  });

  final OtherAllergy allergy;
  final VoidCallback onFoods;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final n = allergy.foods.length;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  allergy.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextButton(
                  key: Key('foods-${allergy.name}'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onFoods,
                  child: Text(
                    n == 0
                        ? 'Foods to avoid (optional)'
                        : '$n food${n == 1 ? '' : 's'} to avoid · Change',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('remove-${allergy.name}'),
            tooltip: 'Remove ${allergy.name}',
            onPressed: onRemove,
            icon: const Icon(
              Icons.close,
              size: 18,
              color: AppColors.glowTextMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Search the food list and tick foods to avoid for a typed allergy.
/// Returns the ticked foods when Done is tapped.
class FoodSearchSheet extends ConsumerStatefulWidget {
  const FoodSearchSheet({
    super.key,
    required this.allergy,
    required this.initial,
  });

  final String allergy;
  final List<FoodChoice> initial;

  @override
  ConsumerState<FoodSearchSheet> createState() => _FoodSearchSheetState();
}

class _FoodSearchSheetState extends ConsumerState<FoodSearchSheet> {
  final _query = TextEditingController();
  late final List<FoodChoice> _picked = [...widget.initial];
  List<FoodChoice> _results = const [];
  String? _message;
  bool _loading = false;
  Timer? _wait;
  int _searchNo = 0;

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final no = ++_searchNo;
    if (q.trim().length < 2) {
      setState(() {
        _results = const [];
        _message = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final found = await ref.read(onboardingRepositoryProvider).searchFoods(q);
      if (!mounted || no != _searchNo) return;
      setState(() {
        _results = found;
        _message = found.isEmpty ? 'No food found for "${q.trim()}".' : null;
      });
    } on AuthFailure catch (e) {
      if (mounted && no == _searchNo) setState(() => _message = e.message);
    } finally {
      if (mounted && no == _searchNo) setState(() => _loading = false);
    }
  }

  void _toggle(FoodChoice f) => setState(() {
    if (!_picked.remove(f)) _picked.add(f);
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Foods to avoid: ${widget.allergy}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Optional. Search by English or Filipino name.',
              style: TextStyle(color: AppColors.glowTextMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('food-search'),
              controller: _query,
              autofocus: true,
              onChanged: _changed,
              decoration: const InputDecoration(
                hintText: 'Type at least 2 letters',
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 20),
                contentPadding: EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            if (_picked.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '${_picked.length} picked',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        if (_message != null)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              _message!,
                              style: const TextStyle(
                                color: AppColors.glowTextMuted,
                              ),
                            ),
                          ),
                        // Picked foods first, then search results.
                        for (final f in {..._picked, ..._results})
                          CheckRow(
                            key: Key('food-${f.id}'),
                            label: f.label,
                            checked: _picked.contains(f),
                            onTap: () => _toggle(f),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            GradientButton(
              key: const Key('foods-done'),
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(_picked),
            ),
          ],
        ),
      ),
    );
  }
}
