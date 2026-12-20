import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';
import 'package:fitassist/features/nutrition/data/nutrition_providers.dart';
import 'package:fitassist/features/reports/data/report_providers.dart';
import 'package:fitassist/features/reports/domain/report_data.dart';
import 'package:fitassist/features/reports/domain/report_pdf.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_nutrition.dart';
import 'fake_profile.dart';
import 'fake_workout.dart';

/// Wednesday 2026-12-16 in the Philippines; the week is Sun 13 – Sat 19.
/// Sign-up day: Dec 1. All data below is made-up TEST data.
final _signUp = PhDate.day(2026, 12, 1);
final _mon = PhDate.day(2026, 12, 14);
final _tue = PhDate.day(2026, 12, 15);
final _wed = PhDate.day(2026, 12, 16);
final _lastWeek = PhDate.day(2026, 12, 10);

/// Mon 14: workout 30 min (3.0 × 70 kg × 0.5 h = 105 kcal) and fried
/// chicken 200 g (520 kcal, P 50, C 12, F 30). Tue 15: 1 serving of TEST
/// soup (160 kcal, P 12, C 10, F 8). Wed 16: workout 20 min (70 kcal), no
/// food. Thu 10 (last week): banana 100 g, workout 10 min.
void _seedWeek(FakeNutritionRepository food, FakeWorkoutRepository w) {
  food.seed(TestFoods.chicken, _mon, grams: 200);
  food.seedDish(TestDishes.soup, _tue);
  food.seed(TestFoods.banana, _lastWeek, grams: 100);
  food.targets[_mon] = const DailyTarget(
    calories: 2046,
    proteinG: 112,
    fatG: 57,
    carbsG: 272,
    goal: 'fat_loss',
  );
  w.addLog(_mon, minutes: 30);
  w.addLog(_wed, minutes: 20);
  w.addLog(_lastWeek, minutes: 10);
}

class _FakePdfOutput implements PdfOutput {
  final shared = <String>[];
  final printed = <String>[];

  @override
  Widget preview(Uint8List bytes) =>
      Text('preview ${bytes.length}', key: const Key('fake-pdf-preview'));

  @override
  Future<void> share(Uint8List bytes, String fileName) async =>
      shared.add(fileName);

  @override
  Future<void> printPdf(Uint8List bytes, String fileName) async =>
      printed.add(fileName);
}

/// Opens the Reports tab with the TEST data.
Future<(FakeNutritionRepository, FakeWorkoutRepository, _FakePdfOutput)> _open(
  WidgetTester tester, {
  bool seed = true,
}) async {
  final clock = FakeClock(wednesdayMorning());
  final food = FakeNutritionRepository(now: clock.call, firstDay: _signUp);
  final workouts = FakeWorkoutRepository();
  if (seed) _seedWeek(food, workouts);
  final out = _FakePdfOutput();
  final auth = FakeAuthRepository()..signedIn = true;
  await startApp(
    tester,
    auth: auth,
    workoutClock: clock,
    nutrition: food,
    workout: workouts,
    profile: FakeProfileRepository(auth: auth),
    extraOverrides: [pdfOutputProvider.overrideWithValue(out)],
  );
  await tapKey(tester, const Key('tab-reports'));
  return (food, workouts, out);
}

String _text(WidgetTester tester, Finder f) {
  final texts = tester
      .widgetList<Text>(find.descendant(of: f, matching: find.byType(Text)))
      .map((t) => t.data ?? '');
  return texts.join(' | ');
}

