import 'package:fitassist/core/utils/dumbbell_plates.dart';
import 'package:fitassist/features/workout/domain/workout_session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_workout.dart';

/// Adjustable dumbbells (Allen, 2026-12-19): only plates count, not the
/// handle. One dumbbell = 2 × (plates on one end). Made-up TEST plates.
void main() {
  // Allen's example: 1.25, 1.5 and 2 kg plates, 4 pieces each.
  const allen = [Plate(1.25, 4), Plate(1.5, 4), Plate(2, 4)];

  group('Plate math', () {
    test('2 dumbbells: one of each size per end (4 ends)', () {
      expect(DumbbellPlates.weights(allen, 2), [2.5, 3, 4, 5.5, 6.5, 7, 9.5]);
      // Allen's example: 2 × (2 + 1.25) = 6.5 kg for ONE dumbbell.
      expect(DumbbellPlates.perEnd(allen, 2, 6.5), [2, 1.25]);
      expect(DumbbellPlates.endText([2, 1.25]), '2 kg + 1.25 kg');
    });

    test('1 dumbbell: up to two of each size per end (2 ends)', () {
      final w = DumbbellPlates.weights(allen, 1);
      expect(w.first, 2.5);
      expect(w.last, 19); // 2 × (2 + 2 + 1.5 + 1.5 + 1.25 + 1.25)
      expect(DumbbellPlates.perEnd(allen, 1, 8), [2, 2]);
    });

    test('Fewest plates wins (5 kg = one 2.5 kg plate per end)', () {
      const p = [Plate(2.5, 4), Plate(1.25, 8)];
      expect(DumbbellPlates.perEnd(p, 2, 5), [2.5]);
    });

    test('Too few pieces: nothing for 2 dumbbells', () {
      const p = [Plate(2, 2)];
      expect(DumbbellPlates.weights(p, 1), [4]);
      expect(DumbbellPlates.weights(p, 2), isEmpty);
      expect(DumbbellPlates.problem(p), contains('at least 4 plates'));
      expect(DumbbellPlates.problem(const []), 'Add the plates you own');
      expect(DumbbellPlates.problem(allen), isNull);
    });

    test('Labels', () {
      expect(DumbbellPlates.kg(6.5), '6.5');
      expect(DumbbellPlates.kg(5), '5');
      expect(
        DumbbellPlates.listText(allen),
        '2 kg × 4, 1.5 kg × 4, 1.25 kg × 4',
      );
      expect(
        DumbbellPlates.ownedText(
          adjustable: false,
          weights: [5, 10],
          plates: const [],
        ),
        '5, 10 kg',
      );
    });
  });

  group('Workout with adjustable dumbbells', () {
    WorkoutSession session() => WorkoutSession(
      routine: TestRoutines.intermediate1, // TEST Curl (2 dumbbells), Squat
      order: const [0, 1],
      startedAt: DateTime.utc(2026, 12, 19, 1),
      plates: const [Plate(2, 4), Plate(1.25, 4)],
    );

    test('Weights for this exercise; lightest first; plates saved', () {
      final s = session();
      expect(s.optionsFor(s.step.line), [2.5, 4, 6.5]);
      expect(s.kgFor(s.step), 2.5);
      s.setKg(6.5);
      expect(s.platesFor(s.step), [2, 1.25]);
      s.setKg(7); // not possible with these plates
      expect(s.kgFor(s.step), 6.5);
      s.next(DateTime.utc(2026, 12, 19, 1, 1));
      final saved = s.setsForSaving().single;
      expect(saved['dumbbell_kg'], 6.5);
      expect(saved['plates_per_end'], [2, 1.25]);
    });

    test('Kept on the phone and read back with the plates', () {
      final s = session()..setKg(4);
      final back = WorkoutSession.fromJson(s.toJson());
      expect(back.adjustable, isTrue);
      expect(back.platesFor(back.step), [2]);
    });

    test('Fixed dumbbells send no plates', () {
      final s = WorkoutSession(
        routine: TestRoutines.intermediate1,
        order: const [0, 1],
        startedAt: DateTime.utc(2026, 12, 19, 1),
        dumbbells: const [5, 10],
      );
      s.next(DateTime.utc(2026, 12, 19, 1, 1));
      expect(s.setsForSaving().single.containsKey('plates_per_end'), isFalse);
    });
  });
}
