import 'package:flutter/foundation.dart';

import '../../auth/domain/auth_repository.dart';
import 'coach_meal.dart';
import 'coach_repository.dart';

/// Holds the Coach screen's messages and the menu of saved chats
/// (SPEC section 8, steps 2.9 and 2.9b).
/// The last 3 chats are saved in the database. The screen itself starts a
/// new chat after [awayLimit] away from the tab or the app, when the app is
/// fully closed, or when a different account (or nobody) signs in.
/// The chat (up to [historySize] messages) goes along with each question so
/// follow-ups ("what about dinner?") make sense.
class CoachController extends ChangeNotifier {
  CoachController({
    required this.repo,
    required this.auth,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    auth.addListener(_authChanged);
    _userId = auth.currentUserId;
  }

  final CoachRepository repo;
  final AuthRepository auth;
  final DateTime Function() _now;

  /// Same limits as the Edge Function.
  static const maxQuestion = 500;

  /// A full day's 20 questions and answers, so the coach sees the whole chat.
  static const historySize = 40;

  /// Away this long: the screen starts a new chat (the old one stays saved).
  static const awayLimit = Duration(minutes: 5);

  static const _busy = 'The coach is busy right now. Try again in a minute.';
  static const _noChats =
      'Could not load your chats. Check your internet connection and try again.';

  String? _userId;
  final List<CoachMessage> _messages = [];
  bool _sending = false;
  bool _opening = false;
  int? _questionsLeft;
  int? _chatId;
  DateTime? _leftAt;

  bool _menuOpen = false;
  List<CoachChat>? _chats;
  String? _chatsProblem;
  String? _deleteProblem;

  /// Goes up when the screen changes to another chat, so an answer or a
  /// loaded chat that arrives late is not shown in the wrong one.
  int _round = 0;

  /// The same for the menu's list.
  int _listRound = 0;

  List<CoachMessage> get messages => List.unmodifiable(_messages);
  bool get sending => _sending;

  /// True while a saved chat is being loaded.
  bool get opening => _opening;
  int? get questionsLeft => _questionsLeft;

  /// The saved chat on screen; null = a new chat.
  int? get chatId => _chatId;
  bool get menuOpen => _menuOpen;

  /// The saved chats, last used first; null while loading.
  List<CoachChat>? get chats => _chats;
  String? get chatsProblem => _chatsProblem;

  /// Shown in the menu when deleting a chat did not work.
  String? get deleteProblem => _deleteProblem;

  /// Meals logged from the chat on screen, so one is not logged twice by
  /// accident. Not saved: a reopened chat shows the button again.
  final Set<CoachMeal> _logged = Set.identity();
  bool isLogged(CoachMeal meal) => _logged.contains(meal);
  void markLogged(CoachMeal meal) {
    _logged.add(meal);
    notifyListeners();
  }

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
    if (_sending || _opening || questionError(question) != null) return false;
    final history = [
      for (final m in _messages)
        if (m.role != CoachRole.problem) m,
    ];
    final recent = history.length > historySize
        ? history.sublist(history.length - historySize)
        : history;
    _messages.add(CoachMessage.user(question));
    _sending = true;
    _menuOpen = false;
    notifyListeners();

    final round = _round;
    CoachMessage result;
    try {
      final answer = await repo.ask(question, recent, chatId: _chatId);
      if (round != _round) return true; // saved; it is in the menu
      _chatId = answer.chatId ?? _chatId;
      _questionsLeft = answer.questionsLeft ?? _questionsLeft;
      result = CoachMessage.coach(answer.reply, meals: answer.meals);
    } on CoachFailure catch (e) {
      if (round != _round) return true;
      _questionsLeft = e.questionsLeft ?? _questionsLeft;
      result = CoachMessage.problem(e.message);
    } catch (_) {
      if (round != _round) return true;
      result = const CoachMessage.problem(_busy);
    }
    _messages.add(result);
    _sending = false;
    notifyListeners();
    return true;
  }

  /// The menu button beside the text box.
  void toggleMenu() {
    _menuOpen = !_menuOpen;
    _deleteProblem = null;
    notifyListeners();
    if (_menuOpen) loadChats();
  }

  void closeMenu() {
    if (!_menuOpen) return;
    _menuOpen = false;
    notifyListeners();
  }

  /// Reads the saved chats again (each time the menu opens).
  Future<void> loadChats() async {
    final round = ++_listRound;
    _chatsProblem = null;
    try {
      final list = await repo.chats();
      if (round != _listRound) return;
      _chats = list;
    } catch (_) {
      if (round != _listRound) return;
      _chats = null;
      _chatsProblem = _noChats;
    }
    notifyListeners();
  }

  /// An empty screen for a new chat. Nothing is deleted yet: the oldest chat
  /// leaves only when the new one gets its first answer.
  void newChat() {
    _round++;
    _messages.clear();
    _logged.clear();
    _chatId = null;
    _sending = false;
    _opening = false;
    _menuOpen = false;
    notifyListeners();
  }

  /// Shows a saved chat, ready to continue.
  Future<void> openChat(CoachChat chat) async {
    if (chat.id == _chatId) return closeMenu();
    newChat();
    final round = _round;
    _opening = true;
    notifyListeners();
    try {
      final saved = await repo.messages(chat.id);
      if (round != _round) return;
      _messages.addAll(saved);
      _chatId = chat.id;
    } catch (_) {
      if (round != _round) return;
      _messages.add(
        const CoachMessage.problem(
          'Could not open that chat. Check your internet connection and try again.',
        ),
      );
    }
    _opening = false;
    notifyListeners();
  }

  /// Deletes a saved chat for good. Returns false when it did not work.
  Future<bool> deleteChat(CoachChat chat) async {
    final user = _userId;
    _deleteProblem = null;
    try {
      await repo.deleteChat(chat.id);
    } catch (_) {
      _deleteProblem = 'Could not delete the chat. Check your internet connection and try again.';
      notifyListeners();
      return false;
    }
    if (user != _userId) return true;
    _chats = _chats?.where((c) => c.id != chat.id).toList();
    if (chat.id == _chatId) {
      _round++;
      _messages.clear();
      _chatId = null;
      _sending = false;
    }
    notifyListeners();
    await loadChats();
    return true;
  }

  /// The user left the Coach tab, or the app while on it.
  void left() {
    _leftAt ??= _now();
    closeMenu();
  }

  /// Back on the Coach tab: a new chat when it has been [awayLimit] or more.
  void cameBack() {
    final at = _leftAt;
    _leftAt = null;
    if (at == null) return;
    if (_now().difference(at) >= awayLimit) newChat();
  }

  void _authChanged() {
    if (auth.currentUserId != _userId) {
      _userId = auth.currentUserId;
      _questionsLeft = null;
      _leftAt = null;
      _listRound++;
      _chats = null;
      _chatsProblem = null;
      newChat();
    }
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
