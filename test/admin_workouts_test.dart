import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/shell/admin_calls.dart';
import 'package:fitassist/admin/workouts/admin_workouts_repository.dart';
import 'package:fitassist/admin/workouts/supabase_admin_workouts_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// The first bytes of each file type, enough for the check.
Uint8List fileStart(String text) => Uint8List.fromList(latin1.encode(text));
final gif = base64Decode(
  'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
);

/// Types, then waits until a search has come.
Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pumpAndSettle();
}

/// Picks [choice] in the drop-down [key].
Future<void> choose(WidgetTester tester, String key, String choice) async {
  await tapKey(tester, key);
  // A long list builds only the choices near the chosen one.
  final menu = find.byType(Scrollable).last;
  if (find.text(choice).evaluate().isEmpty) {
    await tester.drag(menu, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(choice), 100, scrollable: menu);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

String shown(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// Logged in, on the Workouts page.
Future<Browser> onWorkouts(
  WidgetTester tester, {
  bool routines = false,
  Size? size,
}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-workouts');
  if (routines) await tapKey(tester, 'tab-1');
  return b;
}

void main() {
  group('Lists', () {
    testWidgets('Exercises: search, filters, Clear, kept after opening one', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      expect(shown(tester, 'workout-count'), '5 exercises');
      expect(find.text('2 dumbbells'), findsOneWidget);
      expect(find.text('Added by a deleted admin'), findsOneWidget);
      await type(tester, 'workout-search', 'curl');
      expect(shown(tester, 'workout-count'), '1 exercise');
      await tapKey(tester, 'exercise-3');
      await press(tester, '←  Back');
      expect(shown(tester, 'workout-count'), '1 exercise');
      await tapKey(tester, 'clear-filters');
      await choose(tester, 'filter-used', 'Not used');
      expect(shown(tester, 'workout-count'), '3 exercises');
      await choose(tester, 'filter-safety', 'Not set');
      await choose(tester, 'filter-muscle', 'Abs');
      expect(b.workouts.lastExercises!.filters, {
        'used': 'no',
        'safety': 'no',
        'muscle': 'Abs',
      });
      await choose(tester, 'filter-muscle', 'Muscle in routines: All');
      expect(b.workouts.lastExercises!.filters.keys, ['used', 'safety']);

      // The safety filter names the pain areas, and finds one of them.
      await tapKey(tester, 'clear-filters');
      expect(find.text('Back, Arms'), findsOneWidget);
      expect(find.text('Not set'), findsWidgets);
      await choose(tester, 'filter-safety', 'Arms');
      expect(b.workouts.lastExercises!.filters, {'safety': 'arms'});
      expect(find.text('Safety filter: Arms'), findsOneWidget);
      expect(shown(tester, 'workout-count'), '1 exercise');
    });

    testWidgets('Routines: shown or not, own search, kept after opening one', (
      tester,
    ) async {
      await onWorkouts(tester);
      await type(tester, 'workout-search', 'curl');
      await tapKey(tester, 'tab-1');
      expect(shown(tester, 'workout-count'), '3 routines');
      expect(find.text('Shown to users'), findsNWidgets(2));
      await choose(tester, 'filter-shown', 'Not shown');
      expect(shown(tester, 'workout-count'), '1 routine');
      await tapKey(tester, 'routine-13');
      await press(tester, '←  Back');
      expect(shown(tester, 'workout-count'), '1 routine');
      await tapKey(tester, 'tab-0');
      expect(shown(tester, 'workout-count'), '1 exercise');
    });

    testWidgets('A problem shows Try Again; a lost admin leaves', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      b.workouts.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'page-size-25');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.workouts.failure = null;
      await press(tester, 'Try Again');
      expect(shown(tester, 'workout-count'), '5 exercises');
      b.workouts.failure = const AdminAccessLost('Not an admin any more.');
      await tapKey(tester, 'page-size-50');
      expect(b.auth.isSignedIn, isFalse);
    });
  });

  group('Exercise', () {
    testWidgets('Add with a safety filter', (tester) async {
      final b = await onWorkouts(tester);
      await tapKey(tester, 'add-exercise');
      await tapKey(tester, 'save-exercise');
      expect(find.text('Enter a name'), findsOneWidget);
      await type(tester, 'exercise-name', ' TEST Jump ');
      await tapKey(tester, 'safety-waist-1');
      await tapKey(tester, 'safety-shoulder-3');
      await tapKey(tester, 'safety-knee-2');
      await tapKey(tester, 'save-exercise');
      expect(find.text('Pick an exercise'), findsOneWidget);
      expect(b.workouts.actions, 0);

      // An exercise without dumbbells never gets a dumbbell exercise instead.
      await type(tester, 'search-knee', 'curl');
      expect(
        find.text('No other exercise without dumbbells found.'),
        findsOneWidget,
      );
      await type(tester, 'search-knee', 'bridge');
      await tapKey(tester, 'pick-knee-4');
      expect(shown(tester, 'replacement-knee'), 'TEST Bridge');
      await type(tester, 'from-knee', '12');
      await type(tester, 'to-knee', '10');
      expect(find.text('Too low'), findsOneWidget);
      await type(tester, 'to-knee', '15');
      await tapKey(tester, 'save-exercise');
      final s = b.workouts.savedExercise!;
      expect(s.name, 'TEST Jump');
      expect(s.dumbbells, isNull);
      expect(
        [for (final r in s.rules) '${r.area} ${r.action.name}'],
        ['shoulder remove', 'waist allow', 'knee replace'],
      );
      expect(s.rules.last.replacementId, 4);
      expect(s.rules.last.target!.min, 12);
      expect(s.rules.last.target!.max, 15);
      expect(find.text('TEST Jump was added.'), findsOneWidget);
    });

    testWidgets('Edit: opens as saved, taken back asks nothing', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      b.workouts.rules[2] = const [
        SafetyRule(
          'knee',
          SafetyAction.replace,
          replacementId: 4,
          replacementName: 'TEST Bridge',
          target: Target(30, 40, seconds: true),
        ),
      ];
      await tapKey(tester, 'exercise-2');
      expect(shown(tester, 'replacement-knee'), 'TEST Bridge');
      // Nothing changed: the button is off.
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.actions, 0);
      await tapKey(tester, 'safety-knee-3');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      await tapKey(tester, 'safety-knee-2');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsNothing);

      await tapKey(tester, 'exercise-2');
      await tapKey(tester, 'safety-knee-0');
      b.workouts.failure = const AuthFailure('Someone else changed it.');
      await tapKey(tester, 'save-exercise');
      expect(find.text('Someone else changed it.'), findsOneWidget);
      b.workouts.failure = null;
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.savedExercise!.rules, isEmpty);
    });

    testWidgets('Equipment, muscles, how-to and picture', (tester) async {
      final b = await onWorkouts(tester);
      await choose(tester, 'filter-equipment', 'Cable');
      await choose(tester, 'filter-body', 'Back');
      expect(shown(tester, 'workout-count'), '1 exercise');
      await tapKey(tester, 'exercise-5');
      expect(b.workouts.picturesAsked, ['videos/5.gif']);
      expect(find.byKey(const Key('exercise-picture')), findsOneWidget);
      expect(find.textContaining('© Gym visual'), findsOneWidget);
      expect(find.text('Sit down.\nPull the bar.'), findsOneWidget);
      expect(find.text('biceps, delts'), findsOneWidget);

      await choose(tester, 'equipment', 'Band');
      await choose(tester, 'target', 'Lats');
      await type(tester, 'other-muscles', ' biceps ,, traps');
      await type(tester, 'steps', 'x\n' * 31);
      expect(find.text('Use at most 30 steps'), findsOneWidget);
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.actions, 0);
      await type(tester, 'steps', ' Stand up.\n\nPull. ');
      await tapKey(tester, 'save-exercise');
      final s = b.workouts.savedExercise!;
      expect((s.equipment, s.dumbbells), ('band', null));
      expect((s.bodyPart, s.target), ('back', 'lats'));
      expect(s.otherMuscles, ['biceps', 'traps']);
      expect(s.steps, ['Stand up.', 'Pull.']);
    });

    testWidgets('Own picture: add, refuse, remove, original', (tester) async {
      final b = await onWorkouts(tester);
      b.workouts.pictures_[5] = const ExercisePictures(
        original: 'videos/5.gif',
      );
      await tapKey(tester, 'exercise-5');
      expect(find.text('Change Picture'), findsOneWidget);
      expect(find.byKey(const Key('original-picture')), findsNothing);
      expect(find.byKey(const Key('picture-credit')), findsNothing);

      // Cancelled, too big, a wrong type under a picture's name.
      b.pickedPicture = null;
      await tapKey(tester, 'pick-picture');
      expect(find.byKey(const Key('picture-problem')), findsNothing);
      b.pickedPicture = Uint8List(PictureFile.maxBytes + 1);
      await tapKey(tester, 'pick-picture');
      expect(find.textContaining('larger than 5 MB'), findsOneWidget);
      b.pickedPicture = fileStart('%PDF-1.7 not a picture');
      await tapKey(tester, 'pick-picture');
      expect(find.textContaining('Pick a JPG'), findsOneWidget);
      expect(find.textContaining('© Gym visual'), findsOneWidget);

      // Taken: no Gym visual name under it any more.
      b.pickedPicture = gif;
      await tapKey(tester, 'pick-picture');
      expect(find.byKey(const Key('picture-problem')), findsNothing);
      expect(find.byKey(const Key('exercise-picture')), findsOneWidget);
      expect(find.textContaining('© Gym visual'), findsNothing);
      await type(tester, 'picture-credit', 'x' * 81);
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.actions, 0);

      // Removed, then the original again: nothing left to save.
      await tapKey(tester, 'remove-picture');
      expect(find.text('No picture yet'), findsOneWidget);
      await tapKey(tester, 'original-picture');
      expect(find.textContaining('© Gym visual'), findsOneWidget);

      await tapKey(tester, 'pick-picture');
      await type(tester, 'picture-credit', ' TEST team ');
      await tapKey(tester, 'save-exercise');
      final p = b.workouts.savedExercise!.picture;
      expect(p.file!.type, 'gif');
      expect(
        (p.own, p.credit, p.hidden, p.before),
        (null, 'TEST team', false, null),
      );
    });

    testWidgets('Own picture online: kept, removed, deleted with it', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      b.workouts.pictures_[4] = const ExercisePictures(
        own: 'own/4.png',
        credit: 'Ana',
      );
      await tapKey(tester, 'exercise-4');
      expect(b.workouts.picturesAsked, ['own/4.png']);
      expect(find.text('Ana'), findsOneWidget);
      await type(tester, 'exercise-name', 'TEST Bridge 2');
      await tapKey(tester, 'save-exercise');
      var p = b.workouts.savedExercise!.picture;
      expect(
        (p.file, p.own, p.credit, p.before),
        (null, 'own/4.png', 'Ana', 'own/4.png'),
      );
      // The "was saved" message covers the button for a moment.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tapKey(tester, 'exercise-4');
      await tapKey(tester, 'remove-picture');
      expect(find.byKey(const Key('original-picture')), findsNothing);
      await tapKey(tester, 'save-exercise');
      p = b.workouts.savedExercise!.picture;
      expect((p.own, p.hidden, p.before), (null, false, 'own/4.png'));
      await tapKey(tester, 'exercise-4');
      await tapKey(tester, 'delete-exercise');
      await tester.tap(find.text('Delete Exercise').last);
      await tester.pumpAndSettle();
      expect(b.workouts.deletedPicture, 'own/4.png');
    });

    testWidgets('A new exercise can start with a picture', (tester) async {
      final b = await onWorkouts(tester);
      await press(tester, 'Add Exercise');
      expect(find.text('No picture yet'), findsOneWidget);
      b.pickedPicture = gif;
      await tapKey(tester, 'pick-picture');
      await type(tester, 'exercise-name', 'TEST New');
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.savedExercise!.picture.file!.bytes, gif);
    });

    test('The file type comes from its first bytes', () {
      String? of(String s) => PictureFile.of(fileStart(s))?.type;
      expect(of('GIF89a'), 'gif');
      expect(of('\u0089PNG\r\n'), 'png');
      expect(of('\u00ff\u00d8\u00ff\u00e0'), 'jpg');
      expect(of('RIFF1234WEBPVP8 '), 'webp');
      expect(of('RIFF1234WAVE'), isNull);
      expect(of('<svg'), isNull);
      expect(of(''), isNull);
    });

    testWidgets('A picture that does not load: Try Again; none: it says so', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      await tapKey(tester, 'exercise-1');
      expect(find.text('No picture yet'), findsOneWidget);
      expect(find.text('Add Picture'), findsOneWidget);
      await press(tester, '←  Back');
      b.workouts.pictureWorks = false;
      await tapKey(tester, 'exercise-5');
      expect(find.text('The picture could not be loaded.'), findsOneWidget);
      b.workouts.pictureWorks = true;
      await press(tester, 'Try Again');
      expect(find.byKey(const Key('exercise-picture')), findsOneWidget);
    });

    testWidgets('No dumbbell while a bodyweight routine uses it', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      await tapKey(tester, 'exercise-1');
      await choose(tester, 'equipment', '1 dumbbell');
      expect(find.byKey(const Key('in-bodyweight')), findsOneWidget);
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.actions, 0);
      await choose(tester, 'equipment', 'Bodyweight');
      await press(tester, '←  Back');
      // In a dumbbell routine it may change, with a warning.
      await tapKey(tester, 'exercise-3');
      await choose(tester, 'equipment', '1 dumbbell');
      expect(find.textContaining('changes for users in 1'), findsOneWidget);
      await tapKey(tester, 'save-exercise');
      expect(b.workouts.savedExercise!.dumbbells, 1);
    });

    testWidgets('Delete: refused with the reason while used, then done', (
      tester,
    ) async {
      final b = await onWorkouts(tester);
      await tapKey(tester, 'exercise-1');
      await tapKey(tester, 'delete-exercise');
      expect(find.text('This exercise is in use'), findsOneWidget);
      expect(find.byKey(const Key('confirm-delete-exercise')), findsNothing);
      await press(tester, 'OK');
      await press(tester, '←  Back');
      await tapKey(tester, 'exercise-4');
      await tapKey(tester, 'delete-exercise');
      await tapKey(tester, 'confirm-delete-exercise');
      expect(b.workouts.deleted, [4]);
      expect(find.text('TEST Bridge was deleted.'), findsOneWidget);
    });

    testWidgets('One that is gone; a small window fits', (tester) async {
      final b = await onWorkouts(tester, size: const Size(390, 800));
      await tapKey(tester, 'exercise-3');
      await tapKey(tester, 'safety-knee-2');
      await press(tester, '←  Back');
      await press(tester, 'Discard');
      b.workouts.exercises_.removeWhere((e) => e.id == 4);
      await tapKey(tester, 'exercise-4');
      expect(find.text('This exercise no longer exists.'), findsOneWidget);
    });
  });

  group('Routine', () {
    testWidgets('Add without days: only saved', (tester) async {
      final b = await onWorkouts(tester, routines: true);
      await tapKey(tester, 'add-routine');
      await tapKey(tester, 'save-routine');
      expect(find.text('Add at least one exercise.'), findsOneWidget);
      await type(tester, 'routine-name', 'TEST Upper');
      await type(tester, 'rest-seconds', '5');
      expect(find.text('10–300'), findsOneWidget);
      await type(tester, 'rest-seconds', '60');
      // A bodyweight routine finds everything but dumbbell exercises.
      await type(tester, 'search-exercise', 'curl');
      expect(
        find.text('No other exercise without dumbbells found.'),
        findsOneWidget,
      );
      await type(tester, 'search-exercise', 'bridge');
      await tapKey(tester, 'pick-exercise-4');
      await tapKey(tester, 'save-routine');
      expect(find.text('Check the parts marked in red.'), findsOneWidget);
      expect(b.workouts.actions, 0);
      await choose(tester, 'muscle-0', 'Legs');
      await type(tester, 'sets-0', '3');
      await type(tester, 'from-0', '30');
      await type(tester, 'to-0', '400');
      expect(find.text('1–300'), findsOneWidget);
      await choose(tester, 'side-0', 'each leg');
      await choose(tester, 'unit-0', 'seconds');
      expect(find.text('1–300'), findsNothing);
      await tapKey(tester, 'save-routine');
      final s = b.workouts.savedRoutine!;
      expect(s.title, 'TEST Upper');
      expect(s.restSeconds, 60);
      expect(s.days, isEmpty);
      final i = s.items.single;
      expect((i.exerciseId, i.muscle, i.sets), (4, 'Legs', 3));
      expect((i.target.min, i.target.max, i.target.seconds), (30, 400, true));
      expect(i.target.perSide, isNull);
    });

    testWidgets('Days: Replace it?, each plan keeps its number of days', (
      tester,
    ) async {
      final b = await onWorkouts(tester, routines: true);
      await tapKey(tester, 'routine-13');
      expect(shown(tester, 'plan-3'), '3 of 3 workout days');
      await tapKey(tester, 'day-3-1');
      expect(find.text('Replace it?'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(find.text('This one'), findsNothing);
      await tapKey(tester, 'day-3-1');
      await press(tester, 'Replace');
      expect(find.text('This one'), findsOneWidget);
      expect(shown(tester, 'plan-3'), '3 of 3 workout days');
      // A rest day needs no question, but is one too many.
      await tapKey(tester, 'day-3-5');
      expect(shown(tester, 'plan-3'), '4 of 3 workout days • 1 too many');
      await tapKey(tester, 'save-routine');
      expect(find.textContaining('it now has 4'), findsOneWidget);
      expect(b.workouts.actions, 0);
      await tapKey(tester, 'day-3-5');
      await tapKey(tester, 'save-routine');
      final d = b.workouts.savedRoutine!.days.single;
      // Sent with who had the day, so another admin's change is noticed.
      expect((d.plan, d.day, d.routine!.id), (3, 1, 11));
    });

    testWidgets('One that users have: its days cannot just be left empty', (
      tester,
    ) async {
      final b = await onWorkouts(tester, routines: true);
      await tapKey(tester, 'routine-11');
      expect(find.text('This one'), findsNWidgets(25));
      // Level and equipment are locked.
      await tapKey(tester, 'level-1');
      expect(find.text('This one'), findsNWidgets(25));
      await tapKey(tester, 'day-4-2');
      expect(shown(tester, 'plan-4'), '3 of 4 workout days • Needs 1 more');
      await tapKey(tester, 'save-routine');
      expect(b.workouts.actions, 0);
      await tapKey(tester, 'day-4-2');
      await tapKey(tester, 'delete-routine');
      expect(find.text('This routine is in use'), findsOneWidget);
      await press(tester, 'OK');
      // It never had a name: may stay empty.
      await type(tester, 'sets-0', '4');
      await tapKey(tester, 'save-routine');
      expect(b.workouts.savedRoutine!.title, isNull);
      expect(b.workouts.savedRoutine!.items.first.sets, 4);
      expect(b.workouts.savedRoutine!.items.first.target.perSide, 'leg');
      expect(b.workouts.savedRoutine!.days, hasLength(25));
    });

    testWidgets('Drag into another order, remove one', (tester) async {
      final b = await onWorkouts(tester, routines: true);
      await tapKey(tester, 'routine-13');
      expect(find.text('1. TEST Squat'), findsOneWidget);
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('drag-0'))),
      );
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, 25));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('1. TEST Plank'), findsOneWidget);
      await tapKey(tester, 'save-routine');
      expect(
        [for (final i in b.workouts.savedRoutine!.items) i.exerciseId],
        [2, 1],
      );
      await tapKey(tester, 'routine-13');
      await tapKey(tester, 'remove-0');
      expect(find.text('1. TEST Plank'), findsOneWidget);
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Discard');
    });

    testWidgets('A dumbbell exercise blocks a change to bodyweight', (
      tester,
    ) async {
      final b = await onWorkouts(tester, routines: true);
      await tapKey(tester, 'add-routine');
      await tapKey(tester, 'equipment-1');
      expect(find.text('Routine 1'), findsWidgets);
      await type(tester, 'search-exercise', 'curl');
      await tapKey(tester, 'pick-exercise-3');
      // Its usual muscle group is filled in.
      expect(find.text('Biceps'), findsOneWidget);
      await tapKey(tester, 'equipment-0');
      expect(
        find.text('A bodyweight routine cannot have a dumbbell exercise.'),
        findsOneWidget,
      );
      await type(tester, 'routine-name', 'TEST');
      await type(tester, 'sets-0', '3');
      await type(tester, 'from-0', '8');
      await type(tester, 'to-0', '8');
      await tapKey(tester, 'save-routine');
      expect(b.workouts.actions, 0);
    });

    testWidgets('Delete; a small window fits', (tester) async {
      final b = await onWorkouts(
        tester,
        routines: true,
        size: const Size(390, 800),
      );
      await tapKey(tester, 'routine-13');
      await tapKey(tester, 'delete-routine');
      await tapKey(tester, 'confirm-delete-routine');
      expect(b.workouts.deleted, [13]);
      expect(shown(tester, 'workout-count'), '2 routines');
    });
  });

  group('Server calls', () {
    late List<(String, Object?)> sent;
    late List<String> files;
    late Map<String, Object?> answers;

    SupabaseAdminWorkoutsRepository repo() => SupabaseAdminWorkoutsRepository(
      SupabaseClient(
        'http://localhost',
        'key',
        httpClient: MockClient((r) async {
          final name = r.url.pathSegments.last;
          if (r.url.path.contains('/storage/')) {
            files.add(
              '${r.method} ${r.url.path} ${r.method == 'DELETE' ? r.body : ''}',
            );
            return http.Response(
              r.method == 'DELETE' ? '[]' : '{"Key":"x","Id":"x"}',
              200,
              headers: {'content-type': 'application/json'},
              request: r,
            );
          }
          sent.add((name, r.body.isEmpty ? null : jsonDecode(r.body)));
          final a = answers[name];
          return http.Response(
            jsonEncode(a),
            a is Map && a.containsKey('hint') ? 400 : 200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: r,
          );
        }),
      ),
    );

    setUp(() {
      sent = [];
      files = [];
      answers = {};
    });

    test('Own picture: online first, then saved, then the old one goes; '
        'refused = the new one goes', () async {
      ExerciseInput input(PictureInput p) =>
          ExerciseInput(name: 'TEST', rules: const [], picture: p);
      answers = {'admin_save_exercise': 5, 'admin_delete_exercise': null};
      final r = repo();
      final f = PictureFile.of(gif);
      await r.saveExercise(
        null,
        input(PictureInput(file: f, credit: 'Ana', before: 'own/old.png')),
      );
      final p = ((sent.last.$2! as Map)['p_details'] as Map)['picture'] as Map;
      expect(p['own'], matches(r'^own/[0-9-]+\.gif$'));
      expect((p['credit'], p['hidden']), ('Ana', false));
      expect(files[0], startsWith('POST'));
      expect(files[0], contains(p['own'] as String));
      expect(files[1], allOf(startsWith('DELETE'), contains('own/old.png')));

      // Unchanged: no files move.
      files.clear();
      await r.saveExercise(
        null,
        input(const PictureInput(own: 'own/a.png', before: 'own/a.png')),
      );
      expect(files, isEmpty);

      answers['admin_save_exercise'] = {
        'hint': 'changed',
        'code': 'P0001',
        'message': 'x',
      };
      await expectLater(
        r.saveExercise(null, input(PictureInput(file: f, before: 'own/a.png'))),
        throwsA(isA<AuthFailure>()),
      );
      expect(files.length, 2);
      expect(files[1], allOf(contains('.gif'), isNot(contains('own/a.png'))));

      files.clear();
      await r.deleteExercise(5, ownPicture: 'own/a.png');
      expect(files.single, contains('own/a.png'));
    });

    test('Safety filter: a pain area, or no rule at all', () async {
      answers = {'admin_list_exercises': <Object>[]};
      final r = repo();
      Future<(Object?, Object?)> asked(String choice) async {
        await r.exercises(ListQuery(filters: {'safety': choice}));
        final body = sent.last.$2! as Map;
        return (body['p_pain_area'], body['p_safety']);
      }

      expect(await asked('arms'), ('arms', null));
      expect(await asked('no'), (null, false));
    });

    test('Exercise: read and saved with its rules', () async {
      answers = {
        'admin_list_exercises': [
          {
            'id': 5,
            'name': 'TEST',
            'equipment': 'cable',
            'body_part': 'back',
            'target_muscle': 'lats',
            'dumbbell_count': null,
            'muscle_groups': ['Legs'],
            'routine_count': 1,
            'rule_count': 1,
            'pain_areas': ['knee'],
            'added_by_name': 'admin',
            'updated_at': '2026-12-22T01:02:03.123456+00:00',
            'total': 1,
          },
        ],
        'admin_exercise_details': {
          'secondary_muscles': ['biceps'],
          'steps': ['One.', 'Two.'],
          'gif_path': 'videos/5.gif',
          'routines': [
            {
              'id': 1,
              'fitness_level': 'beginner',
              'equipment': 'bodyweight',
              'day_number': 1,
              'title': null,
            },
          ],
          'replacement_for': ['TEST B'],
          'rules': [
            {
              'pain_area': 'knee',
              'action': 'replace',
              'replacement_exercise_id': 7,
              'replacement_name': 'TEST C',
              'replacement_dumbbell': false,
              'target_min': 10,
              'target_max': 12,
              'unit': 'reps',
              'per_side': 'leg',
            },
          ],
        },
        'admin_save_exercise': 5,
      };
      final r = repo();
      final d = (await r.exercise(5))!;
      expect(d.routines.single.full, 'Beginner • Bodyweight • Routine 1');
      expect(d.replacementFor, ['TEST B']);
      await r.saveExercise(
        d.exercise,
        ExerciseInput(
          name: 'TEST',
          equipment: d.exercise.equipment,
          bodyPart: d.exercise.bodyPart,
          target: d.exercise.target,
          otherMuscles: d.otherMuscles,
          steps: d.steps,
          rules: d.rules,
        ),
      );
      final body = sent.last.$2! as Map;
      expect(body['p_updated_at'], '2026-12-22T01:02:03.123456+00:00');
      expect(d.pictures.original, 'videos/5.gif');
      expect(body['p_dumbbells'], isNull);
      expect(body['p_details'], {
        'equipment': 'cable',
        'body_part': 'back',
        'target_muscle': 'lats',
        'secondary_muscles': ['biceps'],
        'steps': ['One.', 'Two.'],
        'picture': {'own': null, 'credit': null, 'hidden': false},
      });
      expect((body['p_rules'] as List).single, {
        'pain_area': 'knee',
        'action': 'replace',
        'replacement_exercise_id': 7,
        'target_min': 10,
        'target_max': 12,
        'unit': 'reps',
        'per_side': 'leg',
      });
    });

    test('Labels of equipment', () {
      expect(equipmentText('dumbbell', 1), '1 dumbbell');
      expect(equipmentText('dumbbell', 2), '2 dumbbells');
      expect(equipmentText('bodyweight', null), 'Bodyweight');
      expect(equipmentText('ez barbell', null), 'EZ barbell');
      expect(equipmentText('smith machine', null), 'Smith machine');
    });

    test('Filters and pages go to the database', () async {
      answers = {'admin_list_routines': <Object>[]};
      await repo().routines(
        const ListQuery(filters: {'level': 'beginner', 'shown': 'no'}, page: 2),
      );
      final body = sent.single.$2! as Map;
      expect(body['p_level'], 'beginner');
      expect(body['p_shown'], false);
      expect(body['p_equipment'], isNull);
      expect(body['p_offset'], 20);
    });

    test('Routine: days are sent with who had them', () async {
      answers = {'admin_save_routine': 9};
      await repo().saveRoutine(
        null,
        const RoutineInput(
          title: 'TEST',
          level: 'beginner',
          equipment: 'bodyweight',
          restSeconds: 45,
          items: [
            RoutineItem(
              exerciseId: 5,
              name: 'TEST',
              muscle: 'Legs',
              sets: 3,
              target: Target(8, 10),
            ),
          ],
          days: [PlanDay(3, 1, null)],
        ),
      );
      final body = sent.single.$2! as Map;
      expect(body['p_id'], isNull);
      expect(body['p_rest_seconds'], 45);
      expect((body['p_days'] as List).single, {
        'days_per_week': 3,
        'day': 1,
        'was': null,
      });
      expect((body['p_lines'] as List).single['exercise_id'], 5);
    });

    test('Refusals in plain words', () async {
      Future<void> refused(String hint, String code, String words) async {
        final e = {'code': code, 'message': 'x', 'hint': hint, 'details': null};
        answers = {'admin_save_exercise': e, 'admin_delete_routine': e};
        final r = repo();
        await expectLater(
          code == 'P0001' && hint == 'has_days'
              ? r.deleteRoutine(1)
              : r.saveExercise(null, const ExerciseInput(name: 'T', rules: [])),
          throwsA(
            isA<AuthFailure>().having(
              (f) => f.message,
              'message',
              contains(words),
            ),
          ),
        );
      }

      await refused('changed', 'P0001', 'Someone else changed');
      await refused('in_bodyweight', 'P0001', 'bodyweight routine uses');
      await refused('', '23505', 'already an exercise with this name');
      await refused('has_days', 'P0001', 'Users have this routine');
    });
  });
}
