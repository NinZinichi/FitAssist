import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/ph_date.dart';
import '../../onboarding/domain/body_math.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../profile/domain/user_profile.dart';
import '../../workout/domain/workout_models.dart';
import 'report_data.dart';

/// The PDF report (SPEC section 7, Allen 2026-12-20): header "FitAssist" +
/// date and time made; name, age, BMI and allergies; the summary; every
/// workout with a Total row; a daily nutrition table (no single foods)
/// with each day's saved target; footer "Generated for [Full Name]" and
/// page numbers. Newest dates first. Font: Helvetica, the PDF's own
/// built-in font (Allen chose it; looks like Arial). It has no "–" or
/// "•", so the text uses "-" and "·".
abstract final class ReportPdf {
  static final _n = NumberFormat('#,##0');
  static String _whole(double v) => _n.format(v.round());

  /// "-" where there is nothing to count (Allen, 2026-12-20), never 0.
  static const none = '-';

  /// FitAssist_Report_7days_2026-12-20.pdf
  static String fileName(int days, DateTime to) =>
      'FitAssist_Report_${days}days_${PhDate.toDb(to)}.pdf';

  /// "Dec 14 - Dec 20, 2026"
  static String rangeText(DateTime from, DateTime to) {
    final end = DateFormat('MMM d, y').format(to);
    if (from == to) return end;
    final start = from.year == to.year
        ? DateFormat('MMM d').format(from)
        : DateFormat('MMM d, y').format(from);
    return '$start - $end';
  }

  /// "Dec 20, 2026, 9:41 PM" in Philippine time.
  static String madeText(DateTime now) =>
      DateFormat("MMM d, y, h:mm a").format(now.toUtc().add(PhDate.offset));

  static String _allergies(UserProfile p) {
    final names = [
      for (final c in Allergens.all)
        if (p.allergens.contains(c.value)) c.label,
      for (final o in p.otherAllergies) o.name,
    ];
    return names.isEmpty ? 'None' : names.join(', ');
  }

  static String _workoutName(WorkoutLog l) {
    final title = l.routineTitle;
    return title == null || title.isEmpty
        ? l.dayLabel
        : '${l.dayLabel} · $title';
  }

