import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/back_pill.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/onboarding/domain/body_math.dart';
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/domain/user_profile.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../admin_router.dart';
import '../shell/admin_widgets.dart';
import 'account_list.dart';
import 'admin_users_repository.dart';
import 'user_dialogs.dart';
import 'users_page.dart' show wideWindow;

/// One account, view only (SPEC section 9). No food logs, workouts or coach
/// chats: those are private.
class UserPage extends ConsumerStatefulWidget {
  const UserPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<UserPage> createState() => _UserPageState();
}

class _UserPageState extends ConsumerState<UserPage> {
  AccountDetails? _details;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final d = await ref.read(adminUsersRepositoryProvider).details(widget.id);
      if (!mounted) return;
      setState(() {
        _details = d;
        _error = d == null ? 'This account no longer exists.' : null;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _retry() {
    setState(() {
      _details = null;
      _error = null;
    });
    _load();
  }

  void _back() => context.go(AdminPage.users.route);

  Future<void> _delete(AccountRow row) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await showDeleteUser(context, row);
    if (!mounted) return;
    if (!done) return _load(); // a try that took too long may have worked
    messenger.showSnackBar(
      SnackBar(content: Text('${row.email} was deleted.')),
    );
    _back();
  }

  @override
  Widget build(BuildContext context) {
    final d = _details;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: BackPill(onPressed: _back),
            ),
            const SizedBox(height: 18),
            if (_error != null) ...[
              FormMessage(_error!),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: AdminPillButton(label: 'Try Again', onPressed: _retry),
              ),
            ] else if (d == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _header(d.row),
              const SizedBox(height: 18),
              ..._cards(d, twoColumns: box.maxWidth >= wideWindow),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(AccountRow r) {
    final me = ref.read(authRepositoryProvider).currentUserId == r.id;
    final admin = r.role == AccountRole.admin;
    return Wrap(
      spacing: 20,
      runSpacing: 14,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AccountAvatar(r, size: 64),
            const SizedBox(width: 16),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    orDash(r.fullName),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (admin) ...[
                    const SizedBox(height: 6),
                    const LevelBadge('Admin'),
                  ],
                  if (AccountNote.needed(r)) AccountNote(r),
                ],
              ),
            ),
          ],
        ),
        if (me)
          const Text(
            'This is your account. Only another admin can delete it.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          )
        else
          AdminPillButton(
            key: const Key('delete-user'),
            label: admin ? 'Delete Admin' : 'Delete User',
            icon: Icons.delete_outline_rounded,
            danger: true,
            onPressed: () => _delete(r),
          ),
      ],
    );
  }

  List<Widget> _cards(AccountDetails d, {required bool twoColumns}) {
    final p = d.profile;
    final contact = _Section('Contact', [
      ('Email', d.row.email),
      ('Contact number', p.contactShown),
      ('Joined', joinedText(d.row.joinedOn)),
    ]);
    // Admins have no sign-up answers.
    if (d.row.role == AccountRole.admin) return [contact];

    final left = [contact, _body(p, d.today), _target(d.target)];
    final right = [_fitness(p), _conditions(p)];
    Widget column(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in cards)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: c),
      ],
    );
    if (!twoColumns) {
      return [
        column([...left, ...right]),
      ];
    }
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: column(left)),
          const SizedBox(width: 14),
          Expanded(child: column(right)),
        ],
      ),
    ];
  }

  Widget _body(UserProfile p, DateTime today) {
    final birth = p.birthdate;
    final bmi = p.bmi;
    return _Section('Body', [
      ('Sex', labelOf(Sexes.all, p.sex)),
      (
        'Birthdate',
        birth == null ? '' : '${joinedText(birth)} (${p.ageOn(today)} yrs)',
      ),
      ('Height', p.heightCm == null ? '' : '${BodyMath.trim1(p.heightCm!)} cm'),
      ('Weight', p.weightKg == null ? '' : '${BodyMath.trim1(p.weightKg!)} kg'),
      (
        'BMI',
        bmi == null
            ? ''
            : '${bmi.toStringAsFixed(1)} • ${BodyMath.bmiCategory(bmi)}',
      ),
    ]);
  }

  Widget _fitness(UserProfile p) => _Section('Fitness', [
    ('Goal', labelOf(Goals.all, p.goal)),
    ('Level', labelOf(FitnessLevels.all, p.fitnessLevel)),
    ('Activity', labelOf(ActivityLevels.all, p.activityFactor)),
    ('Schedule', p.daysPerWeek == null ? '' : '${p.daysPerWeek} days / week'),
    ('Equipment', p.equipmentLabel),
    if (p.equipment == Equipments.dumbbells) ('Dumbbells', p.dumbbellsLine),
  ]);

  Widget _conditions(UserProfile p) {
    // Without sign-up answers nothing is known: "–", not "None".
    String list(List<String> items) =>
        items.isEmpty && p.onboardingCompleted ? 'None' : items.join(', ');
    return _Section('Conditions', [
      (
        'Pain areas',
        list([
          for (final c in PainAreas.all)
            if (p.painAreas.contains(c.value)) c.label,
        ]),
      ),
      (
        'Allergies',
        list([
          for (final c in Allergens.all)
            if (p.allergens.contains(c.value)) c.label,
          for (final o in p.otherAllergies) o.name,
        ]),
      ),
      for (final o in p.otherAllergies)
        if (o.foods.isNotEmpty)
          ('Avoids (${o.name})', o.foods.map((f) => f.name).join('; ')),
    ]);
  }

  Widget _target(DailyTarget? t) {
    if (t == null) {
      return const _Section(
        "Today's Target",
        [],
        note: 'None yet today. It is made when the user opens the app.',
      );
    }
    String g(double x) => '${x.round()} g';
    return _Section("Today's Target", [
      ('Calories', '${NumberFormat('#,##0').format(t.calories.round())} kcal'),
      ('Protein', g(t.proteinG)),
      ('Carbs', g(t.carbsG)),
      ('Fat', g(t.fatG)),
    ]);
  }
}

/// A card with a title and "label, value" lines.
class _Section extends StatelessWidget {
  const _Section(this.title, this.lines, {this.note});

  final String title;
  final List<(String, String)> lines;
  final String? note;

  @override
  Widget build(BuildContext context) => InfoCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        if (note != null)
          Text(
            note!,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        for (final (label, value) in lines)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 116,
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    orDash(value),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
