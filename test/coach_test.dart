import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/features/coach/domain/coach_controller.dart';
import 'package:fitassist/features/coach/domain/coach_repository.dart';
import 'package:fitassist/features/coach/presentation/coach_screen.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_coach.dart';

/// Step 2.9: the Coach tab. The coach is pretend (FakeCoachRepository):
/// these tests never call Gemini. All questions and answers are made-up TEST text.
void main() {
  group('Coach rules', () {
    test('A question must have text and be at most 500 characters', () {
      expect(CoachController.questionError('   '), 'Type a question first.');
      expect(CoachController.questionError('a' * 500), isNull);
      expect(
        CoachController.questionError('a' * 501),
        'Questions can be up to 500 characters.',
      );
    });

    test('Only the last 6 messages go along; problem lines never do', () async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeCoachRepository();
      final coach = CoachController(repo: repo, auth: auth);
      for (var i = 1; i <= 4; i++) {
        await coach.send('TEST question $i');
      }
      repo.failure = const CoachFailure('busy', 'TEST busy');
      await coach.send('TEST question 5');
      await coach.send('TEST question 6');
      // 4 questions + 4 answers, then question 5 + a problem line.
      final sent = repo.histories.last;
      expect(sent.length, 6);
      expect(sent.any((m) => m.role == CoachRole.problem), isFalse);
      expect(sent.last.text, 'TEST question 5');
      expect(sent.first.text, 'TEST answer to: TEST question 2');
    });

    test('Another account signing in forgets the chat', () async {
      final auth = FakeAuthRepository()..signedIn = true;
      final coach = CoachController(repo: FakeCoachRepository(), auth: auth);
      await coach.send('TEST question');
      expect(coach.messages.length, 2);
      await auth.signOut();
      expect(coach.messages, isEmpty);
    });

    test('**Bold** and "- " list lines are shown as bold and •', () {
      final span = CoachText.spans('Try **Arroz caldo**:\n- 1 serving');
      final parts = span.children!.cast<TextSpan>();
      expect(parts.map((s) => s.text).join(), 'Try Arroz caldo:\n• 1 serving');
      final bold = parts.firstWhere((s) => s.text == 'Arroz caldo');
      expect(bold.style!.fontWeight, FontWeight.w800);
    });
  });

  group('Coach tab', () {
    Future<FakeCoachRepository> openCoach(WidgetTester tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeCoachRepository();
      await startApp(tester, auth: auth, coach: repo);
      await tapKey(tester, const Key('tab-coach'));
      return repo;
    }

    testWidgets('Title only, gray empty line, note, no quick buttons', (
      tester,
    ) async {
      await openCoach(tester);
      expect(find.text('AI Coach'), findsOneWidget);
      expect(find.text('Safety & Allergy Filtered'), findsNothing);
      expect(find.text('Safe Meals'), findsNothing);
      expect(find.text('Safe Exercises'), findsNothing);
      expect(
        find.text('Ask about your workouts, meals or targets.'),
        findsOneWidget,
      );
      expect(find.text('Not medical advice.'), findsOneWidget);
      expect(find.text('Ask FitAssist AI Coach...'), findsOneWidget);
    });

    testWidgets('Send: your bubble, Typing…, then the coach\'s answer', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      repo.hold = true;
      await tester.enterText(
        find.byKey(const Key('coach-input')),
        '  How can I hit my protein today?  ',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pump();
      expect(find.text('How can I hit my protein today?'), findsOneWidget);
      expect(find.byKey(const Key('coach-typing')), findsOneWidget);
      expect(find.byKey(const Key('coach-empty')), findsNothing);
      // The box is emptied and the arrow waits for the answer.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('coach-input')))
            .controller!
            .text,
        '',
      );

      repo.release();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('coach-typing')), findsNothing);
      expect(
        find.text('TEST answer to: How can I hit my protein today?'),
        findsOneWidget,
      );
      expect(repo.questions, ['How can I hit my protein today?']);
      expect(repo.histories.single, isEmpty);
    });

    testWidgets('An empty box sends nothing', (tester) async {
      final repo = await openCoach(tester);
      await tester.enterText(find.byKey(const Key('coach-input')), '   ');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pumpAndSettle();
      expect(repo.questions, isEmpty);
      expect(find.byKey(const Key('coach-empty')), findsOneWidget);
    });

    testWidgets('Problems show as a gray line (limit, busy, no internet)', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      repo.failure = const CoachFailure(
        'daily_limit',
        "You've used your 20 questions today. Try again tomorrow.",
        questionsLeft: 0,
      );
      await tester.enterText(find.byKey(const Key('coach-input')), 'TEST one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pumpAndSettle();
      expect(
        find.text("You've used your 20 questions today. Try again tomorrow."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('coach-bubble-coach')), findsNothing);

      repo.crash = Exception('TEST crash');
      await tester.enterText(find.byKey(const Key('coach-input')), 'TEST two');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pumpAndSettle();
      expect(
        find.text('The coach is busy right now. Try again in a minute.'),
        findsOneWidget,
      );
    });

    testWidgets('Leaving the Coach tab clears the chat (nothing saved)', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      await tester.enterText(find.byKey(const Key('coach-input')), 'TEST hi');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pumpAndSettle();
      expect(find.text('TEST answer to: TEST hi'), findsOneWidget);

      await tapKey(tester, const Key('tab-meals'));
      await tapKey(tester, const Key('tab-coach'));
      expect(find.text('TEST answer to: TEST hi'), findsNothing);
      expect(find.byKey(const Key('coach-empty')), findsOneWidget);

      // A follow-up after coming back starts with no history.
      await tester.enterText(
        find.byKey(const Key('coach-input')),
        'TEST again',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pumpAndSettle();
      expect(repo.histories.last, isEmpty);
    });

    testWidgets('An answer arriving after leaving the tab is dropped', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      repo.hold = true;
      await tester.enterText(find.byKey(const Key('coach-input')), 'TEST slow');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pump();
      await tapKey(tester, const Key('tab-home'));
      repo.release();
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('tab-coach'));
      expect(find.text('TEST answer to: TEST slow'), findsNothing);
      expect(find.byKey(const Key('coach-empty')), findsOneWidget);
    });
  });
}
