import '../../../core/utils/ph_date.dart';
import '../../profile/domain/user_profile.dart';
import 'nutrition_models.dart';

/// Meals rules (SPEC section 5, Allen's answers 2026-12-19): amounts,
/// dates, periods and totals. No screen code here, so tests can check it.
abstract final class NutritionRules {
  /// Grams: 1 to 5,000 (the database allows at most 5,000), one decimal.
  static const minGrams = 1.0;
  static const maxGrams = 5000.0;

  /// Cups (rice A020 only): ¼ to 20, in ¼ steps.
  static const cupStep = 0.25;
  static const minCups = 0.25;
  static const maxCups = 20.0;

  /// Dish servings (step 2.7l): 0.5 to 10, in halves (same as the database).
  static const servingStep = 0.5;
  static const minServings = 0.5;
  static const maxServings = 10.0;

  /// What − and + change the grams by.
  static const gramsStep = 10.0;

  /// The size without its "1": "1 serving" = "serving", "½ cup" stays.
  static String unitName(String portion) =>
      portion.startsWith('1 ') ? portion.substring(2).trim() : portion;

  /// A number for the amount box: "1", "1.5", "0.25".
  static String numberText(double n) =>
      n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  static double? _count(String text) {
    final t = text.trim();
    return RegExp(r'^(\d+(\.\d{1,2})?|\.\d{1,2})$').hasMatch(t)
        ? double.parse(t)
        : null;
  }

  static const _countHelp = 'Enter how many, e.g. 1 or 1.5.';

  /// Why [text] is not a valid number of cups of rice (quarters), or null.
  static String? cupsError(String text) {
    final n = _count(text);
    if (n == null || n == 0) return _countHelp;
    return cupsOk(n) ? null : 'Use quarter cups, e.g. 0.25 or 1.5, up to 20.';
  }

  /// Why [text] is not a valid number of servings of a dish (halves), or null.
  static String? servingsError(String text) {
    final n = _count(text);
    if (n == null || n == 0) return _countHelp;
    return n >= minServings && n <= maxServings && n % servingStep == 0
        ? null
        : 'Use half servings, e.g. 0.5 or 1.5, up to 10.';
  }

  /// Why [text] is not a valid number of a size weighing [grams], or null.
  /// It is saved in grams, so only the total is limited.
  static String? countError(String text, double grams) {
    final n = _count(text);
    if (n == null || n == 0) return _countHelp;
    final total = portionGrams(n, grams);
    return total < minGrams || total > maxGrams
        ? 'The total must be 1 to 5,000 grams.'
        : null;
  }

  /// Grams of a tapped size, to one decimal like the grams box.
  static double portionGrams(double count, double grams) =>
      (count * grams * 10).round() / 10;

  /// "1 serving", "1½ servings", "½ serving".
  static String servingsText(double servings) {
    final whole = servings.floor();
    final half = servings - whole >= 0.25 ? '½' : '';
    final number = whole == 0 ? half : '$whole$half';
    return '$number ${servings <= 1 ? 'serving' : 'servings'}';
  }

  static const searchMinLetters = 2;
  static const searchMaxLetters = 60;

  /// Why [text] is not a valid number of grams, or null when it is fine.
  static String? gramsError(String text) {
    final t = text.trim();
    if (t.isEmpty) return 'Enter the grams you ate.';
    if (!RegExp(r'^\d+(\.\d)?$').hasMatch(t)) {
      return 'Use a number with at most one decimal, e.g. 150 or 82.5.';
    }
    final g = double.parse(t);
    if (g < minGrams || g > maxGrams) return 'Grams must be 1 to 5,000.';
    return null;
  }

  static double? parseGrams(String text) =>
      gramsError(text) == null ? double.parse(text.trim()) : null;

  /// True for ¼, ½, ¾, 1 … 20 cups.
  static bool cupsOk(double cups) =>
      cups >= minCups &&
      cups <= maxCups &&
      (cups / cupStep - (cups / cupStep).round()).abs() < 1e-9;

  /// Formula 8: grams = cups × cup grams.
  static double cupsToGrams(double cups, double cupGrams) => cups * cupGrams;

  /// "1 cup", "1½ cups", "¾ cup", "2¼ cups".
  static String cupsText(double cups) {
    final whole = cups.floor();
    final quarter = ((cups - whole) / cupStep).round();
    const parts = ['', '¼', '½', '¾'];
    final number = whole == 0
        ? parts[quarter]
        : '$whole${parts[quarter.clamp(0, 3)]}';
    return '$number ${cups <= 1 ? 'cup' : 'cups'}';
  }

  /// "150 g", "82.5 g".
  static String gramsText(double grams) {
    final r = (grams * 10).round() / 10;
    final s = r == r.roundToDouble()
        ? r.toStringAsFixed(0)
        : r.toStringAsFixed(1);
    return '${_thousands(s)} g';
  }

  /// How a log's amount is shown: "1 cup (155 g)" or "150 g".
  // ---- Time eaten (step 2.7e): minutes after midnight, Philippine time ----

