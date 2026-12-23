import 'dart:async';

import 'package:fitassist/features/coach/domain/coach_meal.dart';
import 'package:fitassist/features/coach/domain/coach_repository.dart';

/// A pretend coach: never calls Gemini. Replies with made-up TEST text, or
/// throws [failure] once when it is set. [hold] keeps the answer waiting
/// until [release] is called (to see "Typing…").
class FakeCoachRepository implements CoachRepository {
  final questions = <String>[];
  final histories = <List<CoachMessage>>[];
  final chatIds = <int?>[];

  /// The saved chats, last used first, like the database: at most 3.
  final saved = <CoachChat>[];
  final savedMessages = <int, List<CoachMessage>>{};
  bool offline = false;
  int _nextId = 1;
  CoachFailure? failure;
  Object? crash;
  int questionsLeft = 19;
  bool hold = false;
  Completer<void>? _wait;

  String Function(String question) answer = (q) => 'TEST answer to: $q';

  /// Meal cards that come with the next answers.
  List<CoachMeal> meals = const [];

  void release() => _wait?.complete();

  @override
  Future<List<CoachChat>> chats() async {
    if (offline) throw Exception('TEST offline');
    return List.of(saved);
  }

  @override
  Future<List<CoachMessage>> messages(int chatId) async {
    if (offline) throw Exception('TEST offline');
    return List.of(savedMessages[chatId]!);
  }

  @override
  Future<void> deleteChat(int chatId) async {
    if (offline) throw Exception('TEST offline');
    saved.removeWhere((c) => c.id == chatId);
    savedMessages.remove(chatId);
  }

  int _save(int? chatId, String question, String reply) {
    final at = saved.indexWhere((c) => c.id == chatId);
    final chat = at >= 0
        ? saved.removeAt(at)
        : CoachChat(id: _nextId++, title: 'TEST title: $question');
    saved.insert(0, chat);
    if (saved.length > 3) savedMessages.remove(saved.removeLast().id);
    (savedMessages[chat.id] ??= []).addAll([
      CoachMessage.user(question),
      CoachMessage.coach(reply, meals: meals),
    ]);
    return chat.id;
  }

  @override
  Future<CoachAnswer> ask(
    String question,
    List<CoachMessage> history, {
    int? chatId,
  }) async {
    questions.add(question);
    chatIds.add(chatId);
    histories.add(List.of(history));
    if (hold) {
      _wait = Completer<void>();
      await _wait!.future;
    }
    final f = failure;
    if (f != null) {
      failure = null;
      throw f;
    }
    final c = crash;
    if (c != null) {
      crash = null;
      throw c;
    }
    final reply = answer(question);
    return CoachAnswer(
      reply: reply,
      questionsLeft: questionsLeft--,
      chatId: _save(chatId, question, reply),
      meals: meals,
    );
  }
}
