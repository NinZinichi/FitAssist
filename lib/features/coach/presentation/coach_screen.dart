import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../profile/presentation/profile_dialogs.dart';
import '../data/coach_providers.dart';
import '../domain/coach_controller.dart';
import '../domain/coach_repository.dart';
import 'meal_card.dart';

/// The Coach tab (step 2.9, mockup 11 for colors and layout only):
/// "AI Coach" title (no subtitle, no quick buttons: Allen, 2026-12-21),
/// chat bubbles (yours #2D2FA4 on the right, the coach's #1C1A26 on the
/// left), a gray line for problems, the text box and the send arrow.
/// The menu button beside the text box opens New Chat and the last 3 saved
/// chats (step 2.9b); holding a chat asks to delete it.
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

  void _toggleMenu(CoachController coach) {
    FocusScope.of(context).unfocus(); // room for the menu
    coach.toggleMenu();
  }

  Future<void> _delete(CoachController coach, CoachChat chat) async {
    final yes = await confirmDialog(
      context,
      title: 'Delete this chat?',
      message: '"${chat.title}" will be deleted. It cannot be brought back.',
      confirmLabel: 'Delete',
    );
    if (!yes) return;
    await coach.deleteChat(chat);
  }

  Future<void> _send(CoachController coach) async {
    final text = _input.text;
    if (coach.sending ||
        coach.opening ||
        CoachController.questionError(text) != null) {
      return;
    }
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
                  child: coach.opening
                      ? const Center(
                          child: Text(
                            'Loading…',
                            key: Key('coach-opening'),
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        )
                      : messages.isEmpty && !coach.sending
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
                            for (final m in messages.reversed) ...[
                              // The list is upside down: the last card first.
                              for (final meal in m.meals.reversed)
                                CoachMealCard(meal: meal, coach: coach),
                              _message(m),
                            ],
                          ],
                        ),
                ),
                if (coach.menuOpen) _menu(coach),
                _inputBar(coach),
              ],
            );
          },
        ),
      ),
    );
  }

  /// New Chat and the saved chats, above the text box.
  Widget _menu(CoachController coach) {
    final chats = coach.chats;
    final problem = coach.chatsProblem;
    Widget line(String text, String key) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Text(
        text,
        key: Key(key),
        style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        key: const Key('coach-menu-panel'),
        color: _coachBubble,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: const Key('coach-new-chat'),
                onTap: coach.newChat,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Icon(Icons.add, size: 20),
                      SizedBox(width: 10),
                      Text(
                        'New Chat',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (problem != null)
                line(problem, 'coach-chats-problem')
              else if (chats == null)
                line('Loading…', 'coach-chats-loading')
              else if (chats.isEmpty)
                line('No saved chats yet.', 'coach-chats-empty')
              else ...[
                for (final chat in chats)
                  InkWell(
                    key: Key('coach-chat-${chat.id}'),
                    onTap: () => coach.openChat(chat),
                    onLongPress: () => _delete(coach, chat),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Text(
                        chat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          // The chat on screen stands out.
                          fontWeight: chat.id == coach.chatId
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: chat.id == coach.chatId
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: Text(
                    coach.deleteProblem ?? 'Only your last 3 chats are kept. Hold a chat to delete it.',
                    key: const Key('coach-chats-note'),
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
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
        !coach.sending &&
        !coach.opening &&
        CoachController.questionError(_input.text) == null;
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
              Semantics(
                button: true,
                label: 'Chats',
                child: Material(
                  color: _coachBubble,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('coach-menu'),
                    onTap: () => _toggleMenu(coach),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(coach.menuOpen ? Icons.close : Icons.menu),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('coach-input'),
                  controller: _input,
                  onTap: coach.closeMenu,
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
