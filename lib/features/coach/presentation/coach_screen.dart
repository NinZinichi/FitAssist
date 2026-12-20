import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../data/coach_providers.dart';
import '../domain/coach_controller.dart';
import '../domain/coach_repository.dart';

/// The Coach tab (step 2.9, mockup 11 for colors and layout only):
/// "AI Coach" title (no subtitle, no quick buttons: Allen, 2026-12-21),
/// chat bubbles (yours #2D2FA4 on the right, the coach's #1C1A26 on the
/// left), a gray line for problems, the text box and the send arrow.
/// Nothing is saved; leaving the tab clears the chat.
class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends ConsumerState<CoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _userBubble = Color(0xFF2D2FA4);
  static const _coachBubble = Color(0xFF1C1A26);

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(CoachController coach) async {
    final text = _input.text;
    if (coach.sending || CoachController.questionError(text) != null) return;
    _input.clear();
    await coach.send(text);
  }

  @override
  Widget build(BuildContext context) {
    final coach = ref.watch(coachControllerProvider);
    return Scaffold(
      key: const Key('coach-screen'),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: coach,
          builder: (context, _) {
            final messages = coach.messages;
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    children: [
                      Icon(Icons.smart_toy, size: 24),
                      SizedBox(width: 10),
                      Text(
                        'AI Coach',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: messages.isEmpty && !coach.sending
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              'Ask about your workouts, meals or targets.',
                              key: Key('coach-empty'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        )
                      : ListView(
                          key: const Key('coach-messages'),
                          controller: _scroll,
                          reverse: true, // newest at the bottom, kept in view
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          children: [
                            if (coach.sending) _typing(),
                            for (final m in messages.reversed) _message(m),
                          ],
                        ),
                ),
                _inputBar(coach),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _message(CoachMessage m) {
    switch (m.role) {
      case CoachRole.problem:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Text(
            m.text,
            key: const Key('coach-problem'),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        );
      case CoachRole.user:
      case CoachRole.coach:
        final mine = m.role == CoachRole.user;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            key: Key(mine ? 'coach-bubble-user' : 'coach-bubble-coach'),
            margin: const EdgeInsets.symmetric(vertical: 5),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.8,
            ),
            decoration: BoxDecoration(
              color: mine ? _userBubble : _coachBubble,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(mine ? 18 : 4),
                bottomRight: Radius.circular(mine ? 4 : 18),
              ),
            ),
            child: mine
                ? Text(
                    m.text,
                    style: const TextStyle(fontSize: 14.5, height: 1.35),
                  )
                : Text.rich(
                    CoachText.spans(m.text),
                    style: const TextStyle(fontSize: 14.5, height: 1.4),
                  ),
          ),
        );
    }
  }

  Widget _typing() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('coach-typing'),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: const BoxDecoration(
          color: _coachBubble,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(18),
          ),
        ),
        child: const Text(
          'Typing…',
          style: TextStyle(color: AppColors.textMuted, fontSize: 14),
        ),
      ),
    );
  }

  Widget _inputBar(CoachController coach) {
    final canSend =
        !coach.sending && CoachController.questionError(_input.text) == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text(
              'Not medical advice.',
              key: Key('coach-disclaimer'),
              style: TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('coach-input'),
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: CoachController.maxQuestion,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(coach),
                  style: const TextStyle(fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: 'Ask FitAssist AI Coach...',
                    counterText: '',
                    // Only show the count near the limit.
                    suffixText: _input.text.length > 400
                        ? '${_input.text.length}/${CoachController.maxQuestion}'
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Send',
                child: Material(
                  color: canSend ? _userBubble : AppColors.buttonFill,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('coach-send'),
                    onTap: canSend ? () => _send(coach) : null,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        Icons.arrow_upward,
                        color: canSend ? AppColors.text : AppColors.textFaint,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The coach's text with **bold** parts and "- " / "* " list lines as "• ".
abstract final class CoachText {
  static TextSpan spans(String text) {
    final lines = text.replaceAll('\r', '').split('\n');
    final children = <InlineSpan>[];
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      final bullet = RegExp(r'^\s*[-*]\s+').firstMatch(line);
      if (bullet != null) line = '• ${line.substring(bullet.end)}';
      final parts = line.split('**');
      for (var j = 0; j < parts.length; j++) {
        if (parts[j].isEmpty) continue;
        children.add(
          TextSpan(
            text: parts[j],
            style: j.isOdd
                ? const TextStyle(fontWeight: FontWeight.w800)
                : null,
          ),
        );
      }
      if (i < lines.length - 1) children.add(const TextSpan(text: '\n'));
    }
    return TextSpan(children: children);
  }
}
