import 'package:fitassist/features/workout/domain/exercise_info.dart';
import 'package:fitassist/features/workout/domain/exercise_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_workout.dart';

/// The Workout Library (tweak 3). All exercises here are made-up TEST data.
void main() {
  LibraryExercise ex(
    int id,
    String name,
    String? part, {
    String muscle = 'biceps',
    String equipment = 'bodyweight',
  }) => LibraryExercise(
    id: id,
    name: name,
    bodyPart: part,
    mainMuscle: part == null ? null : muscle,
    equipment: equipment,
    thumbnail: part == null ? null : 'images/$id.jpg',
  );

  final all = [
    ex(1, 'TEST Wrist Curl', 'lower arms', equipment: 'cable'),
    ex(2, 'TEST curl', 'upper arms', equipment: 'cable'),
    ex(3, 'TEST Push-up', 'chest', muscle: 'pectorals'),
    ex(4, 'TEST Calf Raise', 'lower legs', muscle: 'calves'),
    ex(5, 'TEST Barbell Squat', 'upper legs', equipment: 'barbell'),
    ex(6, 'TEST Run', 'cardio'),
    ex(7, 'TEST Plank', null),
    ex(8, 'TEST Arm Circle', 'upper arms'),
  ];

  List<int> ids(List<LibraryExercise> l) => [for (final e in l) e.id];

  group('Rules', () {
    final library = ExerciseLibrary(all);

    test('A to Z, capital letters do not matter', () {
      expect(ids(library.of(LibraryGroup.all)), [8, 5, 4, 2, 7, 3, 6, 1]);
    });

    test('Arms and Legs take upper and lower; no body part = only All', () {
      expect(ids(library.of(LibraryGroup.arms)), [8, 2, 1]);
      expect(ids(library.of(LibraryGroup.legs)), [5, 4]);
      expect(ids(library.of(LibraryGroup.cardio)), [6]);
      expect(ids(library.of(LibraryGroup.neck)), isEmpty);
      final grouped = {
        for (final g in LibraryGroup.values.skip(1)) ...ids(library.of(g)),
      };
      expect(grouped, isNot(contains(7)));
    });

    test('Search and equipment', () {
      List<int> find(String t, {String? equipment}) =>
          ids(library.of(LibraryGroup.all, search: t, equipment: equipment));
      expect(find('push up'), [3]);
      expect(find('PUSHUP'), [3]);
      expect(find('curl wrist'), [1]);
      expect(find('  '), hasLength(8));
      expect(find('nothing'), isEmpty);
      expect(find('curl', equipment: 'cable'), [2, 1]);
      expect(library.equipmentOf(LibraryGroup.arms), [
        ('cable', 2),
        ('bodyweight', 1),
      ]);
    });
  });

  group('Screens', () {
    Future<FakeWorkoutRepository> open(
      WidgetTester tester, {
      bool offline = false,
    }) async {
      final repo = FakeWorkoutRepository()
        ..library = all
        ..infos = const {
          2: ExerciseInfo(
            picture: 'videos/2.gif',
            credit: pictureCredit,
            steps: ['Bend your arm.'],
            mainMuscle: 'biceps',
          ),
        };
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        workout: repo,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('tab-workout'));
      repo.offline = offline;
      await tapKey(tester, const Key('view-library'));
      return repo;
    }

    testWidgets('Card -> groups -> list -> exercise card', (tester) async {
      final repo = await open(tester);
      expect(find.text('8 exercises'), findsOneWidget);
      for (final g in LibraryGroup.values) {
        expect(find.byKey(Key('group-${g.name}')), findsOneWidget);
      }
      await tapKey(tester, const Key('group-arms'));
      expect(find.text('3 exercises'), findsOneWidget);
      expect(find.text('Biceps • Cable'), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 200));
      expect(repo.asked, ['images/8.jpg', 'images/2.jpg', 'images/1.jpg']);
      expect(find.text(pictureCredit), findsNothing); // only on the card

      await tapKey(tester, const Key('exercise-2'));
      expect(find.text(pictureCredit), findsOneWidget);
      expect(find.text('EQUIPMENT'), findsOneWidget);
      expect(find.text('Cable'), findsOneWidget);
      expect(find.text('Bend your arm.'), findsOneWidget);
      expect(find.text('Biceps'), findsOneWidget);
      await tapKey(tester, const Key('how-to-close'));

      await tapKey(tester, const Key('library-equipment'));
      await tapKey(tester, const Key('equipment-bodyweight'));
      expect(find.text('1 exercise'), findsOneWidget);
      expect(find.byKey(const Key('exercise-8')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('library-search')), 'curl');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-empty')), findsOneWidget);
    });

    testWidgets('A new filter starts at the very top of the list', (
      tester,
    ) async {
      final repo = await open(tester);
      repo.library = [
        for (var i = 100; i < 300; i++)
          ex(
            i,
            // Some names take two lines.
            'TEST $i${i.isEven ? ' with a very long name that wraps' * 2 : ''}',
            'cardio',
            equipment: i < 150 ? 'cable' : 'bodyweight',
          ),
      ];
      await tapBack(tester);
      await tapKey(tester, const Key('view-library'));
      await tapKey(tester, const Key('group-all'));
      await tester.fling(
        find.byKey(const Key('exercise-102')),
        const Offset(0, -900),
        5000,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('exercise-100')), findsNothing);
      await tapKey(tester, const Key('library-equipment'));
      await tapKey(tester, const Key('equipment-cable'));
      final list = tester.widget<ListView>(find.byType(ListView).last);
      expect(list.controller!.offset, 0);
      expect(find.byKey(const Key('exercise-100')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('An exercise without picture, steps and body part', (
      tester,
    ) async {
      await open(tester);
      await tapKey(tester, const Key('group-all'));
      await tapKey(tester, const Key('exercise-7'));
      expect(find.byKey(const Key('how-to-none')), findsOneWidget);
      expect(find.text('FOCUS AREA'), findsNothing);
      expect(find.text(pictureCredit), findsNothing);
    });

    testWidgets('No internet: says so, Try Again works', (tester) async {
      final repo = await open(tester, offline: true);
      expect(find.byKey(const Key('library-error')), findsOneWidget);
      repo.offline = false;
      await tapKey(tester, const Key('library-again'));
      await tapKey(tester, const Key('group-arms'));
      repo.offline = true;
      await tapKey(tester, const Key('exercise-2'));
      expect(find.byKey(const Key('how-to-problem')), findsOneWidget);
      repo.offline = false;
      await tapKey(tester, const Key('how-to-again'));
      expect(find.text('Bend your arm.'), findsOneWidget);
    });
  });
}
