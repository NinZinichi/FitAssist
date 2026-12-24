import 'dart:convert';

import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/core/widgets/gradient_button.dart';
import 'package:fitassist/features/onboarding/presentation/widgets/choice_widgets.dart';
import 'package:fitassist/features/workout/data/supabase_workout_repository.dart';
import 'package:fitassist/features/workout/domain/exercise_info.dart';
import 'package:fitassist/features/workout/domain/workout_controller.dart';
import 'package:fitassist/features/workout/domain/workout_models.dart';
import 'package:fitassist/features/workout/domain/workout_rules.dart';
import 'package:fitassist/features/workout/domain/workout_session.dart';
import 'package:fitassist/features/workout/presentation/widgets/workout_cards.dart';
import 'package:fitassist/features/workout/data/workout_providers.dart';
import 'package:fitassist/features/workout/presentation/workout_session_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_workout.dart';

/// Step 2.6: Workouts (SPEC section 4, decisions 2026-12-18).
/// All routines and numbers here are made-up TEST data.
void main() {
  final wed = DateTime.utc(2026, 12, 16); // a Wednesday
  final sun = DateTime.utc(2026, 12, 13); // this week's Sunday

  WorkoutLog log(DateTime day, {int minutes = 30, double kcal = 105}) =>
      WorkoutLog(
        id: day.day,
        date: day,
        dayNumber: 1,
        level: 'beginner',
        equipment: 'bodyweight',
        startedAt: DateTime.utc(day.year, day.month, day.day, 1),
        completedAt: DateTime.utc(
          day.year,
          day.month,
          day.day,
          1,
        ).add(Duration(minutes: minutes)),
        weightKg: 70,
        met: 3,
        caloriesBurned: kcal,
      );

  WorkoutSession session({Routine routine = TestRoutines.beginner}) =>
      WorkoutSession(
        routine: routine,
        order: [for (var i = 0; i < routine.lines.length; i++) i],
        startedAt: wednesdayMorning(),
        dumbbells: const [5, 10],
      );

  group('Targets', () {
    test('Labels for ranges, per side and holds', () {
      expect(TestRoutines.squat.targetLabel, '8–10 reps');
      expect(TestRoutines.lunge.targetLabel, '12 reps each leg');
      expect(TestRoutines.plank.targetLabel, '30–45 s');
      expect(TestRoutines.squat.planLabel, '2 × 8–10 reps');
      expect(TestRoutines.beginner.sizeLabel, '3 exercises • 4 sets');
    });

    test('Pre-filled reps = top of the range (8–10 -> 10)', () {
      expect(TestRoutines.squat.prefill, 10);
      expect(TestRoutines.plank.prefill, 45);
    });
  });

  group('Program (Allen\'s table as Day 1-7; skipped workout days wait)', () {
    final mon = DateTime.utc(2026, 12, 14);
    final thu = DateTime.utc(2026, 12, 17);

    test('The week starts on Sunday (S M T W TH F S)', () {
      expect(WorkoutRules.weekStart(wed), sun);
      expect(WorkoutRules.weekStart(sun), sun);
      expect(WorkoutRules.weekStart(DateTime.utc(2026, 12, 19)), sun); // Sat
      expect(
        WorkoutRules.weekStart(DateTime.utc(2026, 12, 20)),
        DateTime.utc(2026, 12, 20),
      );
    });

    test(
      'Every row of the table has exactly "days per week" training days',
      () {
        for (final level in ['beginner', 'intermediate', 'advanced']) {
          for (var days = 3; days <= 7; days++) {
            final s = TestRoutines.schedule(level, days);
            expect(s.length, 7, reason: '$level $days');
            expect(
              s.values.whereType<int>().length,
              days,
              reason: '$level $days',
            );
          }
        }
        expect(TestRoutines.schedule('intermediate', 3).values.toList(), [
          1, null, 2, null, 1, null, null, //
        ]);
      },
    );

    test('Day 1 waits: ready with Routine 1 on any day', () {
      final p = WorkoutRules.plan(
        program: TestRoutines.beginnerProgram(),
        logs: const [],
        today: wed,
      );
      expect(p.state, PlanState.ready);
      expect(p.todayRoutine!.dayNumber, 1);
      expect(p.todayStep, 1);
      // Beginner 3 days: Day 2 rests on Thursday, Day 3 (R1) is Friday.
      expect(p.upcoming!.date, DateTime.utc(2026, 12, 18));
      expect(p.upcoming!.step, 3);
    });

    test('Day 2 is Routine 2 (intermediate 7 days)', () {
      final program = TestRoutines.dumbbellProgram(day: 2);
      expect(program.routineOn(thu, thu)!.dayNumber, 2);
      final p = WorkoutRules.plan(program: program, logs: const [], today: thu);
      expect(p.state, PlanState.ready);
      expect(p.todayRoutine!.title, 'TEST Legs Day');
    });

    test('Rest day: the days before the next workout day can happen', () {
      final fri = DateTime.utc(2026, 12, 18);
      final program = TestRoutines.beginnerProgram(day: 3, from: fri);
      final p = WorkoutRules.plan(program: program, logs: const [], today: thu);
      expect(p.state, PlanState.restDay);
      expect(p.todayRoutine, isNull);
      expect(p.upcoming!.date, fri);
      expect(p.upcoming!.step, 3);
      expect(p.next!.dayNumber, 1);
      // Next 7 days from Thursday: Day 2 rest, then Day 3 ... Day 1.
      expect(
        [
          for (final d in program.coming(thu))
            '${d.step}:${d.routine == null ? 'Rest' : 'R${d.routine!.dayNumber}'}',
        ],
        ['2:Rest', '3:R1', '4:Rest', '5:R1', '6:Rest', '7:Rest', '1:R1'],
      );
    });

    test('A skipped workout day waits (Day 3 due Monday, still Day 3 on '
        'Wednesday)', () {
      final program = TestRoutines.beginnerProgram(day: 3, from: mon);
      final p = WorkoutRules.plan(program: program, logs: const [], today: wed);
      expect(p.state, PlanState.ready);
      expect(p.todayStep, 3);
      expect(p.todayRoutine!.dayNumber, 1);
    });

    test('One workout per day: done today', () {
      final p = WorkoutRules.plan(
        program: TestRoutines.beginnerProgram(),
        logs: [log(wed)],
        today: wed,
      );
      expect(p.state, PlanState.doneToday);
      expect(p.doneThisWeek, 1);
    });

    test("Last week's workouts don't count (a new week starts at 0)", () {
      final p = WorkoutRules.plan(
        program: TestRoutines.beginnerProgram(),
        logs: [
          for (var i = 1; i <= 3; i++) log(sun.subtract(Duration(days: i))),
        ],
        today: mon,
      );
      expect(p.state, PlanState.ready);
      expect(p.doneThisWeek, 0);
    });

    test('7 days/week: never a rest day', () {
      final program = TestRoutines.beginnerProgram(days: 7);
      for (final d in program.coming(mon)) {
        expect(d.routine, isNotNull);
      }
    });

    test(
      'Saving moves the program on like the database (skips wait)',
      () async {
        final fri = DateTime.utc(2026, 12, 18);
        final repo = FakeWorkoutRepository();
        final r = TestRoutines.beginner;
        final set = [
          {'actual_value': 10},
        ];
        DateTime at(DateTime d) => DateTime.utc(d.year, d.month, d.day, 1);
        // Day 1 on Wednesday -> Day 2 rests Thursday -> Day 3 from Friday.
        await repo.saveWorkout(
          routineId: r.id,
          startedAt: at(wed),
          completedAt: at(wed).add(const Duration(minutes: 30)),
          sets: set,
        );
        expect(repo.program.programDay, 3);
        expect(repo.program.programDayFrom, fri);
        await expectLater(
          repo.saveWorkout(
            routineId: r.id,
            startedAt: at(thu),
            completedAt: at(thu).add(const Duration(minutes: 30)),
            sets: set,
          ),
          throwsA(isA<AuthFailure>()),
        );
        // Friday skipped; Day 3 done on Saturday 19 -> Day 5 from Monday 21.
        final sat = DateTime.utc(2026, 12, 19);
        final log3 = await repo.saveWorkout(
          routineId: r.id,
          startedAt: at(sat),
          completedAt: at(sat).add(const Duration(minutes: 30)),
          sets: set,
        );
        expect(log3.programDay, 3);
        expect(repo.program.programDay, 5);
        expect(repo.program.programDayFrom, DateTime.utc(2026, 12, 21));
      },
    );

    test('No schedule found -> no routine', () {
      const program = WorkoutProgram(
        onboardingCompleted: true,
        level: 'beginner',
        equipment: 'bodyweight',
        daysPerWeek: 3,
        routines: [TestRoutines.beginner],
      );
      expect(
        WorkoutRules.plan(program: program, logs: const [], today: wed).state,
        PlanState.noRoutine,
      );
    });

    test(
      'No profile answers -> needs profile; workout started -> in progress',
      () {
        expect(
          WorkoutRules.plan(
            program: const WorkoutProgram(onboardingCompleted: false),
            logs: const [],
            today: wed,
          ).state,
          PlanState.needsProfile,
        );
        expect(
          WorkoutRules.plan(
            program: TestRoutines.beginnerProgram(),
            logs: const [],
            today: wed,
            hasSession: true,
          ).state,
          PlanState.inProgress,
        );
      },
    );
  });

  group('Workout Overview (this week, real data)', () {
    test('Nothing done -> 0, 0, 0', () {
      final o = WorkoutRules.overview(const [], wed);
      expect([o.workouts, o.calories, o.minutes], [0, 0, 0]);
    });

    test('Sums this week only; minutes are real time', () {
      final o = WorkoutRules.overview([
        log(DateTime.utc(2026, 12, 14), minutes: 30, kcal: 105), // Monday
        log(wed, minutes: 240, kcal: 630), // 4 h open: kcal capped, time real
        log(DateTime.utc(2026, 12, 12), minutes: 50, kcal: 175), // last Sat
      ], wed);
      expect(o.workouts, 2);
      expect(o.calories, 735);
      expect(o.minutes, 270);
    });
  });

  group('Dumbbell pre-selected', () {
    test('Last time\'s weight when still owned, else the lightest', () {
      expect(WorkoutRules.defaultDumbbell([5, 10], 10), 10);
      expect(WorkoutRules.defaultDumbbell([5, 10], 7.5), 5);
      expect(WorkoutRules.defaultDumbbell([10, 5], null), 5);
      expect(WorkoutRules.defaultDumbbell([], 5), isNull);
    });

    test('Later sets keep the weight chosen on the set before', () {
      final s = WorkoutSession(
        routine: TestRoutines.intermediate1,
        order: const [0, 1],
        startedAt: wednesdayMorning(),
        dumbbells: const [5, 10],
        lastUsedKg: const {20: 10},
      );
      expect(s.kgFor(s.step), 10);
      s.setKg(5);
      s.setKg(7); // not owned: ignored
      s.next(wednesdayMorning());
      s.skipRest();
      expect(s.kgFor(s.step), 5);
      // A bodyweight exercise has no dumbbell.
      s.next(wednesdayMorning());
      s.skipRest();
      expect(s.kgFor(s.step), isNull);
    });
  });

  group('One set per screen', () {
    test('Steps follow the (reordered) exercise order and sets', () {
      final s = WorkoutSession(
        routine: TestRoutines.beginner,
        order: const [2, 0, 1],
        startedAt: wednesdayMorning(),
      );
      expect(
        [for (final st in s.steps) st.key],
        ['103:1', '101:1', '101:2', '102:1'],
      );
      expect(s.steps[1].order, 2);
    });

    test('Next -> 30 s rest; +10 s; the rest ends by itself', () {
      final t = wednesdayMorning();
      final s = session();
      expect(s.repsFor(s.step), 10);
      expect(s.next(t), isFalse);
      expect(s.phase, SessionPhase.rest);
      expect(s.restRemaining(t), 30);
      s.addRest();
      expect(s.restRemaining(t), 40);
      expect(s.restRemaining(t.add(const Duration(seconds: 15))), 25);
      expect(s.tick(t.add(const Duration(seconds: 39))), TickEvent.none);
      expect(s.tick(t.add(const Duration(seconds: 40))), TickEvent.restEnded);
      expect(s.phase, SessionPhase.set);
      expect(s.step.setNumber, 2);
    });

    test('Skip ends the rest at once', () {
      final s = session()..next(wednesdayMorning());
      s.skipRest();
      expect(s.phase, SessionPhase.set);
    });

    test('Reps: at least 1 (no skipping), at most 300', () {
      final s = session();
      s.setReps(0);
      expect(s.repsFor(s.step), 1);
      s.setReps(-5);
      expect(s.repsFor(s.step), 1);
      s.setReps(999);
      expect(s.repsFor(s.step), WorkoutRules.maxReps);
    });

    test('Previous set: change it, then Next skips the rest already done', () {
      final t = wednesdayMorning();
      final s = session()..setReps(8);
      s.next(t);
      s.skipRest();
      s.previous();
      expect(s.step.key, '101:1');
      expect(s.repsFor(s.step), 8);
      s.setReps(9);
      s.next(t);
      expect(s.phase, SessionPhase.rest); // set 2 not done yet -> rest
    });

    test('Previous then Next over a done set: no second rest', () {
      final t = wednesdayMorning();
      final s = session();
      s.next(t);
      s.skipRest();
      s.next(t); // set 2 done -> rest before the lunge
      s.skipRest();
      s.previous(); // back to set 2
      s.next(t); // lunge not done -> rest
      expect(s.phase, SessionPhase.rest);
      s.skipRest();
      s.previous();
      s.previous(); // back to set 1
      s.next(t); // set 2 already done -> straight to it
      expect(s.phase, SessionPhase.set);
      expect(s.step.key, '101:2');
    });

    test('Hold: Next only after holding; Stop saves the seconds held', () {
      final t = wednesdayMorning();
      final s = WorkoutSession(
        routine: TestRoutines.beginner,
        order: const [2, 0, 1],
        startedAt: t,
      );
      expect(s.canGoNext, isFalse);
      s.startHold(t);
      expect(s.holdRemaining(t), 45);
      expect(s.canGoNext, isFalse);
      s.stopHold(t.add(const Duration(seconds: 32)));
      expect(s.heldFor(s.step), 32);
      expect(s.canGoNext, isTrue);
      s.clearHold();
      expect(s.heldFor(s.step), isNull);
    });

    test('Hold: at 0 the full time is saved; Stop at once saves 1 s', () {
      final t = wednesdayMorning();
      final s = WorkoutSession(
        routine: TestRoutines.beginner,
        order: const [2, 0, 1],
        startedAt: t,
      );
      s.startHold(t);
      expect(s.tick(t.add(const Duration(seconds: 45))), TickEvent.holdEnded);
      expect(s.heldFor(s.step), 45);
      s.startHold(t);
      s.stopHold(t);
      expect(s.heldFor(s.step), 1);
    });

    test(
      'Last set -> Workout Complete; sets saved in this session\'s order',
      () {
        final t = wednesdayMorning();
        final s = WorkoutSession(
          routine: TestRoutines.beginner,
          order: const [1, 0, 2],
          startedAt: t,
        );
        s.next(t); // lunge 12
        s.skipRest();
        s.setReps(9);
        s.next(t); // squat set 1: 9
        s.skipRest();
        s.next(t); // squat set 2: 10
        s.skipRest();
        s.startHold(t);
        s.stopHold(t.add(const Duration(seconds: 20)));
        final end = t.add(const Duration(minutes: 20));
        expect(s.next(end), isTrue);
        expect(s.completedAt, end);
        expect(s.setsForSaving(), [
          {
            'position': 1,
            'set_number': 1,
            'routine_exercise_id': 102,
            'actual_value': 12,
            'dumbbell_kg': null,
          },
          {
            'position': 2,
            'set_number': 1,
            'routine_exercise_id': 101,
            'actual_value': 9,
            'dumbbell_kg': null,
          },
          {
            'position': 2,
            'set_number': 2,
            'routine_exercise_id': 101,
            'actual_value': 10,
            'dumbbell_kg': null,
          },
          {
            'position': 3,
            'set_number': 1,
            'routine_exercise_id': 103,
            'actual_value': 20,
            'dumbbell_kg': null,
          },
        ]);
      },
    );

    test('Kept on the phone: the same workout comes back after a restart', () {
      final t = wednesdayMorning();
      final s = WorkoutSession(
        routine: TestRoutines.intermediate1,
        order: const [1, 0],
        startedAt: t,
        dumbbells: const [5, 10],
        lastUsedKg: const {20: 10},
      );
      s.setReps(7);
      s.next(t);
      s.addRest();
      final back = WorkoutSession.fromJson(
        (jsonDecode(jsonEncode(s.toJson())) as Map).cast<String, Object?>(),
      );
      expect(back.stepIndex, s.stepIndex);
      expect(back.phase, SessionPhase.rest);
      expect(back.restEndsAt, s.restEndsAt);
      expect(back.values, {'101:1': 7});
      expect(back.done, {'101:1'});
      expect(back.order, [1, 0]);
      expect(back.lastUsedKg, {20: 10});
      expect(back.startedAt, t);
      expect(back.routine.lines.first.name, 'TEST Curl');
    });
  });

  group('Timers stand still while the how-to card is open', () {
    test('Rest: the same seconds left after a minute of reading', () {
      final s = session();
      final t0 = wednesdayMorning();
      s.next(t0);
      final open = t0.add(const Duration(seconds: 12));
      s.pause(open);
      final close = open.add(const Duration(minutes: 1));
      expect(s.restRemaining(close), 18);
      expect(s.tick(close), TickEvent.none);
      // Also when the app was closed in between.
      final again = WorkoutSession.fromJson(
        (jsonDecode(jsonEncode(s.toJson())) as Map).cast<String, Object?>(),
      )..resume(close);
      expect(again.restRemaining(close), 18);
      expect(
        again.tick(close.add(const Duration(seconds: 17))),
        TickEvent.none,
      );
      expect(
        again.tick(close.add(const Duration(seconds: 18))),
        TickEvent.restEnded,
      );
      // The workout's own start does not move.
      expect(again.startedAt, s.startedAt);
    });

    test('Hold: goes on from the same second', () {
      final s = WorkoutSession(
        routine: TestRoutines.beginner,
        order: const [2, 0, 1],
        startedAt: wednesdayMorning(),
      );
      final t0 = wednesdayMorning();
      s.startHold(t0);
      final open = t0.add(const Duration(seconds: 20));
      s.pause(open);
      final close = open.add(const Duration(minutes: 5));
      s.resume(close);
      expect(s.holdRemaining(close), 25);
      s.stopHold(close);
      expect(s.values.values.single, 20);
    });
  });

  group('Controller', () {
    late FakeClock clock;
    late FakeWorkoutRepository repo;
    late MemoryWorkoutStore store;
    late FakeWorkoutDevice device;
    late FakeAuthRepository auth;

    WorkoutController make() => WorkoutController(
      repo: repo,
      auth: auth,
      store: store,
      device: device,
      now: clock.call,
    );

    setUp(() {
      clock = FakeClock(wednesdayMorning());
      repo = FakeWorkoutRepository();
      store = MemoryWorkoutStore();
      device = FakeWorkoutDevice();
      auth = FakeAuthRepository()..signedIn = true;
    });

    test('Rings once when the rest ends; not after a long time away', () async {
      final c = make();
      await c.refresh();
      await c.start(TestRoutines.beginner, const [0, 1, 2]);
      await c.update((s) => s.next(clock.now));
      clock.advance(const Duration(seconds: 30));
      await c.tick();
      expect(device.rings, 1);
      await c.tick();
      expect(device.rings, 1);
      await c.update((s) => s.next(clock.now));
      clock.advance(const Duration(minutes: 10)); // phone in a pocket
      await c.tick();
      expect(c.session!.phase, SessionPhase.set);
      expect(device.rings, 1);
    });

    test('A started workout survives closing the app', () async {
      final c = make();
      await c.refresh();
      await c.start(TestRoutines.beginner, const [2, 0, 1]);
      final again = make();
      await again.refresh();
      expect(again.session, isNotNull);
      expect(again.session!.order, [2, 0, 1]);
      expect(again.plan.state, PlanState.inProgress);
    });

    test(
      'Finish saves with the database rules; the phone copy is removed',
      () async {
        final c = make();
        await c.refresh();
        await c.start(TestRoutines.beginner, const [0, 1, 2]);
        final t0 = clock.now;
        await c.update((s) {
          while (!s.isLastStep) {
            s.next(t0);
            s.skipRest();
          }
          s.startHold(t0);
          s.stopHold(t0.add(const Duration(seconds: 30)));
        });
        clock.advance(const Duration(minutes: 24));
        await c.update((s) => s.next(clock.now));
        final saved = await c.finish();
        // Formula 7: 3.0 × 70 kg × 0.4 h = 84 kcal.
        expect(saved.caloriesBurned, closeTo(84, 0.0001));
        expect(saved.date, wed);
        expect(c.session, isNull);
        expect(store.data, isEmpty);
        expect(c.plan.state, PlanState.doneToday);
        expect(repo.savedSets[saved.id]!.length, 4);
      },
    );

    test(
      'Start: an admin changed the routine just now, nothing starts',
      () async {
        final c = make();
        await c.refresh();
        const squat = TestRoutines.squat;
        final edited = Routine(
          id: TestRoutines.beginner.id,
          level: 'beginner',
          equipment: 'bodyweight',
          dayNumber: 1,
          restSeconds: 60,
          lines: const [squat],
        );
        final old = repo.program;
        WorkoutProgram withRoutine(Routine r) => WorkoutProgram(
          onboardingCompleted: true,
          level: old.level,
          equipment: old.equipment,
          daysPerWeek: old.daysPerWeek,
          schedule: old.schedule,
          programDay: old.programDay,
          routines: [r],
        );
        // Changed before Start was tapped.
        repo.program = withRoutine(edited);
        expect(await c.start(TestRoutines.beginner, const [0, 1, 2]), isFalse);
        expect(repo.starts, 0);
        expect(c.session, isNull);
        expect(c.plan.todayRoutine!.lines, hasLength(1));
        // Changed in the very moment of starting.
        repo.changedAtStart = withRoutine(TestRoutines.beginner);
        expect(await c.start(edited, const [0]), isFalse);
        expect(c.session, isNull);
        // Now it is up to date. The rest is the routine's own.
        repo.changedAtStart = withRoutine(edited);
        repo.program = withRoutine(edited);
        expect(await c.start(edited, const [0]), isTrue);
        await c.update((s) => s.next(clock.now));
        expect(
          c.session!.restEndsAt,
          clock.now.add(const Duration(seconds: 60)),
        );
      },
    );

    test('A failed save keeps the workout to try again', () async {
      repo.program = TestRoutines.dumbbellProgram(day: 2);
      final c = make();
      await c.refresh();
      await c.start(TestRoutines.intermediate2, const [0]);
      repo.offline = true;
      await c.update((s) => s.next(clock.now));
      await expectLater(c.finish(), throwsA(anything));
      expect(c.session, isNotNull);
      expect(store.data, isNotEmpty);
    });

    test('Quit: nothing saved, phone copy removed', () async {
      final c = make();
      await c.refresh();
      await c.start(TestRoutines.beginner, const [0, 1, 2]);
      await c.quit();
      expect(c.session, isNull);
      expect(store.data, isEmpty);
      expect(repo.saves, 0);
    });

    test('Another account signing in forgets everything', () async {
      final c = make();
      await c.refresh();
      await c.start(TestRoutines.beginner, const [0, 1, 2]);
      await auth.signOut();
      expect(c.program, isNull);
      expect(c.session, isNull);
    });
  });

  group('Server refusals in plain words', () {
    test('One per day, rest day, wrong day, program changed', () {
      expect(
        WorkoutMessages.fromServer('23505', 'duplicate key'),
        WorkoutMessages.doneToday,
      );
      expect(
        WorkoutMessages.fromServer('23514', 'This is a rest day'),
        WorkoutMessages.restDay,
      );
      expect(
        WorkoutMessages.fromServer(
          '23514',
          'This is not the routine for this day',
        ),
        WorkoutMessages.notToday,
      );
      expect(
        WorkoutMessages.fromServer(
          '23514',
          'This routine is not in your program',
        ),
        WorkoutMessages.notNext,
      );
    });
  });

  // ------------------------------------------------------------------
  // Screens
  // ------------------------------------------------------------------

  Future<void> pumpShort(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Taps without waiting for everything to stop moving (timers run on
  /// the workout screens).
  Future<void> tapNow(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await pumpShort(tester);
  }

  String textOf(WidgetTester tester, Key key) {
    final w = tester.widget(find.byKey(key));
    if (w is Text) return w.data ?? '';
    return (tester.widget(
      find.descendant(of: find.byKey(key), matching: find.byType(Text)).first,
    ) as Text).data!;
  }

  group('Tab bar', () {
    testWidgets('Five tabs; unfinished ones say when they come', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(tester, auth: auth);
      for (final t in ['home', 'workout', 'meals', 'coach', 'reports']) {
        expect(find.byKey(Key('tab-$t')), findsOneWidget);
      }
      await tapKey(tester, const Key('tab-meals'));
      expect(find.byKey(const Key('meals-screen')), findsOneWidget);
      expect(find.text('Coming in step 2.7'), findsNothing);
      await tapKey(tester, const Key('tab-coach'));
      expect(find.byKey(const Key('coach-screen')), findsOneWidget);
      await tapKey(tester, const Key('tab-reports'));
      expect(find.byKey(const Key('reports-screen')), findsOneWidget);
      await tapKey(tester, const Key('tab-workout'));
      expect(find.byKey(const Key('workout-tab')), findsOneWidget);
      // Back on another tab goes to Home.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Hey, Juan!'), findsOneWidget);
    });
  });

  group('Home workout cards', () {
    testWidgets("Today's plan shows the real next routine; overview 0s", (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(
        tester,
        auth: auth,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      expect(textOf(tester, const Key('plan-title')), 'Day 1');
      expect(textOf(tester, const Key('plan-meta')), '3 exercises • 4 sets');
      expect(find.byKey(const Key('start-workout')), findsOneWidget);
      expect(textOf(tester, const Key('overview-workouts')), '0');
      expect(textOf(tester, const Key('overview-kcal')), '0');
      expect(textOf(tester, const Key('overview-minutes')), '0');
      for (final label in ['Workouts', 'Calories Burned', 'Mins']) {
        expect(find.text(label), findsOneWidget);
      }
      // No made-up minutes or calories before the workout.
      expect(
        find.descendant(
          of: find.byKey(const Key('today-plan-card')),
          matching: find.textContaining('Calories Burned'),
        ),
        findsNothing,
      );
    });

    testWidgets(
      'Rest day in the program (beginner 3 days, Day 4 on Thursday)',
      (tester) async {
        // Day 1 Monday, Day 3 Wednesday done: Day 4 rests Thursday, Day 5
        // (Routine 1) from Friday.
        final repo = FakeWorkoutRepository(
          program: TestRoutines.beginnerProgram(
            day: 5,
            from: DateTime.utc(2026, 12, 18),
          ),
        );
        final auth = FakeAuthRepository()..signedIn = true;
        // Monday and Wednesday done this week.
        repo.addLog(DateTime.utc(2026, 12, 14), minutes: 20);
        repo.addLog(DateTime.utc(2026, 12, 16), minutes: 40);
        await startApp(
          tester,
          auth: auth,
          workout: repo,
          workoutClock: FakeClock(thursdayMorning()),
        );
        expect(textOf(tester, const Key('plan-title')), 'Rest day');
        expect(textOf(tester, const Key('plan-meta')), 'Next: Tomorrow, Day 3');
        expect(find.byKey(const Key('start-workout')), findsNothing);
        expect(textOf(tester, const Key('overview-workouts')), '2');
        expect(textOf(tester, const Key('overview-minutes')), '60');
        // 3.0 × 70 × (1/3 h) + 3.0 × 70 × (2/3 h) = 70 + 140 = 210 kcal
        expect(textOf(tester, const Key('overview-kcal')), '210');
        // This Week strip: Sunday first, S M T W TH F S, dates and check
        // marks only; no R1 / Rest labels (Allen, 2026-12-19).
        await tapKey(tester, const Key('tab-workout'));
        // No "N of N this week" pill (Allen, 2026-12-19).
        expect(find.byKey(const Key('week-count')), findsNothing);
        expect(find.textContaining('this week'), findsNothing);
        final strip = find.byKey(const Key('this-week'));
        expect(
          find.descendant(of: strip, matching: find.textContaining('R1')),
          findsNothing,
        );
        expect(
          find.descendant(of: strip, matching: find.text('Rest')),
          findsNothing,
        );
        expect(
          find.descendant(of: strip, matching: find.byIcon(Icons.check)),
          findsNWidgets(2), // Monday and Wednesday
        );
        expect(find.byKey(const Key('week-day-13')), findsOneWidget); // Sunday
        expect(
          find.descendant(
            of: find.byKey(const Key('week-day-17')),
            matching: find.text('TH'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('week-day-20')), findsNothing);
        expect(textOf(tester, const Key('program-when')), 'Next: Tomorrow');
        // My Program (Allen's mockup): DAY 1-3 cards, gray rest strips.
        // Day 1 and Day 2 are done; Day 3 is up next (tomorrow), so every
        // card can only be viewed today.
        await tapKey(tester, const Key('view-program'));
        for (final s in [2, 4, 6, 7]) {
          expect(find.byKey(Key('program-rest-$s')), findsOneWidget);
        }
        expect(find.byKey(const Key('program-done')), findsNWidgets(2));
        expect(find.byKey(const Key('program-up-next')), findsOneWidget);
        expect(textOf(tester, const Key('program-when-3')), 'Tomorrow');
        expect(find.textContaining('Start'), findsNothing);
        expect(find.byKey(const Key('program-view-3')), findsOneWidget);
        await tapKey(tester, const Key('program-view-3'));
        expect(find.text('Day 3'), findsOneWidget);
        expect(find.byKey(const Key('preview-start')), findsNothing);
        expect(
          textOf(tester, const Key('preview-why')),
          startsWith('You can look at this day.'),
        );
      },
    );

    testWidgets('Safety filter: what was changed and left out, and why', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final line = RoutineLine.fromJson({
        ...TestRoutines.squat.toJson(),
        'name': 'TEST Bridge',
        'replaces': 'TEST Squat',
        'pain_areas': ['Knee', 'Back'],
      });
      final repo = FakeWorkoutRepository(
        program: WorkoutProgram(
          onboardingCompleted: true,
          level: 'beginner',
          equipment: 'bodyweight',
          daysPerWeek: 3,
          schedule: TestRoutines.schedule('beginner', 3),
          programDay: 1,
          routines: [
            Routine(
              id: 11,
              level: 'beginner',
              equipment: 'bodyweight',
              dayNumber: 1,
              restSeconds: 45,
              lines: [line],
            ),
          ],
        ),
      );
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('tab-workout'));
      await tapKey(tester, const Key('view-program'));
      await tapKey(tester, const Key('program-start-1'));
      expect(find.text('45 s rest'), findsOneWidget);
      expect(find.text('Changed for your knee and back pain'), findsOneWidget);
      await tapNow(tester, const Key('preview-start'));
      await pumpShort(tester);
      expect(find.byKey(const Key('changed-note')), findsOneWidget);
    });

    testWidgets('Only today\'s routine can be started (Day 2 = Routine 2)', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository(
        program: TestRoutines.dumbbellProgram(day: 2),
      );
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(thursdayMorning()),
      );
      expect(textOf(tester, const Key('plan-title')), 'Day 2');
      await tapKey(tester, const Key('tab-workout'));
      await tapKey(tester, const Key('view-program'));
      // Day 1 done, Day 2 up next with Start, later days View only.
      expect(find.byKey(const Key('program-done')), findsOneWidget);
      expect(find.byKey(const Key('program-start-2')), findsOneWidget);
      expect(find.byKey(const Key('program-view-3')), findsOneWidget);
      expect(find.byKey(const Key('program-start-3')), findsNothing);
      // Day 3 is Routine 1, but it is not up yet: no Start.
      await tapKey(tester, const Key('program-view-3'));
      expect(find.text('Day 3'), findsOneWidget);
      expect(find.byKey(const Key('preview-start')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('program-start-2'));
      expect(find.text('Day 2'), findsOneWidget);
      final start = tester.widget<GradientButton>(
        find.byKey(const Key('preview-start')),
      );
      expect(start.onPressed, isNotNull);
    });
  });

  group('Doing a workout', () {
    testWidgets(
      'Start -> sets, rest timer, hold -> Workout Complete -> Home updated',
      (tester) async {
        final auth = FakeAuthRepository()..signedIn = true;
        final clock = FakeClock(wednesdayMorning());
        final repo = FakeWorkoutRepository();
        final device = FakeWorkoutDevice();
        await startApp(
          tester,
          auth: auth,
          workout: repo,
          device: device,
          workoutClock: clock,
        );
        await tapKey(tester, const Key('start-workout'));
        expect(find.text('TEST Squat'), findsOneWidget);
        expect(find.text('2 × 8–10 reps • Legs'), findsOneWidget);
        await tapKey(tester, const Key('preview-start'));

        // Set 1 of the squat, pre-filled with the top of the range.
        expect(device.awake, isTrue);
        expect(textOf(tester, const Key('exercise-name')), 'TEST Squat');
        expect(textOf(tester, const Key('set-label')), 'Set 1 of 2  •  Legs');
        expect(textOf(tester, const Key('reps-value')), '10');
        expect(find.byKey(const Key('previous-set')), findsNothing);
        await tapNow(tester, const Key('reps-minus'));
        expect(textOf(tester, const Key('reps-value')), '9');
        await tapNow(tester, const Key('next-set'));

        // 30 s rest with +10 s and Skip.
        expect(find.byKey(const Key('rest-view')), findsOneWidget);
        expect(textOf(tester, const Key('countdown')), '30');
        expect(textOf(tester, const Key('up-next')), 'TEST Squat');
        await tapNow(tester, const Key('rest-plus'));
        expect(textOf(tester, const Key('countdown')), '40');
        await tapNow(tester, const Key('rest-skip'));
        expect(textOf(tester, const Key('set-label')), 'Set 2 of 2  •  Legs');
        await tapNow(tester, const Key('next-set'));

        // The rest ends by itself and rings.
        clock.advance(const Duration(seconds: 30));
        await pumpShort(tester);
        expect(device.rings, 1);
        expect(textOf(tester, const Key('exercise-name')), 'TEST Lunge');
        expect(find.text('reps each leg'), findsOneWidget);
        await tapNow(tester, const Key('next-set'));
        await tapNow(tester, const Key('rest-skip'));

        // The plank: a countdown from 45 s; Next only after holding.
        expect(textOf(tester, const Key('exercise-name')), 'TEST Plank');
        expect(find.text('Finish Workout'), findsOneWidget);
        await tapNow(tester, const Key('hold-start'));
        clock.advance(const Duration(seconds: 20));
        await pumpShort(tester);
        expect(textOf(tester, const Key('countdown')), '25');
        await tapNow(tester, const Key('hold-stop'));
        expect(find.text('Held 20 s ✓'), findsOneWidget);

        // 24 minutes in all: 3.0 × 70 kg × 0.4 h = 84 kcal (formula 7).
        clock.now = wednesdayMorning().add(const Duration(minutes: 24));
        await tapNow(tester, const Key('next-set'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('workout-complete')), findsOneWidget);
        expect(textOf(tester, const Key('complete-kcal')), '84');
        expect(find.text('24 min'), findsOneWidget);
        final sets = repo.savedSets.values.single;
        expect([for (final s in sets) s['actual_value']], [9, 10, 12, 20]);

        await tapKey(tester, const Key('complete-done'));
        expect(device.awake, isFalse);
        expect(textOf(tester, const Key('plan-title')), 'Workout done today ✓');
        expect(
          textOf(tester, const Key('plan-subtitle')),
          '24 min • 84 kcal burned',
        );
        expect(textOf(tester, const Key('overview-workouts')), '1');
        expect(textOf(tester, const Key('overview-kcal')), '84');
        expect(textOf(tester, const Key('overview-minutes')), '24');
      },
    );

    testWidgets('Previous set goes back to change a number', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(
        tester,
        auth: auth,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('start-workout'));
      await tapKey(tester, const Key('preview-start'));
      await tapNow(tester, const Key('next-set'));
      await tapNow(tester, const Key('rest-skip'));
      await tapNow(tester, const Key('previous-set'));
      expect(textOf(tester, const Key('set-label')), 'Set 1 of 2  •  Legs');
      await tapNow(tester, const Key('reps-plus'));
      expect(textOf(tester, const Key('reps-value')), '11');
      await tapNow(tester, const Key('next-set'));
      // Set 2 had not been done: rest first.
      expect(find.byKey(const Key('rest-view')), findsOneWidget);
    });

    testWidgets('End workout asks first; nothing is saved', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository();
      final store = MemoryWorkoutStore();
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutStore: store,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('start-workout'));
      await tapKey(tester, const Key('preview-start'));
      expect(store.data, isNotEmpty);
      await tapKey(tester, const Key('end-workout'));
      expect(find.text('End workout?'), findsOneWidget);
      await tapKey(tester, const Key('keep-going'));
      expect(find.byKey(const Key('set-view')), findsOneWidget);
      // The phone's Back key asks too.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('End workout?'), findsOneWidget);
      await tapKey(tester, const Key('confirm-end'));
      expect(find.byKey(const Key('start-workout')), findsOneWidget);
      expect(store.data, isEmpty);
      expect(repo.saves, 0);
    });

    testWidgets('Closing the app mid-workout: Continue on the same set', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final store = MemoryWorkoutStore();
      final clock = FakeClock(wednesdayMorning());
      await startApp(
        tester,
        auth: auth,
        workoutStore: store,
        workoutClock: clock,
      );
      await tapKey(tester, const Key('start-workout'));
      await tapKey(tester, const Key('preview-start'));
      await tapNow(tester, const Key('next-set'));
      await tapNow(tester, const Key('rest-skip'));

      // The app is closed and opened again.
      await tester.pumpWidget(const SizedBox());
      await startApp(
        tester,
        auth: auth,
        workoutStore: store,
        workoutClock: clock,
      );
      expect(textOf(tester, const Key('plan-title')), 'Day 1');
      expect(
        textOf(tester, const Key('plan-meta')),
        'Exercise 1 of 3 • Set 2 of 2',
      );
      await tapKey(tester, const Key('continue-workout'));
      expect(textOf(tester, const Key('set-label')), 'Set 2 of 2  •  Legs');
    });

    const squatInfo = ExerciseInfo(
      picture: 'gif/squat.gif',
      thumbnail: 'images/squat.jpg',
      credit: pictureCredit,
      steps: ['Stand up straight.', 'Bend your knees.'],
      mainMuscle: 'glutes',
      otherMuscles: ['hamstrings'],
    );

    testWidgets('Picture on the set screen; ? opens the card, timers wait', (
      tester,
    ) async {
      final clock = FakeClock(wednesdayMorning());
      final repo = FakeWorkoutRepository()..infos = const {1: squatInfo};
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        workout: repo,
        workoutClock: clock,
      );
      await tapKey(tester, const Key('start-workout'));
      // The routine list: a still picture, no ?; a tap opens the card.
      expect(find.byIcon(Icons.help), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(repo.asked, ['images/squat.jpg']);
      await tapKey(tester, const Key('open-how-to-102')); // nothing to show
      expect(find.byKey(const Key('how-to-card')), findsNothing);
      await tapNow(tester, const Key('open-how-to-101'));
      await tester.pumpAndSettle();
      expect(textOf(tester, const Key('how-to-name')), 'TEST Squat');
      expect(find.text('Bend your knees.'), findsOneWidget);
      await tapNow(tester, const Key('how-to-close'));
      await tester.pumpAndSettle();
      repo.asked.clear(); // from here: what the workout itself loads
      await tapKey(tester, const Key('preview-start'));

      expect(find.byKey(const Key('exercise-picture')), findsOneWidget);
      expect(find.text(pictureCredit), findsNothing); // only on the card
      await tapNow(tester, const Key('next-set'));
      clock.advance(const Duration(seconds: 12));
      await pumpShort(tester);
      expect(textOf(tester, const Key('countdown')), '18');

      // On the rest timer.
      await tapNow(tester, const Key('how-to-101'));
      await tester.pumpAndSettle();
      expect(textOf(tester, const Key('how-to-name')), 'TEST Squat');
      expect(find.text(pictureCredit), findsOneWidget);
      expect(textOf(tester, const Key('how-to-target')), '8–10 reps');
      expect(find.text('Bend your knees.'), findsOneWidget);
      expect(find.text('Glutes'), findsOneWidget);
      expect(find.text('Hamstrings'), findsOneWidget);
      clock.advance(const Duration(minutes: 1));
      await pumpShort(tester);
      await tapNow(tester, const Key('how-to-close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('how-to-card')), findsNothing);
      expect(textOf(tester, const Key('countdown')), '18');

      // Swiping down closes it too.
      await tapNow(tester, const Key('how-to-101'));
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const Key('how-to-name')),
        const Offset(0, 500),
        2000,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('how-to-card')), findsNothing);
      clock.advance(const Duration(seconds: 18));
      await pumpShort(tester);
      expect(textOf(tester, const Key('set-label')), 'Set 2 of 2  •  Legs');
      // One picture for the whole workout, not one per set.
      expect(repo.asked, ['gif/squat.gif']);

      // The lunge has nothing: no box and no ?.
      await tapNow(tester, const Key('next-set'));
      await tapNow(tester, const Key('rest-skip'));
      expect(textOf(tester, const Key('exercise-name')), 'TEST Lunge');
      expect(find.byKey(const Key('exercise-picture')), findsNothing);
      expect(find.byIcon(Icons.help), findsNothing);
    });

    testWidgets('No internet: the steps still open, the picture can be tried '
        'again', (tester) async {
      final repo = FakeWorkoutRepository()..infos = const {1: squatInfo};
      final auth = FakeAuthRepository()..signedIn = true;
      final store = MemoryWorkoutStore();
      // A workout in progress, and the app is opened again without internet.
      final before = WorkoutController(
        repo: repo,
        auth: auth,
        store: store,
        device: FakeWorkoutDevice(),
        now: wednesdayMorning,
      );
      await before.refresh();
      await before.start(TestRoutines.beginner, const [0, 1, 2]);
      repo.offline = true;
      final c = WorkoutController(
        repo: repo,
        auth: auth,
        store: store,
        device: FakeWorkoutDevice(),
        now: wednesdayMorning,
      );
      await c.refresh();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workoutControllerProvider.overrideWithValue(c)],
          child: const MaterialApp(home: WorkoutSessionScreen()),
        ),
      );
      await pumpShort(tester);
      expect(
        textOf(tester, const Key('picture-note')),
        'Picture needs internet.\nTap to try again.',
      );
      await tapNow(tester, const Key('how-to-101'));
      await pumpShort(tester);
      expect(find.text('Stand up straight.'), findsOneWidget);
      await tapNow(tester, const Key('how-to-close'));
      await pumpShort(tester);
      repo.offline = false;
      await tapNow(tester, const Key('picture-again'));
      expect(find.byKey(const Key('exercise-picture')), findsOneWidget);
      await tapNow(tester, const Key('next-set'));
      expect(find.byKey(const Key('rest-view')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('No internet when saving: Try Again works', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository(
        program: TestRoutines.dumbbellProgram(day: 2),
      );
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(thursdayMorning()), // Routine 2: one set,
      );
      await tapKey(tester, const Key('start-workout'));
      await tapKey(tester, const Key('preview-start'));
      repo.offline = true;
      await tapNow(tester, const Key('next-set'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-error')), findsOneWidget);
      repo.offline = false;
      await tapKey(tester, const Key('save-retry'));
      expect(find.byKey(const Key('workout-complete')), findsOneWidget);
      expect(repo.saves, 1);
    });

    testWidgets('Dumbbells: own weights only, last time\'s pre-selected', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository(
        program: TestRoutines.dumbbellProgram(),
      )..lastKg[20] = 10;
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      expect(textOf(tester, const Key('plan-title')), 'Day 1');
      expect(textOf(tester, const Key('plan-subtitle')), 'TEST Arms Day');
      await tapKey(tester, const Key('start-workout'));
      // The routine list says how many dumbbells (Allen, 2026-12-19).
      expect(find.textContaining('• 2 dumbbells'), findsOneWidget);
      await tapKey(tester, const Key('preview-start'));
      expect(find.byKey(const Key('kg-5')), findsOneWidget);
      expect(find.byKey(const Key('kg-10')), findsOneWidget);
      expect(find.byKey(const Key('kg-7.5')), findsNothing);
      bool selected(String kg) =>
          tester.widget<PillChoice>(find.byKey(Key('kg-$kg'))).selected;
      expect(selected('10'), isTrue);
      expect(textOf(tester, const Key('dumbbell-line')), '2 dumbbells · 10 kg');
      // Change the weight mid-exercise: the line follows.
      await tapNow(tester, const Key('kg-5'));
      expect(selected('5'), isTrue);
      expect(textOf(tester, const Key('dumbbell-line')), '2 dumbbells · 5 kg');
    });

    testWidgets('Adjustable dumbbells: − / + through the plate weights', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository(
        program: TestRoutines.dumbbellProgram(
          plates: const [Plate(2, 4), Plate(1.25, 4)],
        ),
      );
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('start-workout'));
      await tapKey(tester, const Key('preview-start'));
      // TEST Curl uses 2 dumbbells: 4 ends, one plate of each size per end.
      expect(
        textOf(tester, const Key('dumbbell-line')),
        '2 dumbbells · 2.5 kg',
      );
      expect(textOf(tester, const Key('plates-line')), 'Each end: 1.25 kg');
      expect(find.byKey(const Key('kg-5')), findsNothing); // no fixed pills
      await tapNow(tester, const Key('kg-up'));
      expect(textOf(tester, const Key('kg-value')), '4 kg');
      expect(textOf(tester, const Key('plates-line')), 'Each end: 2 kg');
      await tapNow(tester, const Key('kg-up'));
      expect(
        textOf(tester, const Key('dumbbell-line')),
        '2 dumbbells · 6.5 kg',
      );
      expect(
        textOf(tester, const Key('plates-line')),
        'Each end: 2 kg + 1.25 kg',
      );
      // 6.5 kg is the heaviest: + does nothing now.
      await tapNow(tester, const Key('kg-up'));
      expect(textOf(tester, const Key('kg-value')), '6.5 kg');
      await tapNow(tester, const Key('kg-down'));
      expect(textOf(tester, const Key('kg-value')), '4 kg');
    });

    test('Dumbbell labels: count + weight per dumbbell, no "each"', () {
      expect(dumbbellText(2, 5), '2 dumbbells · 5 kg');
      expect(dumbbellText(1, 7.5), '1 dumbbell · 7.5 kg');
      expect(dumbbellText(null, 5), '5 kg');
      expect(dumbbellCountText(1), '1 dumbbell');
    });
  });

  group('Workout tab and calendar', () {
    testWidgets('This week strip, calendar with check marks, details', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final repo = FakeWorkoutRepository();
      final monday = DateTime.utc(2026, 12, 14);
      final logged = repo.addLog(monday, minutes: 30);
      repo.savedSets[logged.id] = [
        {
          'position': 1,
          'set_number': 1,
          'routine_exercise_id': 101,
          'actual_value': 10,
          'dumbbell_kg': null,
        },
        {
          'position': 1,
          'set_number': 2,
          'routine_exercise_id': 101,
          'actual_value': 9,
          'dumbbell_kg': null,
        },
      ];
      await startApp(
        tester,
        auth: auth,
        workout: repo,
        workoutClock: FakeClock(wednesdayMorning()),
      );
      await tapKey(tester, const Key('tab-workout'));
      expect(find.byKey(const Key('week-count')), findsNothing);
      expect(textOf(tester, const Key('program-next')), 'Day 1');
      expect(
        find.descendant(
          of: find.byKey(const Key('week-day-14')),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('week-day-15')),
          matching: find.byIcon(Icons.check),
        ),
        findsNothing,
      );

      // A checked day still opens that workout (Allen, 2026-12-19).
      await tapKey(tester, const Key('week-day-14'));
      expect(find.byKey(const Key('workout-details')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-details')), findsNothing);
      // Anywhere else on the card (here an empty day) opens the calendar.
      await tapKey(tester, const Key('week-day-15'));
      expect(textOf(tester, const Key('month-title')), 'December 2026');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // The calendar icon still works too.
      await tapKey(tester, const Key('open-calendar'));
      expect(textOf(tester, const Key('month-title')), 'December 2026');
      expect(
        textOf(tester, const Key('month-count')),
        '1 workout completed this month',
      );
      await tapKey(tester, const Key('cal-day-14'));
      expect(find.byKey(const Key('workout-details')), findsOneWidget);
      // "Day 1", not "Routine 1" (Allen, 2026-12-19).
      expect(find.text('Day 1'), findsOneWidget);
      expect(find.text('Routine 1'), findsNothing);
      expect(find.text('TEST Squat'), findsOneWidget);
      expect(find.text('10, 9 reps'), findsOneWidget);
      expect(find.text('105 kcal'), findsOneWidget);
      // No delete (Allen, 2026-12-18).
      expect(find.textContaining('Delete'), findsNothing);
    });

    testWidgets('Fitness profile not filled in: asks for it first', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(
        tester,
        auth: auth,
        workout: FakeWorkoutRepository(
          program: const WorkoutProgram(onboardingCompleted: false),
        ),
      );
      await tapKey(tester, const Key('tab-workout'));
      expect(find.byKey(const Key('workout-needs-profile')), findsOneWidget);
    });
  });
}
