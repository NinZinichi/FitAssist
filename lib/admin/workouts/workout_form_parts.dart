import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/back_pill.dart';
import '../../core/widgets/gradient_button.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../auth/admin_card.dart' show AdminLink;
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';

/// Parts shared by the exercise form and the routine form.

/// A choice shown as a pill; the chosen one is indigo.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;

  /// Null = cannot be changed.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: selected
            ? AppColors.buttonGradient.colors.first
            : AppColors.buttonFill,
        foregroundColor: selected ? AppColors.text : AppColors.textMuted,
        disabledForegroundColor: selected
            ? AppColors.text
            : AppColors.textFaint,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: onPressed,
      child: Text(label, textAlign: TextAlign.center),
    ),
  );
}

/// A row of pills where one is chosen.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.name,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  /// For the pills' keys: "name-0", "name-1" …
  final String name;
  final T value;
  final List<(T, String)> choices;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, (v, label)) in choices.indexed)
        ChoicePill(
          key: Key('$name-$i'),
          label: label,
          selected: v == value,
          onPressed: onChanged == null ? null : () => onChanged!(v),
        ),
    ],
  );
}

/// A small drop-down in a pill for one value of the form.
class FormDropdown<T> extends StatelessWidget {
  const FormDropdown({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.hint = '',
    this.wrong = false,
    this.fill = false,
  });

  final T? value;
  final List<(T, String)> choices;
  final ValueChanged<T?> onChanged;

  /// Shown while nothing is chosen; red when [wrong].
  final String hint;
  final bool wrong;

  /// As wide as there is room; a long choice is cut with "…".
  final bool fill;

  @override
  Widget build(BuildContext context) => Container(
    height: 42,
    padding: const EdgeInsets.only(left: 14, right: 6),
    decoration: const ShapeDecoration(
      color: AppColors.buttonFill,
      shape: StadiumBorder(),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isDense: true,
        isExpanded: fill,
        focusColor: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        dropdownColor: AppColors.cardGradient.colors.first,
        hint: Text(
          hint,
          style: TextStyle(
            color: wrong ? AppColors.error : AppColors.textMuted,
            fontSize: 13,
          ),
        ),
        style: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.text,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        items: [
          for (final (v, label) in choices)
            DropdownMenuItem(
              value: v,
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      ),
    ),
  );
}

/// The whole number typed, or null.
int? wholeNumber(TextEditingController c) => int.tryParse(c.text.trim());

/// A small box for a whole number from [min] to [max].
class NumberBox extends StatelessWidget {
  const NumberBox({
    super.key,
    this.fieldKey,
    required this.label,
    required this.controller,
    required this.error,
    required this.tried,
    required this.onChanged,
    this.width = 96,
  });

  final Key? fieldKey;
  final String label;
  final TextEditingController controller;
  final String? error;
  final bool tried;
  final ValueChanged<String> onChanged;
  final double width;

  static String? check(
    TextEditingController c, {
    required int min,
    required int max,
  }) {
    final n = wholeNumber(c);
    if (n == null) return 'Needed';
    return n < min || n > max ? '$min–$max' : null;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        errorText: tried || controller.text.isNotEmpty ? error : null,
      ),
    ),
  );
}

/// The boxes of a [Target] while it is being typed.
class TargetForm {
  TargetForm([Target? t])
    : from = TextEditingController(text: t == null ? '' : '${t.min}'),
      to = TextEditingController(text: t == null ? '' : '${t.max}'),
      seconds = t?.seconds ?? false,
      perSide = t?.perSide ?? '';

  final TextEditingController from;
  final TextEditingController to;
  bool seconds;

  /// '' = none.
  String perSide;

  int get _max => seconds ? 600 : 300;
  String? get fromError => NumberBox.check(from, min: 1, max: _max);
  String? get toError =>
      NumberBox.check(to, min: 1, max: _max) ??
      (fromError == null && wholeNumber(to)! < wholeNumber(from)!
          ? 'Too low'
          : null);

  Target? get value => fromError == null && toError == null
      ? Target(
          wholeNumber(from)!,
          wholeNumber(to)!,
          seconds: seconds,
          perSide: seconds || perSide.isEmpty ? null : perSide,
        )
      : null;

  String get state =>
      '${from.text.trim()}-${to.text.trim()} $seconds '
      '${seconds ? '' : perSide}';

  void dispose() {
    from.dispose();
    to.dispose();
  }
}

/// From, to, reps or seconds, and each leg / side / arm.
class TargetFields extends StatelessWidget {
  const TargetFields(
    this.form, {
    super.key,
    required this.name,
    required this.tried,
    required this.onChanged,
    this.before = const [],
  });

  final TargetForm form;

  /// For the keys: "from-name", "to-name" …
  final String name;
  final bool tried;
  final VoidCallback onChanged;

  /// Boxes in front, on the same line.
  final List<Widget> before;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      ...before,
      NumberBox(
        fieldKey: Key('from-$name'),
        label: 'From',
        controller: form.from,
        error: form.fromError,
        tried: tried,
        onChanged: (_) => onChanged(),
      ),
      NumberBox(
        fieldKey: Key('to-$name'),
        label: 'To',
        controller: form.to,
        error: form.toError,
        tried: tried,
        onChanged: (_) => onChanged(),
      ),
      FormDropdown<bool>(
        key: Key('unit-$name'),
        value: form.seconds,
        choices: const [(false, 'reps'), (true, 'seconds')],
        onChanged: (v) {
          form.seconds = v!;
          onChanged();
        },
      ),
      if (!form.seconds)
        FormDropdown<String>(
          key: Key('side-$name'),
          value: form.perSide,
          choices: const [
            ('', 'in total'),
            ('leg', 'each leg'),
            ('side', 'each side'),
            ('arm', 'each arm'),
          ],
          onChanged: (v) {
            form.perSide = v!;
            onChanged();
          },
        ),
    ],
  );
}