  static Future<Uint8List> build({
    required ReportData data,
    required UserProfile? profile,
    required int days,
    required DateTime now,

    /// Tests turn it off to read the text.
    bool compress = true,
  }) {
    final today = PhDate.today(now);
    final name = profile?.fullName.trim() ?? '';
    final age = profile?.ageOn(today);
    final bmi = profile?.bmi;
    final made = madeText(now);
    final muted = PdfColor.fromInt(0xFF666666);
    final line = PdfColor.fromInt(0xFFCCCCCC);
    final shade = PdfColor.fromInt(0xFFF0F0F0);

    final doc = pw.Document(
      compress: compress,
      title: 'FitAssist Report',
      author: 'FitAssist',
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
    );

    pw.Widget heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
      ),
    );

    pw.Widget emptyLine(String text) =>
        pw.Text(text, style: pw.TextStyle(fontSize: 10, color: muted));

    pw.Widget table({
      required List<String> head,
      required List<List<String>> rows,
      Map<int, pw.TableColumnWidth>? widths,
      Set<int> boldRows = const {},
      Set<int> mutedRows = const {},
    }) {
      pw.Widget cell(String t, {bool bold = false, bool grey = false}) =>
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            child: pw.Text(
              t,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: bold ? pw.FontWeight.bold : null,
                color: grey ? muted : null,
              ),
            ),
          );
      return pw.Table(
        border: pw.TableBorder(
          horizontalInside: pw.BorderSide(color: line, width: 0.5),
          bottom: pw.BorderSide(color: line, width: 0.5),
        ),
        columnWidths: widths,
        children: [
          if (head.isNotEmpty)
            pw.TableRow(
              decoration: pw.BoxDecoration(color: shade),
              repeat: true,
              children: [for (final h in head) cell(h, bold: true)],
            ),
          for (var i = 0; i < rows.length; i++)
            pw.TableRow(
              children: [
                for (final c in rows[i])
                  cell(
                    c,
                    bold: boldRows.contains(i),
                    grey: mutedRows.contains(i),
                  ),
              ],
            ),
        ],
      );
    }

    pw.Widget infoRow(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 70,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontSize: 10, color: muted),
            ),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );

    final w = data.hasWorkouts;
    final f = data.hasFood;
    final period = 'these $days days';

    final summary = [
      ['Workouts', w ? '${data.workoutCount}' : none],
      ['kcal burned', w ? _whole(data.kcalBurned) : none],
      ['Minutes', w ? '${data.minutes}' : none],
      ['Food intake (total)', f ? '${_whole(data.intakeKcal)} kcal' : none],
      [
        'Average per day',
        f
            ? '${_whole(data.avgKcal)} kcal (over ${data.loggedDays} '
                  'logged ${data.loggedDays == 1 ? 'day' : 'days'})'
            : none,
      ],
      ['Average protein', f ? '${_whole(data.avgProteinG)} g / day' : none],
      ['Average carbs', f ? '${_whole(data.avgCarbsG)} g / day' : none],
      ['Average fat', f ? '${_whole(data.avgFatG)} g / day' : none],
    ];

    final workoutRows = [
      for (final l in data.workouts)
        [
          DateFormat('EEE, MMM d, y').format(l.date),
          _workoutName(l),
          '${l.duration.inMinutes}',
          _whole(l.caloriesBurned),
        ],
      ['Total', '', '${data.minutes}', _whole(data.kcalBurned)],
    ];

    final empty = <int>{};
    final foodRows = <List<String>>[];
    for (final d in data.days) {
      final t = data.targetOn(d.date);
      final target = t == null ? none : _whole(t.calories);
      final date = DateFormat('EEE, MMM d').format(d.date);
      if (d.hasLogs) {
        foodRows.add([
          date,
          _whole(d.kcal),
          _whole(d.proteinG),
          _whole(d.carbsG),
          _whole(d.fatG),
          target,
        ]);
      } else {
        empty.add(foodRows.length);
        foodRows.add([date, 'No food logged', '', '', '', target]);
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
        header: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 14),
          padding: const pw.EdgeInsets.only(bottom: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: line)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'FitAssist',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(made, style: pw.TextStyle(fontSize: 9.5, color: muted)),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Generated for ${name.isEmpty ? 'FitAssist user' : name}',
                style: pw.TextStyle(fontSize: 9, color: muted),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 9, color: muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Text(
            'Report: last $days days',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            rangeText(data.from, data.to),
            style: pw.TextStyle(fontSize: 10, color: muted),
          ),
          pw.SizedBox(height: 10),
          infoRow('Name', name.isEmpty ? none : name),
          infoRow('Age', age == null ? none : '$age'),
          infoRow(
            'BMI',
            bmi == null
                ? none
                : '${bmi.toStringAsFixed(1)} (${BodyMath.bmiCategory(bmi)})',
          ),
          infoRow('Allergies', profile == null ? none : _allergies(profile)),
          heading('Summary'),
          table(
            head: const [],
            rows: summary,
            widths: const {
              0: pw.FixedColumnWidth(150),
              1: pw.FlexColumnWidth(),
            },
          ),
          heading('Workouts'),
          if (!w)
            emptyLine('No workouts in $period.')
          else
            table(
              head: const ['Date', 'Workout', 'Minutes', 'kcal burned'],
              rows: workoutRows,
              widths: const {
                0: pw.FixedColumnWidth(100),
                1: pw.FlexColumnWidth(),
                2: pw.FixedColumnWidth(55),
                3: pw.FixedColumnWidth(70),
              },
              boldRows: {workoutRows.length - 1},
            ),
          heading('Daily nutrition'),
          if (!f)
            emptyLine('No food logged in $period.')
          else
            table(
              head: const [
                'Date',
                'kcal',
                'Protein (g)',
                'Carbs (g)',
                'Fat (g)',
                'Target kcal',
              ],
              rows: foodRows,
              widths: const {
                0: pw.FixedColumnWidth(90),
                1: pw.FlexColumnWidth(1.4),
                2: pw.FlexColumnWidth(),
                3: pw.FlexColumnWidth(),
                4: pw.FlexColumnWidth(),
                5: pw.FlexColumnWidth(),
              },
              mutedRows: empty,
            ),
        ],
      ),
    );
    return doc.save();
  }
}
