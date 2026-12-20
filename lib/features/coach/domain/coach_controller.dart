import 'package:flutter/foundation.dart';

import '../../auth/domain/auth_repository.dart';
import 'coach_repository.dart';

/// Holds the Coach screen's messages (SPEC section 8, step 2.9).
/// No chat history: [clear] runs when the user leaves the Coach tab, and
/// everything is forgotten when a different account (or nobody) signs in.
/// The last [historySize] messages go along with each question so
/// follow-ups ("what about dinner?") make sense.
class CoachController extends ChangeNotifier {
  CoachController({required this.repo, required this.auth}) {
    auth.addListener(_authChanged);
    _userId = auth.currentUserId;
  }

  final CoachRepository repo;
  final AuthRepository auth;

  /// Same limits as the Edge Function.
  static const maxQuestion = 500;
  static const historySize = 6;

  String? _userId;
  final List<CoachMessage> _messages = [];
  bool _sending = false;
  int? _questionsLeft;

  /// Goes up on [clear], so an answer that arrives after leaving is dropped.
  int _round = 0;

  List<CoachMessage> get messages => List.unmodifiable(_messages);
  bool get sending => _sending;
  int? get questionsLeft => _questionsLeft;

  /// Why [text] can't be sent, or null when it is fine.
  static String? questionError(String text) {
    final t = text.trim();
    if (t.isEmpty) return 'Type a question first.';
    if (t.length > maxQuestion) {
      return 'Questions can be up to $maxQuestion characters.';
    }
    return null;
  }

  /// Sends [text]. Returns false when it was not sent (empty, too long, or
  /// still waiting for the last answer).
  Future<bool> send(String text) async {
    final question = text.trim();
    if (_sending || questionError(question) != null) return false;
    final history = [
      for (final m in _messages)
        if (m.role != CoachRole.problem) m,
    ];
    final recent = history.length > historySize
        ? history.sublist(history.length - historySize)
        : history;
    _messages.add(CoachMessage.user(question));
    _sending = true;
    notifyListeners();

    final round = _round;
    try {
      final answer = await repo.ask(question, recent);
      if (round != _round) return true;
      _messages.add(CoachMessage.coach(answer.reply));
      _questionsLeft = answer.questionsLeft ?? _questionsLeft;
    } on CoachFailure catch (e) {
      if (round != _round) return true;
      _messages.add(CoachMessage.problem(e.message));
      _questionsLeft = e.questionsLeft ?? _questionsLeft;
    } catch (_) {
      if (round != _round) return true;
      _messages.add(
        const CoachMessage.problem(
          'The coach is busy right now. Try again in a minute.',
        ),
      );
    }
    _sending = false;
    notifyListeners();
    return true;
  }

  /// Forgets every message (leaving the Coach tab, or another account).
  void clear() {
    if (_messages.isEmpty && !_sending) return;
    _round++;
    _messages.clear();
    _sending = false;
    notifyListeners();
  }

  void _authChanged() {
    if (auth.currentUserId != _userId) {
      _userId = auth.currentUserId;
      _questionsLeft = null;
      clear();
    }
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
