import 'dart:convert';

import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/onboarding/domain/body_math.dart';
import 'package:fitassist/features/onboarding/domain/onboarding_options.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sign_up_flow_test_helpers.dart';

void main() {
  group('BMI (SPEC 6b formula 1, WHO Asia-Pacific)', () {
    test('groups switch at 18.5, 23 and 25 (same as the database)', () {
      expect(BodyMath.bmiCategory(18.4), 'Underweight');
      expect(BodyMath.bmiCategory(18.5), 'Normal Weight');
      expect(BodyMath.bmiCategory(22.9), 'Normal Weight');
      expect(BodyMath.bmiCategory(23.0), 'Overweight');
      expect(BodyMath.bmiCategory(24.9), 'Overweight');
      expect(BodyMath.bmiCategory(25.0), 'Obese');
    });

    test('70 kg, 170 cm = 24.2 (the database check gives 24.2 too)', () {
      expect(BodyMath.bmi(70, 170), 24.2);
      expect(BodyMath.bmi(70, 170.2), 24.2);
    });

    test('rounds halves up like the database (24.25 -> 24.3)', () {
      expect(BodyMath.round1(24.25), 24.3);
      expect(BodyMath.round1(24.249), 24.2);
      // 1.65 m: 66.0 kg -> 24.2424... -> 24.2
      expect(BodyMath.bmi(66, 165), 24.2);
    });
  });

  group('Height', () {
    test('5 ft 7 in = 170.2 cm; 6 ft 0 in = 182.9 cm', () {
      expect(BodyMath.cmFromFeetInches(5, 7), 170.2);
      expect(BodyMath.cmFromFeetInches(6, 0), 182.9);
    });

    test('170 cm shows as 5 ft 7 in when switching boxes', () {
      expect(BodyMath.feetInchesFromCm(170), (5, 7));
    });

    test('allowed range matches the database: 100 to 250 cm', () {
      expect(BodyMath.heightOk(99.9), isFalse);
      expect(BodyMath.heightOk(100), isTrue);
      expect(BodyMath.heightOk(250), isTrue);
      expect(BodyMath.heightOk(250.1), isFalse);
      // 3 ft 4 in is the shortest, 8 ft 2 in the tallest in ft/in.
      expect(BodyMath.heightOk(BodyMath.cmFromFeetInches(3, 3)), isFalse);
      expect(BodyMath.heightOk(BodyMath.cmFromFeetInches(3, 4)), isTrue);
      expect(BodyMath.heightOk(BodyMath.cmFromFeetInches(8, 2)), isTrue);
      expect(BodyMath.heightOk(BodyMath.cmFromFeetInches(8, 3)), isFalse);
    });

    test('weight range matches the database: 25 to 300 kg', () {
      expect(BodyMath.weightOk(24.9), isFalse);
      expect(BodyMath.weightOk(25), isTrue);
      expect(BodyMath.weightOk(300), isTrue);
      expect(BodyMath.weightOk(300.1), isFalse);
    });
  });

  group('What each step still needs', () {
    final today = PhDate.day(2026, 12, 18);

    test('a fully answered sign-up has nothing missing', () {
      final d = fullDraft();
      for (var s = 2; s <= 6; s++) {
        expect(d.problemOn(s, today), isNull, reason: 'step $s');
      }
    });

    test('Step 2: under 18 is refused, turning 18 today is fine', () {
      final d = fullDraft()..birthdate = PhDate.day(2008, 12, 19);
      expect(d.problemOn(2, today), 'You must be 18 or older');
      d.birthdate = PhDate.day(2008, 12, 18);
      expect(d.problemOn(2, today), isNull);
    });

    test('Step 4: dumbbells without weights is not done', () {
      final d = fullDraft()..equipment = Equipments.dumbbells;
      expect(d.problemOn(4, today), contains('dumbbell'));
      d.dumbbells = [5];
      expect(d.problemOn(4, today), isNull);
    });

    test('Step 5: must pick pain areas or None, allergies or None', () {
      final d = fullDraft()
        ..noPain = false
        ..noAllergies = false;
      expect(d.problemOn(5, today), 'Pick your pain areas, or None');
      d.painAreas = {'knee'};
      expect(d.problemOn(5, today), 'Pick your allergies, or None');
      d.othersOn = true;
      expect(d.problemOn(5, today), contains('Type your other allergy'));
      d.otherAllergies = [OtherAllergy('Sesame')];
      expect(d.problemOn(5, today), isNull);
    });

    test('only 3 goals; Endurance is gone', () {
      expect(Goals.all.map((g) => g.label), [
        'General Fitness',
        'Muscle Gain',
        'Fat Loss',
      ]);
    });

    test('a saved draft drops a pain area that is no longer listed', () {
      final d = SignUpDraft()..painAreas = {'knee', 'lower_back'};
      expect(SignUpDraft.fromJson(d.toJson()).painAreas, {'knee'});
    });

    test('pain area and allergy codes match the database lists', () {
      expect(PainAreas.all.map((p) => p.value), [
        'chest',
        'back',
        'arms',
        'legs',
        'neck',
        'shoulder',
        'waist',
        'knee',
      ]);
      expect(Allergens.all.map((a) => a.value), [
        'seafood',
        'eggs',
        'dairy',
        'peanuts',
        'soy_gluten',
      ]);
    });
  });

  test('answers survive being stored on the phone and read back', () {
    final d = fullDraft(step: 5)
      ..heightUnit = 'ft'
      ..feetText = '5'
      ..inchesText = '7'
      ..equipment = Equipments.dumbbells
      ..dumbbells = [2, 7.5]
      ..noAllergies = false
      ..othersOn = true
      ..otherAllergies = [
        OtherAllergy('Sesame', [const FoodChoice(id: 9, name: 'Sesame oil')]),
      ];
    final back = SignUpDraft.fromJson(
      (jsonDecode(jsonEncode(d.toJson())) as Map).cast<String, dynamic>(),
    );
    expect(jsonEncode(back.toJson()), jsonEncode(d.toJson()));
    expect(back.heightCm, 170.2);
    expect(back.birthdate, PhDate.day(2001, 6, 15));
    expect(back.otherAllergies.single.foods.single.id, 9);
  });
}
