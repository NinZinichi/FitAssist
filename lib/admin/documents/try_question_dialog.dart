import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../auth/admin_card.dart' show AdminLink;
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_notes_repository.dart';

/// Shows which notes the coach would find for a question. It is the coach's
/// own search in the database; Gemini is not asked and nothing is saved.
class TryQuestionDialog extends ConsumerStatefulWidget {
  const TryQuestionDialog({super.key});

  @override
  ConsumerState<TryQuestionDialog> createState() => _TryQuestionDialogState();
}

class _TryQuestionDialogState extends ConsumerState<TryQuestionDialog> {
  final _question = TextEditingController();
  List<FoundNote>? _found;
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final question = _question.text.trim();
    if (_busy || question.isEmpty) return;
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _problem = null;
      _found = null;
    });
    try {
      final found = await ref
          .read(adminNotesRepositoryProvider)
          .tryQuestion(question);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _found = found;
      });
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
    final found = _found;
    return AdminDialog(
      title: 'Try a question',
      children: [
        const Text(
          'See which saved notes the coach would read, 3 at most. '
          'The coach itself does not answer here.',
          style: adminMuted,
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Question',
          controller: _question,
          fieldKey: const Key('question'),
          textInputAction: TextInputAction.search,
          // The coach's own limit.
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => setState(() => _found = null),
          onSubmitted: (_) => _find(),
        ),
        const SizedBox(height: 16),
        GradientButton(
          key: const Key('find-notes'),
          label: 'Find Notes',
          busy: _busy,
          onPressed: _question.text.trim().isEmpty ? null : _find,
        ),
        if (_problem != null) ...[
          const SizedBox(height: 14),
          FormMessage(_problem!),
        ],
        if (found != null && found.isEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'No note matches. The coach would answer from general fitness '
            'knowledge.',
            key: Key('no-notes'),
            style: adminMuted,
          ),
        ],
        for (final (i, n) in (found ?? const <FoundNote>[]).indexed) ...[
          const SizedBox(height: 16),
          Text(
            '${i + 1}. ${n.title}',
            key: Key('found-$i'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            n.body,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 10),
        AdminLink(label: 'Close', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
