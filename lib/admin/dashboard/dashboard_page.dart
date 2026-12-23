import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/features.dart';
import '../../core/theme/app_colors.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../admin_router.dart';
import '../foods/admin_foods_repository.dart';
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_page_frame.dart';
import '../shell/admin_widgets.dart';
import '../users/admin_users_repository.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import '../workouts/admin_workouts_repository.dart';
import 'admin_dashboard_repository.dart';

/// Dashboard (SPEC section 9), the first page after login: only totals.
/// They load when the page opens and with Refresh.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  DashboardTotals? _totals;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final totals = await ref.read(adminDashboardRepositoryProvider).totals();
      if (!mounted) return;
      setState(() {
        _totals = totals;
        _loading = false;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        // Old numbers must not look like new ones.
        _totals = null;
        _error = e.message;
        _loading = false;
      });
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _refresh() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  static String _n(int n) => NumberFormat('#,##0').format(n);

  static String _count(int n, String one) =>
      '${_n(n)} $one${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return AdminPageFrame(
      title: AdminPage.dashboard.title,
      subtitle: AdminPage.dashboard.subtitle,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AdminPillButton(
                  key: const Key('refresh'),
                  label: _loading && totals != null ? 'Refreshing…' : 'Refresh',
                  icon: Icons.refresh_rounded,
                  onPressed: _loading ? null : _refresh,
                ),
              ),
              const SizedBox(height: 14),
              if (_error != null)
                FormMessage(_error!)
              else if (totals == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                ..._cards(totals, wide: box.maxWidth >= wideWindow),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _cards(DashboardTotals t, {required bool wide}) {
    final cards = [
      _TotalCard(
        key: const Key('total-users'),
        title: 'Users',
        icon: AdminPage.users.icon,
        total: _n(t.users),
        lines: [
          [
            ('Male', _n(t.male)),
            ('Female', _n(t.female)),
            if (t.sexUnknown > 0) ('No answer yet', _n(t.sexUnknown)),
          ],
          [
            ('18–25', _n(t.age18to25)),
            ('26+', _n(t.age26up)),
            if (t.ageUnknown > 0) ('No answer yet', _n(t.ageUnknown)),
          ],
        ],
        // Without old filters, so the list shows the same total.
        onTap: () {
          ref.invalidate(usersQueryProvider);
          context.go(AdminPage.users.route);
        },
      ),
      // Food logs are private: this card opens nothing.
      _TotalCard(
        key: const Key('total-meals'),
        title: 'Meals logged',
        icon: Icons.local_dining_outlined,
        total: _n(t.mealsLogged),
      ),
      _TotalCard(
        key: const Key('total-exercises'),
        title: 'Exercises',
        icon: AdminPage.workouts.icon,
        total: _n(t.exercises),
        note: _count(t.routines, 'routine'),
        onTap: () {
          ref.invalidate(workoutsViewProvider);
          context.go(AdminPage.workouts.route);
        },
      ),
      _TotalCard(
        key: const Key('total-foods'),
        title: 'Foods',
        icon: AdminPage.foods.icon,
        total: _n(t.foods),
        note: Features.dishes
            ? (t.dishes == 1 ? '1 dish' : '${_n(t.dishes)} dishes')
            : null,
        onTap: () {
          ref.invalidate(foodsQueryProvider);
          context.go(AdminPage.foods.route);
        },
      ),
    ];
    const gap = SizedBox(width: 14, height: 14);
    return [
      if (wide)
        for (var i = 0; i < cards.length; i += 2) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[i]),
                gap,
                Expanded(child: cards[i + 1]),
              ],
            ),
          ),
          gap,
        ]
      else
        for (final c in cards) ...[c, gap],
      Text(
        'AI coach notes: ${_n(t.notes)}',
        key: const Key('total-notes'),
        style: adminMuted,
      ),
    ];
  }
}

/// One big number with small ones under it. Clickable when [onTap] is set.
class _TotalCard extends StatelessWidget {
  const _TotalCard({
    super.key,
    required this.title,
    required this.icon,
    required this.total,
    this.lines = const [],
    this.note,
    this.onTap,
  });

  final String title;
  final IconData icon;
  final String total;

  /// Lines of names with their number.
  final List<List<(String, String)>> lines;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InfoCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppColors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textMuted,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          total,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
        ),
        for (final line in lines) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              for (final (name, n) in line)
                Text.rich(
                  TextSpan(
                    text: '$name ',
                    children: [
                      TextSpan(
                        text: n,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  style: adminMuted,
                ),
            ],
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: 6),
          Text(note!, style: adminMuted),
        ],
      ],
    ),
  );
}
