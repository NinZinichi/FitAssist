import 'dart:convert';

import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A fully answered sign-up (made-up TEST values), standing at [step].
SignUpDraft fullDraft({int step = 7, bool codeSent = false}) {
  final d = SignUpDraft()
    ..step = step
    ..codeSent = codeSent
    ..firstName = 'Juan'
    ..lastName = 'Dela Cruz'
    ..contact = '0917-123-4567'
    ..email = 'new@test.local'
    ..password = 'abcdeF1!'
    ..confirmPassword = 'abcdeF1!'
    ..sex = 'male'
    ..birthdate = PhDate.day(2001, 6, 15)
    ..heightCmText = '170'
    ..weightText = '70'
    ..activityFactor = 1.55
    ..fitnessLevel = 'beginner'
    ..equipment = 'bodyweight'
    ..daysPerWeek = 4
    ..noPain = true
    ..noAllergies = true
    ..goal = 'fat_loss';
  return d;
}

String draftJson(SignUpDraft d) => jsonEncode(d.toJson());

/// Opens the birthdate calendar, switches to typing, types [mmddyyyy].
Future<void> pickBirthdate(WidgetTester tester, String mmddyyyy) async {
  final box = find.byKey(const Key('birthdate'));
  await tester.ensureVisible(box);
  await tester.tap(box);
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await tester.pumpAndSettle();
  final field = find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(field, mmddyyyy);
  await tester.pump();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
