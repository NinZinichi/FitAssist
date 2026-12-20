/// One message on the Coach screen. Nothing is saved (no chat history,
/// SPEC section 8): messages live only while the Coach tab is open.
class CoachMessage {
  const CoachMessage.user(this.text) : role = CoachRole.user;
  const CoachMessage.coach(this.text) : role = CoachRole.coach;

  /// A problem line (busy, limit reached...). Shown as a gray line and
  /// never sent back to the coach.
  const CoachMessage.problem(this.text) : role = CoachRole.problem;

  final CoachRole role;
  final String text;
}

enum CoachRole { user, coach, problem }

/// The coach's answer and how many questions are left today.
class CoachAnswer {
  const CoachAnswer({required this.reply, this.questionsLeft});
  final String reply;
  final int? questionsLeft;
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

/// Talks to the coach (the "coach" Edge Function). Tests use a pretend one.
abstract class CoachRepository {
  /// Asks [question]; [history] is the last few messages on screen
  /// (user and coach only), oldest first. Throws [CoachFailure].
  Future<CoachAnswer> ask(String question, List<CoachMessage> history);
}