  /// The Philippine clock time of [now], in minutes after midnight.
  static int minuteOf(DateTime now) {
    final manila = now.toUtc().add(PhDate.offset);
    return manila.hour * 60 + manila.minute;
  }

  /// "9:23 pm", "12:05 am".
  static String timeText(int minute) {
    final h = minute ~/ 60, m = minute % 60;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'am' : 'pm'}';
  }

  /// "21:23" for the database.
  static String timeToDb(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}';

  /// "21:23:00" from the database.
  static int timeFromDb(String s) {
    final p = s.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  /// A time later than now on today's date is not allowed.
  static bool timeIsLater(DateTime date, int minute, DateTime now) =>
      sameDay(date, PhDate.today(now)) && minute > minuteOf(now);

  static String amountText(double grams, double? cups) => cups == null
      ? gramsText(grams)
      : '${cupsText(cups)} (${gramsText(grams)})';

  static String _thousands(String s) {
    final dot = s.indexOf('.');
    final whole = dot < 0 ? s : s.substring(0, dot);
    final rest = dot < 0 ? '' : s.substring(dot);
    final b = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
      b.write(whole[i]);
    }
    return '$b$rest';
  }

  // ------------------------------------------------------------ dates

  /// A log date must be on or after [firstDay] (sign-up day) and not after
  /// [today].
  static bool dateOk(DateTime date, DateTime today, DateTime? firstDay) =>
      !date.isAfter(today) && (firstDay == null || !date.isBefore(firstDay));

  static DateTime dayOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Weeks run Sunday to Saturday in the app (SPEC section 4).
  static DateTime weekStart(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day - day.weekday % 7);

  /// First and last day of the [period] that holds [anchor].
  static (DateTime, DateTime) range(Period period, DateTime anchor) {
    switch (period) {
      case Period.day:
        final d = dayOnly(anchor);
        return (d, d);
      case Period.week:
        final s = weekStart(anchor);
        return (s, DateTime.utc(s.year, s.month, s.day + 6));
      case Period.month:
        return (
          DateTime.utc(anchor.year, anchor.month),
          DateTime.utc(anchor.year, anchor.month + 1, 0),
        );
    }
  }

  /// The same [period] [steps] earlier (negative) or later (positive).
  static DateTime move(Period period, DateTime anchor, int steps) {
    switch (period) {
      case Period.day:
        return DateTime.utc(anchor.year, anchor.month, anchor.day + steps);
      case Period.week:
        return DateTime.utc(anchor.year, anchor.month, anchor.day + 7 * steps);
      case Period.month:
        return DateTime.utc(anchor.year, anchor.month + steps);
    }
  }

  /// True when the period after the one holding [anchor] would start after
  /// [today] (the › arrow is then turned off).
  static bool isLatest(Period period, DateTime anchor, DateTime today) {
    final (_, to) = range(period, anchor);
    return !to.isBefore(today);
  }

  /// Every day from [from] to [to] with the totals of [logs].
  /// View Log's meal filter (Allen, 2026-12-19): only [meal]'s foods, with
  /// the day totals counted again from them. null = All. Logs with no meal
  /// (made before meals existed) show only under All.
  static PeriodData forMeal(PeriodData data, Meal? meal) {
    if (meal == null) return data;
    final logs = [
      for (final l in data.logs)
        if (l.meal == meal) l,
    ];
    return PeriodData(
      period: data.period,
      from: data.from,
      to: data.to,
      days: dayTotals(logs, data.from, data.to),
      logs: logs,
      targets: data.targets,
    );
  }

  static List<DayTotal> dayTotals(
    List<FoodLog> logs,
    DateTime from,
    DateTime to,
  ) {
    final days = <DayTotal>[];
    for (
      var d = from;
      !d.isAfter(to);
      d = DateTime.utc(d.year, d.month, d.day + 1)
    ) {
      var kcal = 0.0, p = 0.0, c = 0.0, f = 0.0;
      var n = 0;
      for (final l in logs) {
        if (!sameDay(l.date, d)) continue;
        kcal += l.totals.kcal;
        p += l.totals.proteinG;
        c += l.totals.carbsG;
        f += l.totals.fatG;
        n++;
      }
      days.add(
        DayTotal(
          date: d,
          kcal: kcal,
          proteinG: p,
          carbsG: c,
          fatG: f,
          count: n,
        ),
      );
    }
    return days;
  }

  static PeriodData periodData(
    Period period,
    DateTime anchor,
    List<FoodLog> logs, {
    Map<DateTime, DailyTarget> targets = const {},
  }) {
    final (from, to) = range(period, anchor);
    final inRange = [
      for (final l in logs)
        if (!l.date.isBefore(from) && !l.date.isAfter(to)) l,
    ];
    return PeriodData(
      period: period,
      from: from,
      to: to,
      days: dayTotals(inRange, from, to),
      logs: inRange,
      targets: targets,
    );
  }

  /// Share of a target, from 0 to 1 (over the target stays full).
  static double fill(double eaten, double? target) {
    if (target == null || target <= 0) return 0;
    return (eaten / target).clamp(0.0, 1.0);
  }
}