void main() {
  group('Report math', () {
    test('Totals, averages over logged days only, dishes count, newest '
        'first', () {
      final food = FakeNutritionRepository(firstDay: _signUp);
      final w = FakeWorkoutRepository();
      _seedWeek(food, w);
      final r = ReportRules.build(
        from: PhDate.day(2026, 12, 13),
        to: _wed,
        workouts: w.logs,
        foodLogs: food.logs,
        targets: food.targets,
      );
      expect(r.workoutCount, 2);
      expect(r.kcalBurned, closeTo(175, 0.001));
      expect(r.minutes, 50);
      expect(r.workouts.first.date, _wed, reason: 'newest first');
      expect(r.days.length, 4, reason: 'Sun 13 to Wed 16');
      expect(r.days.first.date, _wed);
      expect(r.loggedDays, 2);
      expect(r.intakeKcal, closeTo(680, 0.001));
      // Two logged days: 680 / 2, not / 4.
      expect(r.avgKcal, closeTo(340, 0.001));
      expect(r.avgProteinG, closeTo(31, 0.001));
      expect(r.avgCarbsG, closeTo(11, 0.001));
      expect(r.avgFatG, closeTo(19, 0.001));
      expect(r.targetOn(_mon)!.calories, 2046);
      expect(r.targetOn(_tue), isNull);
    });

    test('Nothing logged: no averages, nothing to count', () {
      final r = ReportRules.build(
        from: _mon,
        to: _wed,
        workouts: const [],
        foodLogs: const [],
      );
      expect(r.hasWorkouts, isFalse);
      expect(r.hasFood, isFalse);
      expect(r.avgKcal, 0);
    });

    test('Periods are cut to the sign-up day and today', () {
      expect(
        ReportRules.clip(
          PhDate.day(2026, 11, 29),
          PhDate.day(2026, 12, 5),
          _wed,
          _signUp,
        ),
        (_signUp, PhDate.day(2026, 12, 5)),
      );
      expect(
        ReportRules.clip(
          PhDate.day(2026, 12, 13),
          PhDate.day(2026, 12, 19),
          _wed,
          _signUp,
        ),
        (PhDate.day(2026, 12, 13), _wed),
      );
      expect(
        ReportRules.clip(
          PhDate.day(2026, 11, 1),
          PhDate.day(2026, 11, 30),
          _wed,
          _signUp,
        ),
        isNull,
      );
      expect(ReportRules.lastDays(7, _wed), (PhDate.day(2026, 12, 10), _wed));
      expect(ReportRules.lastDays(30, _wed), (PhDate.day(2026, 11, 17), _wed));
    });

    test('Loader: 30 days start at the sign-up day', () async {
      final food = FakeNutritionRepository(firstDay: _signUp);
      final w = FakeWorkoutRepository();
      _seedWeek(food, w);
      final (from, to) = ReportRules.lastDays(30, _wed);
      final r = await ReportLoader(
        food: food,
        workouts: w,
      ).load(from: from, to: to, today: _wed, firstDay: null);
      expect(r.from, _signUp);
      expect(r.days.length, 16);
      expect(r.workoutCount, 3);
      expect(r.loggedDays, 3);
    });
  });

  group('PDF', () {
    String pdfText(Uint8List bytes) => latin1.decode(bytes);

    test('Header, BMI, age, allergies, workouts with Total, daily table, '
        'footer', () async {
      final food = FakeNutritionRepository(firstDay: _signUp);
      final w = FakeWorkoutRepository();
      _seedWeek(food, w);
      final (from, to) = ReportRules.lastDays(7, _wed);
      final data = await ReportLoader(
        food: food,
        workouts: w,
      ).load(from: from, to: to, today: _wed, firstDay: _signUp);
      final p = FakeProfileRepository.juan(allergens: {'eggs', 'dairy'});
      final bytes = await ReportPdf.build(
        data: data,
        profile: p,
        days: 7,
        now: wednesdayMorning(),
        compress: false,
      );
      final s = pdfText(bytes);
      expect(s.startsWith('%PDF'), isTrue);
      for (final words in [
        'FitAssist',
        'Dec 16, 2026, 10:00 AM', // Philippine time of wednesdayMorning
        'Generated for Juan Dela Cruz',
        'Page 1 of 1',
        '24.2 Overweight',
        'Eggs, Dairy',
        'Total',
        'No food logged',
        '2,046',
        'Dec 10 - Dec 16, 2026',
      ]) {
        for (final word in words.split(' ')) {
          expect(s.contains('($word'), isTrue, reason: word);
        }
      }
      final age = p.ageOn(_wed)!;
      expect(s.contains('($age)'), isTrue);
      // Newest first: Wed 16 comes before Mon 14 in the workouts table.
      expect(s.indexOf('(Wed,'), lessThan(s.indexOf('(Mon,')));
    });

    test('Nothing logged: "-" and gray lines, no tables', () async {
      final data = ReportRules.build(
        from: PhDate.day(2026, 12, 10),
        to: _wed,
        workouts: const [],
        foodLogs: const [],
      );
      final bytes = await ReportPdf.build(
        data: data,
        profile: FakeProfileRepository.juan(),
        days: 7,
        now: wednesdayMorning(),
        compress: false,
      );
      final s = pdfText(bytes);
      expect(s.contains('(No'), isTrue);
      expect(s.contains('(workouts'), isTrue);
      expect(
        s.contains('(kcal burned)'),
        isFalse,
        reason: 'no workout table header',
      );
      expect(s.contains('(Target'), isFalse, reason: 'no nutrition table');
      expect(s.contains('(None)'), isTrue, reason: 'no allergies');
      expect(
        ReportPdf.fileName(7, _wed),
        'FitAssist_Report_7days_2026-12-16.pdf',
      );
    });

    test('30 days with many workouts goes to a second page', () async {
      final food = FakeNutritionRepository(firstDay: PhDate.day(2026, 11, 1));
      final w = FakeWorkoutRepository();
      for (var i = 0; i < 30; i++) {
        final d = PhDate.day(2026, 11, 17 + i);
        w.addLog(d, minutes: 20);
        food.seed(TestFoods.rice, d, cups: 1);
      }
      final data = ReportRules.build(
        from: PhDate.day(2026, 11, 17),
        to: _wed,
        workouts: w.logs,
        foodLogs: food.logs,
      );
      final bytes = await ReportPdf.build(
        data: data,
        profile: FakeProfileRepository.juan(),
        days: 30,
        now: wednesdayMorning(),
        compress: false,
      );
      final s = pdfText(bytes);
      final pages = RegExp(r'/Type\s*/Page(?!s)').allMatches(s).length;
      expect(pages, greaterThan(1), reason: '30 workouts + 30 days');
      // Every page has its footer number ("Page N of N").
      expect('(Page'.allMatches(s).length, pages);
    });
  });

  group('Reports tab', () {
    testWidgets('Week: cards, breakdown newest first with Total, average '
        'macros', (tester) async {
      await _open(tester);
      expect(find.byKey(const Key('reports-screen')), findsOneWidget);
      expect(find.text('Coming in step 2.8'), findsNothing);
      expect(find.text('Juan Dela Cruz • Fat Loss'), findsOneWidget);
      expect(find.textContaining('This week'), findsOneWidget);
      expect(
        _text(tester, find.byKey(const Key('report-workouts'))),
        'Workouts | 2 workouts | 175 kcal burned · 50 min',
      );
      expect(
        _text(tester, find.byKey(const Key('report-intake'))),
        'Food Intake | 680 kcal | Avg 340 kcal / day',
      );
      final rows = find.descendant(
        of: find.byKey(const Key('report-breakdown')),
        matching: find.textContaining('Dec'),
      );
      expect(tester.widget<Text>(rows.first).data, startsWith('Wed, Dec 16'));
      expect(tester.widget<Text>(rows.last).data, startsWith('Mon, Dec 14'));
      expect(find.text('70 kcal · 20 min'), findsOneWidget);
      expect(find.text('105 kcal · 30 min'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('report-breakdown-total')))
            .data,
        '175 kcal · 50 min',
      );
      expect(find.text('Average Daily Macros'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('report-macro-protein'))).data,
        '31 g / day',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('report-macro-carbs'))).data,
        '11 g / day',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('report-macro-fat'))).data,
        '19 g / day',
      );
      expect(find.byKey(const Key('report-avg-note')), findsOneWidget);
      // › is off on the current week.
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('report-next')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('Month: only the 3 newest workouts, then View All Workouts', (
      tester,
    ) async {
      final (_, workouts, _) = await _open(tester);
      // 3 or fewer: no button (this week has 2).
      expect(find.byKey(const Key('report-view-all-workouts')), findsNothing);
      // Two more TEST workouts: Dec 2 and Dec 4, 30 min each (105 kcal).
      workouts.addLog(PhDate.day(2026, 12, 2), minutes: 30);
      workouts.addLog(PhDate.day(2026, 12, 4), minutes: 30);
      await tapKey(tester, const Key('report-month'));
      Finder rows() => find.descendant(
        of: find.byKey(const Key('report-breakdown')),
        matching: find.textContaining('Dec'),
      );
      expect(rows(), findsNWidgets(3));
      expect(tester.widget<Text>(rows().first).data, startsWith('Wed, Dec 16'));
      expect(tester.widget<Text>(rows().last).data, startsWith('Thu, Dec 10'));
      expect(
        tester.widget<Text>(find.byKey(const Key('report-workouts-more'))).data,
        '2 more workouts. Tap View All Workouts to see all.',
      );
      // Total still counts all 5: 105 + 70 + 35 + 105 + 105.
      expect(
        tester
            .widget<Text>(find.byKey(const Key('report-breakdown-total')))
            .data,
        '420 kcal · 120 min',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('report-view-all-workouts')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('reports-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('report-view-all-workouts'));
      expect(find.byKey(const Key('report-workouts-screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('report-workouts-period')))
            .data,
        'December 2026 · 5 workouts',
      );
      expect(rows(), findsNWidgets(5));
      expect(tester.widget<Text>(rows().last).data, startsWith('Wed, Dec 2'));
      expect(find.byKey(const Key('report-view-all-workouts')), findsNothing);
      expect(find.text('420 kcal · 120 min'), findsOneWidget);
      // A row still opens its details.
      await tester.tap(rows().last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-details')), findsOneWidget);
    });

    testWidgets('A workout row opens its details', (tester) async {
      await _open(tester);
      await tapText(tester, '70 kcal · 20 min');
      expect(find.byKey(const Key('workout-details')), findsOneWidget);
    });

    testWidgets('Day: no average line; arrows stop at today and sign-up', (
      tester,
    ) async {
      await _open(tester);
      await tapKey(tester, const Key('report-day'));
      expect(
        _text(tester, find.byKey(const Key('report-intake'))),
        'Food Intake | –',
      );
      expect(find.text('No food logged in this day.'), findsOneWidget);
      expect(
        _text(tester, find.byKey(const Key('report-workouts'))),
        'Workouts | 1 workout | 70 kcal burned · 20 min',
      );
      // Back to Monday: food, no "/ day".
      await tapKey(tester, const Key('report-back'));
      await tapKey(tester, const Key('report-back'));
      expect(find.text('Macros'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('report-macro-protein'))).data,
        '50 g',
      );
      expect(
        _text(tester, find.byKey(const Key('report-intake'))),
        'Food Intake | 520 kcal',
      );
      // Month: back stops at December (sign-up Dec 1).
      await tapKey(tester, const Key('report-month'));
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('report-back')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('report-next')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('Nothing logged: "–" and gray lines, no cards', (tester) async {
      await _open(tester, seed: false);
      expect(
        _text(tester, find.byKey(const Key('report-workouts'))),
        'Workouts | – | – kcal burned · – min',
      );
      expect(
        _text(tester, find.byKey(const Key('report-intake'))),
        'Food Intake | – | Avg – kcal / day',
      );
      expect(find.text('No workouts this week.'), findsOneWidget);
      expect(find.text('No food logged this week.'), findsOneWidget);
      expect(find.byKey(const Key('report-breakdown')), findsNothing);
      expect(find.byKey(const Key('report-macros')), findsNothing);
      await tapKey(tester, const Key('report-month'));
      expect(find.text('No workouts this month.'), findsOneWidget);
      expect(find.text('No food logged this month.'), findsOneWidget);
    });

    testWidgets('Export: pick 7 days, preview, Share and Print', (
      tester,
    ) async {
      final (_, _, out) = await _open(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('report-export')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('reports-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('report-export'));
      expect(find.byKey(const Key('report-pdf-7')), findsOneWidget);
      expect(find.byKey(const Key('report-pdf-30')), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('report-pdf-7')));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fake-pdf-preview')), findsOneWidget);
      expect(
        find.text('FitAssist_Report_7days_2026-12-16.pdf'),
        findsOneWidget,
      );
      await tapKey(tester, const Key('report-pdf-share'));
      await tapKey(tester, const Key('report-pdf-print'));
      expect(out.shared, ['FitAssist_Report_7days_2026-12-16.pdf']);
      expect(out.printed, ['FitAssist_Report_7days_2026-12-16.pdf']);
    });

    testWidgets('Loads again after a food log is deleted', (tester) async {
      final (food, _, _) = await _open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('reports-screen'))),
      );
      final chicken = food.logs.firstWhere((l) => l.date == _mon);
      await container.read(nutritionControllerProvider).delete(chicken);
      await tester.pumpAndSettle();
      expect(
        _text(tester, find.byKey(const Key('report-intake'))),
        'Food Intake | 160 kcal | Avg 160 kcal / day',
      );
    });
  });
}
