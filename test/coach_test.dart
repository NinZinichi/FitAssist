import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/features/coach/data/coach_providers.dart';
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

    test('The whole chat goes along; problem lines never do', () async {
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
      expect(sent.length, 9);
      expect(sent.any((m) => m.role == CoachRole.problem), isFalse);
      expect(sent.last.text, 'TEST question 5');
      expect(sent.first.text, 'TEST question 1');
    });

    test('A very long chat sends its newest 40 messages', () async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeCoachRepository();
      final coach = CoachController(repo: repo, auth: auth);
      for (var i = 1; i <= 22; i++) {
        await coach.send('TEST question $i');
      }
      final sent = repo.histories.last;
      expect(sent.length, 40);
      expect(sent.first.text, 'TEST question 2');
      expect(sent.last.text, 'TEST answer to: TEST question 21');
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

  var now = DateTime(2026, 12, 21, 9);
  setUp(() => now = DateTime(2026, 12, 21, 9));

  Future<FakeCoachRepository> openCoach(WidgetTester tester) async {
    final auth = FakeAuthRepository()..signedIn = true;
    final repo = FakeCoachRepository();
    final coach = CoachController(repo: repo, auth: auth, now: () => now);
    await startApp(
      tester,
      auth: auth,
      extraOverrides: [coachControllerProvider.overrideWithValue(coach)],
    );
    await tapKey(tester, const Key('tab-coach'));
    return repo;
  }

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.enterText(find.byKey(const Key('coach-input')), question);
    await tester.pump();
    await tester.tap(find.byKey(const Key('coach-send')));
    await tester.pumpAndSettle();
  }

  group('Coach tab', () {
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

    testWidgets('Send: your bubble, typing dots, then the coach\'s answer', (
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

    testWidgets('Back within 5 minutes: same chat; after 5: a new one', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      await ask(tester, 'TEST hi');
      await tapKey(tester, const Key('tab-meals'));
      now = now.add(const Duration(minutes: 4, seconds: 59));
      await tapKey(tester, const Key('tab-coach'));
      expect(find.text('TEST answer to: TEST hi'), findsOneWidget);
      await ask(tester, 'TEST again');
      expect(repo.chatIds.last, 1);
      expect(repo.histories.last.length, 2);

      await tapKey(tester, const Key('tab-meals'));
      await tapKey(tester, const Key('tab-reports'));
      now = now.add(const Duration(minutes: 5));
      await tapKey(tester, const Key('tab-coach'));
      expect(find.text('TEST answer to: TEST hi'), findsNothing);
      expect(find.byKey(const Key('coach-empty')), findsOneWidget);
      expect(repo.saved.length, 1); // still in the menu
      await ask(tester, 'TEST new');
      expect(repo.chatIds.last, isNull);
      expect(repo.histories.last, isEmpty);
    });

    testWidgets('The same 5 minutes count when the app itself is left', (
      tester,
    ) async {
      await openCoach(tester);
      await ask(tester, 'TEST hi');
      Future<void> away(Duration time) async {
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        now = now.add(time);
        for (final s in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pumpAndSettle();
      }

      await away(const Duration(minutes: 2));
      expect(find.text('TEST answer to: TEST hi'), findsOneWidget);
      await away(const Duration(minutes: 6));
      expect(find.text('TEST answer to: TEST hi'), findsNothing);
    });

    testWidgets('An answer arriving on another tab is there when back', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      repo.hold = true;
      await tester.enterText(find.byKey(const Key('coach-input')), 'TEST slow');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await tester.pump();
      // The typing dots never settle, but they pause on another tab.
      await tester.tap(find.byKey(const Key('tab-home')));
      await tester.pumpAndSettle();
      repo.release();
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('tab-coach'));
      expect(find.text('TEST answer to: TEST slow'), findsOneWidget);
    });
  });

  group('Chat history', () {
    testWidgets('Menu: New Chat and a gray line when nothing is saved', (
      tester,
    ) async {
      await openCoach(tester);
      expect(find.byKey(const Key('coach-menu-panel')), findsNothing);
      await tapKey(tester, const Key('coach-menu'));
      expect(find.text('New Chat'), findsOneWidget);
      expect(find.text('No saved chats yet.'), findsOneWidget);
      await tapKey(tester, const Key('coach-menu'));
      expect(find.byKey(const Key('coach-menu-panel')), findsNothing);
    });

    testWidgets('3 chats, newest first; New Chat alone deletes nothing', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      for (final q in ['TEST one', 'TEST two', 'TEST three']) {
        await ask(tester, q);
        await tapKey(tester, const Key('coach-menu'));
        await tapKey(tester, const Key('coach-new-chat'));
        expect(find.byKey(const Key('coach-empty')), findsOneWidget);
      }
      await tapKey(tester, const Key('coach-menu'));
      double y(String q) => tester.getTopLeft(find.text('TEST title: $q')).dy;
      expect(y('TEST three') < y('TEST two'), isTrue);
      expect(y('TEST two') < y('TEST one'), isTrue);

      await ask(tester, 'TEST four');
      await tapKey(tester, const Key('coach-menu'));
      expect(find.text('TEST title: TEST four'), findsOneWidget);
      expect(find.text('TEST title: TEST one'), findsNothing);
      expect(repo.saved.length, 3);
    });

    testWidgets('A saved chat opens and goes on with its messages', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      await ask(tester, 'TEST one');
      await tapKey(tester, const Key('coach-menu'));
      await tapKey(tester, const Key('coach-new-chat'));
      await ask(tester, 'TEST two');
      await tapKey(tester, const Key('coach-menu'));
      await tapKey(tester, const Key('coach-chat-1'));
      expect(find.text('TEST answer to: TEST one'), findsOneWidget);
      expect(find.text('TEST answer to: TEST two'), findsNothing);
      await ask(tester, 'In English');
      expect(repo.chatIds.last, 1);
      expect(repo.histories.last.first.text, 'TEST one');
      expect(repo.saved.map((c) => c.id), [1, 2]); // now the newest
    });

    testWidgets('Hold a chat to delete it, after a question', (tester) async {
      final repo = await openCoach(tester);
      await ask(tester, 'TEST one');
      await tapKey(tester, const Key('coach-menu'));
      await tester.longPress(find.byKey(const Key('coach-chat-1')));
      await tester.pumpAndSettle();
      expect(find.text('Delete this chat?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(repo.saved.length, 1);

      await tester.longPress(find.byKey(const Key('coach-chat-1')));
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('confirm'));
      expect(repo.saved, isEmpty);
      expect(find.text('TEST answer to: TEST one'), findsNothing);
      expect(find.text('No saved chats yet.'), findsOneWidget);
    });

    testWidgets('No internet: a gray line, and nothing is deleted', (
      tester,
    ) async {
      final repo = await openCoach(tester);
      await ask(tester, 'TEST one');
      await tapKey(tester, const Key('coach-menu'));
      repo.offline = true;
      await tester.longPress(find.byKey(const Key('coach-chat-1')));
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('confirm'));
      expect(find.textContaining('Could not delete the chat.'), findsOneWidget);
      expect(find.text('TEST answer to: TEST one'), findsOneWidget);
      await tapKey(tester, const Key('coach-menu'));
      await tapKey(tester, const Key('coach-menu'));
      expect(find.textContaining('Could not load your chats.'), findsOneWidget);
    });

    test(
      'New Chat while waiting: the late answer is not shown there',
      () async {
        final auth = FakeAuthRepository()..signedIn = true;
        final repo = FakeCoachRepository()..hold = true;
        final coach = CoachController(repo: repo, auth: auth);
        final sent = coach.send('TEST slow');
        coach.newChat();
        repo.release();
        await sent;
        expect(coach.messages, isEmpty);
        expect(coach.chatId, isNull);
        expect(repo.saved.length, 1);
      },
    );

    test('Another account does not see the menu of the last one', () async {
      final auth = FakeAuthRepository()..signedIn = true;
      final coach = CoachController(repo: FakeCoachRepository(), auth: auth);
      await coach.send('TEST question');
      await coach.loadChats();
      expect(coach.chats!.length, 1);
      await auth.signOut();
      expect(coach.chats, isNull);
      expect(coach.chatId, isNull);
    });
  });
}