/// The frame of both forms: Back, a load problem, the cards and Save.
class WorkoutFormFrame extends StatelessWidget {
  const WorkoutFormFrame({
    super.key,
    required this.onBack,
    required this.loadError,
    required this.onRetry,
    required this.ready,
    required this.header,
    required this.left,
    required this.right,
    required this.problem,
    required this.saveKey,
    required this.saveLabel,
    required this.busy,
    required this.onSave,
  });

  final VoidCallback onBack;
  final String? loadError;
  final VoidCallback onRetry;
  final bool ready;

  /// Built only when [ready].
  final Widget Function() header;
  final List<Widget> Function() left;
  final List<Widget> Function() right;
  final String? problem;
  final Key saveKey;
  final String saveLabel;
  final bool busy;
  final VoidCallback? onSave;

  static Widget _column(List<Widget> cards) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final c in cards)
        Padding(padding: const EdgeInsets.only(bottom: 14), child: c),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BackPill(onPressed: onBack),
          ),
          const SizedBox(height: 18),
          if (loadError != null) ...[
            FormMessage(loadError!),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: AdminPillButton(label: 'Try Again', onPressed: onRetry),
            ),
          ] else if (!ready)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            header(),
            const SizedBox(height: 18),
            if (box.maxWidth >= wideWindow)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _column(left())),
                  const SizedBox(width: 14),
                  Expanded(child: _column(right())),
                ],
              )
            else
              _column([...left(), ...right()]),
            if (problem != null) ...[
              FormMessage(problem!),
              const SizedBox(height: 14),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: GradientButton(
                  key: saveKey,
                  label: saveLabel,
                  busy: busy,
                  onPressed: onSave,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The name, badges and the delete button of an open exercise or routine.
class WorkoutFormHeader extends StatelessWidget {
  const WorkoutFormHeader({
    super.key,
    required this.title,
    this.badges = const [],
    this.deleteKey,
    this.deleteLabel = '',
    this.onDelete,
  });

  final String title;
  final List<String> badges;

  /// Null = a new one: no delete button.
  final Key? deleteKey;
  final String deleteLabel;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 20,
    runSpacing: 14,
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final b in badges) LevelBadge(b)],
            ),
          ],
        ],
      ),
      if (deleteKey != null)
        AdminPillButton(
          key: deleteKey,
          label: deleteLabel,
          icon: Icons.delete_outline_rounded,
          danger: true,
          onPressed: onDelete,
        ),
    ],
  );
}

/// "Delete this …?" without a password. With [blocked] it only says why it
/// cannot be deleted.
class DeleteWorkoutDialog extends ConsumerStatefulWidget {
  const DeleteWorkoutDialog({
    super.key,
    required this.what,
    required this.name,
    required this.points,
    required this.onDelete,
    this.blocked,
  });

  /// "exercise" or "routine".
  final String what;
  final String name;

  /// What happens after deleting.
  final String points;
  final Future<void> Function() onDelete;
  final String? blocked;

  @override
  ConsumerState<DeleteWorkoutDialog> createState() =>
      _DeleteWorkoutDialogState();
}

class _DeleteWorkoutDialogState extends ConsumerState<DeleteWorkoutDialog> {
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
      await widget.onDelete();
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
    final blocked = widget.blocked;
    void close() => Navigator.of(context).pop(false);
    return AdminDialog(
      title: blocked == null
          ? 'Delete this ${widget.what}?'
          : 'This ${widget.what} is in use',
      busy: _busy,
      children: [
        Text(
          widget.name,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        Text(blocked ?? widget.points, style: adminMuted),
        const SizedBox(height: 20),
        if (blocked != null)
          GradientButton(label: 'OK', onPressed: close)
        else ...[
          const Text(
            'This cannot be undone.',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          if (_problem != null) ...[
            FormMessage(_problem!),
            const SizedBox(height: 14),
          ],
          AdminDeleteButton(
            key: Key('confirm-delete-${widget.what}'),
            label:
                'Delete ${widget.what[0].toUpperCase()}'
                '${widget.what.substring(1)}',
            busy: _busy,
            onPressed: _submit,
          ),
          const SizedBox(height: 6),
          AdminLink(label: 'Cancel', onPressed: _busy ? null : close),
        ],
      ],
    );
  }
}

/// "•  Beginner • Bodyweight • Routine 1", one per line.
String bulletList(Iterable<String> lines) =>
    lines.map((l) => '•  $l').join('\n');

/// Where an exercise is used, for the delete window. Null = nowhere.
String? exerciseUses(ExerciseDetails d) {
  final parts = [
    if (d.routines.isNotEmpty)
      'These routines use it. Take it out of them first:\n'
          '${bulletList(d.routines.map((r) => r.full))}',
    if (d.replacementFor.isNotEmpty)
      'It is the replacement in the safety filter of:\n'
          '${bulletList(d.replacementFor)}',
  ];
  return parts.isEmpty ? null : parts.join('\n\n');
}
