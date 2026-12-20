import 'dart:async';

import 'package:fitassist/features/coach/domain/coach_repository.dart';

/// A pretend coach: never calls Gemini. Replies with made-up TEST text, or
/// throws [failure] once when it is set. [hold] keeps the answer waiting
/// until [release] is called (to see "Typing…").
class FakeCoachRepository implements CoachRepository {
  final questions = <String>[];
  final histories = <List<CoachMessage>>[];
  CoachFailure? failure;
  Object? crash;
  int questionsLeft = 19;
  bool hold = false;
  Completer<void>? _wait;

  String Function(String question) answer = (q) => 'TEST answer to: $q';

  void release() => _wait?.complete();

  @override
  Future<CoachAnswer> ask(String question, List<CoachMessage> history) async {
    questions.add(question);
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
    return CoachAnswer(reply: answer(question), questionsLeft: questionsLeft--);
  }
}
