import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/workout_providers.dart';
import '../domain/workout_controller.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import 'widgets/workout_cards.dart';
import 'workout_tab_screen.dart' show CheckCircle;

/// Month calendar with a check mark on every day with a workout. Tap a
/// checked day to see that workout. Months before can be opened; not the
/// future.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late WorkoutController _controller;
  late DateTime _month; // first day of the month shown
  Future<List<WorkoutLog>>? _logs;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(workoutControllerProvider);
    final today = _controller.today;
    _month = DateTime.utc(today.year, today.month);
    _load();
  }

  void _load() {
    final last = DateTime.utc(_month.year, _month.month + 1, 0);
    final logs = _controller.repo.logsBetween(_month, last);
    setState(() {
      _logs = logs;
    });
  }

  void _move(int months) {
    _month = DateTime.utc(_month.year, _month.month + months);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final today = _controller.today;
    final isThisMonth =
        _month.year == today.year && _month.month == today.month;
    return GlowScaffold(
      body: SafeArea(
        child: FutureBuilder<List<WorkoutLog>>(
          future: _logs,
          builder: (context, snap) {
            final logs = snap.data ?? const <WorkoutLog>[];
            return ListView(
              key: const Key('calendar'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                Row(children: [BackPill(onPressed: () => context.pop())]),
                const SizedBox(height: 16),
                Row(
                  children: [
                    IconButton(
                      key: const Key('month-back'),
                      onPressed: () => _move(-1),
                      icon: const Icon(
                        Icons.chevron_left,
                        semanticLabel: 'Month before',
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            DateFormat('MMMM y').format(_month),
                            key: const Key('month-title'),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            snap.hasData
                                ? '${logs.length} '
                                      '${logs.length == 1 ? 'workout' : 'workouts'} '
                                      'completed this month'
                                : ' ',
                            key: const Key('month-count'),
                            style: const TextStyle(
                              color: AppColors.glowTextMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('month-next'),
                      onPressed: isThisMonth ? null : () => _move(1),
                      icon: const Icon(
                        Icons.chevron_right,
                        semanticLabel: 'Next month',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InfoCard(
                  padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
                  child: snap.hasError
                      ? const Text(
                          'The calendar could not be loaded. '
                          'Check your internet.',
                          style: TextStyle(color: AppColors.error),
                        )
                      : _MonthGrid(
                          month: _month,
                          today: today,
                          logs: logs,
                          onTap: (log) =>
                              showWorkoutDetails(context, _controller, log),
                        ),
                ),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CheckCircle(done: true, size: 14),
                    SizedBox(width: 6),
                    Text(
                      'Workout done',
                      style: TextStyle(fontSize: 12, color: AppColors.success),
                    ),
                    SizedBox(width: 18),
                    CheckCircle(done: false, size: 14),
                    SizedBox(width: 6),
                    Text(
                      'No workout',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.glowTextMuted,
                      ),
                    ),
                  ],
                ),
                if (logs.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text(
                    'Completed this month',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  for (final l in logs.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InfoCard(
                        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                        onTap: () =>
                            showWorkoutDetails(context, _controller, l),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${DateFormat('EEE, MMM d').format(l.date)}'
                                    ' • ${l.dayLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${minutesText(l.duration)} • '
                                    '${kcalText(l.caloriesBurned)} kcal',
                                    style: const TextStyle(
                                      color: AppColors.glowTextMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: AppColors.glowTextMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.logs,
    required this.onTap,
  });

  final DateTime month;
  final DateTime today;
  final List<WorkoutLog> logs;
  final void Function(WorkoutLog log) onTap;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime.utc(month.year, month.month + 1, 0).day;
    final blanks = month.weekday % 7; // Sunday first (Allen, 2026-12-19)
    final cells = <Widget>[
      for (final d in const ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'])
        Center(
          child: Text(
            d,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.glowTextMuted,
            ),
          ),
        ),
      for (var i = 0; i < blanks; i++) const SizedBox(),
      for (var d = 1; d <= daysInMonth; d++) _cell(d),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      childAspectRatio: 0.9,
      children: cells,
    );
  }

  Widget _cell(int d) {
    final day = DateTime.utc(month.year, month.month, d);
    WorkoutLog? log;
    for (final l in logs) {
      if (WorkoutRules.sameDay(l.date, day)) log = l;
    }
    final isToday = WorkoutRules.sameDay(day, today);
    return InkWell(
      key: Key('cal-day-$d'),
      borderRadius: BorderRadius.circular(12),
      onTap: log == null ? null : () => onTap(log!),
      child: Container(
        decoration: BoxDecoration(
          color: isToday ? AppColors.pillFill : null,
          borderRadius: BorderRadius.circular(12),
        ),
        // In front, so today's box is not bigger than the other days.
        foregroundDecoration: isToday
            ? BoxDecoration(
                border: const Border.fromBorderSide(AppColors.pillLine),
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$d',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            log == null
                ? const SizedBox(height: 18)
                : const CheckCircle(done: true, size: 18),
          ],
        ),
      ),
    );
  }
}
