import 'coach_meal.dart';

/// One message on the Coach screen (SPEC section 8).
class CoachMessage {
  const CoachMessage.user(this.text) : role = CoachRole.user, meals = const [];
  const CoachMessage.coach(this.text, {this.meals = const []})
    : role = CoachRole.coach;

  /// A problem line (busy, limit reached...). Shown as a gray line, never
  /// saved and never sent back to the coach.
  const CoachMessage.problem(this.text)
    : role = CoachRole.problem,
      meals = const [];

  final CoachRole role;
  final String text;

  /// The meals shown as cards under the coach's answer.
  final List<CoachMeal> meals;
}

enum CoachRole { user, coach, problem }

/// One saved chat in the menu. The coach writes the title.
class CoachChat {
  const CoachChat({required this.id, required this.title});
  final int id;
  final String title;
}

/// The coach's answer, how many questions are left today and the chat it
/// was saved in (null when saving failed).
class CoachAnswer {
  const CoachAnswer({
    required this.reply,
    this.questionsLeft,
    this.chatId,
    this.meals = const [],
  });
  final String reply;
  final int? questionsLeft;
  final int? chatId;
  final List<CoachMeal> meals;
}

/// A problem the server explained ([message] is shown as it is).
class CoachFailure implements Exception {
  const CoachFailure(this.code, this.message, {this.questionsLeft});
  final String code;
  final String message;
  final int? questionsLeft;

  @override
  String toString() => 'CoachFailure($code): $message';
}

/// Talks to the coach (the "coach" Edge Function) and the saved chats.
/// Tests use a pretend one.
abstract class CoachRepository {
  /// Asks [question] in the saved chat [chatId] (null = a new chat).
  /// [history] is the chat on screen (user and coach only), oldest first.
  /// Throws [CoachFailure].
  Future<CoachAnswer> ask(
    String question,
    List<CoachMessage> history, {
    int? chatId,
  });

  /// The user's saved chats (at most 3), the last used one first.
  Future<List<CoachChat>> chats();

  /// A saved chat's messages, oldest first.
  Future<List<CoachMessage>> messages(int chatId);

  Future<void> deleteChat(int chatId);
}
