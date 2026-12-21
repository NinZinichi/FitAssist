import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import 'admin_users_repository.dart';

String joinedText(DateTime d) => DateFormat('MMM d, y').format(d);

/// A missing answer shows "–".
String orDash(String s) => s.isEmpty ? '–' : s;

String _ageSex(AccountRow r) => orDash(
  [
    if (r.age != null) '${r.age} yrs',
    if (r.sex != null) labelOf(Sexes.all, r.sex),
  ].join(' • '),
);

/// Photo, or the initials.
class AccountAvatar extends ConsumerWidget {
  const AccountAvatar(this.account, {super.key, this.size = 38});
  final AccountRow account;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = account.photoPath;
    return Avatar(
      photo: path == null ? null : ref.watch(accountPhotoProvider(path)).value,
      initials: account.initials,
      size: size,
    );
  }
}

/// Gray line for an unfinished sign-up, or a new admin who has not logged
/// in and replaced the default password.
class AccountNote extends StatelessWidget {
  const AccountNote(this.account, {super.key});
  final AccountRow account;

  static bool needed(AccountRow r) => !r.emailConfirmed || r.waitingForPassword;

  @override
  Widget build(BuildContext context) => Text(
    account.emailConfirmed ? 'New password not set yet' : 'Email not confirmed',
    style: const TextStyle(
      color: AppColors.textMuted,
      fontSize: 12,
      fontStyle: FontStyle.italic,
    ),
  );
}

/// The list in a wide window. Click a line to open the account.
class AccountTable extends StatelessWidget {
  const AccountTable({
    super.key,
    required this.rows,
    required this.users,
    required this.onOpen,
  });

  final List<AccountRow> rows;

  /// False: admins, who have no age, goal or level to show.
  final bool users;
  final ValueChanged<AccountRow> onOpen;

  Widget _line(List<Widget> cells) {
    final flex = users ? const [6, 6, 4, 4, 3, 3] : const [6, 6, 3];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      child: Row(
        children: [
          for (final (i, c) in cells.indexed)
            Expanded(
              flex: flex[i],
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: c,
              ),
            ),
        ],
      ),
    );
  }

  static Widget _cell(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 13),
  );

  @override
  Widget build(BuildContext context) => InfoCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line([
          for (final h in [
            'Name',
            'Email',
            if (users) ...['Age / Sex', 'Goal', 'Level'],
            'Joined',
          ])
            Text(
              h,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
        ]),
        for (final r in rows) ...[
          const Divider(height: 1),
          InkWell(
            key: Key('account-${r.id}'),
            onTap: () => onOpen(r),
            child: _line([
              Row(
                children: [
                  AccountAvatar(r),
                  const SizedBox(width: 12),
                  Expanded(child: _NameLines(r)),
                ],
              ),
              _cell(orDash(r.email)),
              if (users) ...[
                _cell(_ageSex(r)),
                _cell(orDash(labelOf(Goals.all, r.goal))),
                _cell(orDash(labelOf(FitnessLevels.all, r.level))),
              ],
              _cell(joinedText(r.joinedOn)),
            ]),
          ),
        ],
      ],
    ),
  );
}

class _NameLines extends StatelessWidget {
  const _NameLines(this.r);
  final AccountRow r;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              orDash(r.fullName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
          if (r.role == AccountRole.admin) ...[
            const SizedBox(width: 8),
            const LevelBadge('Admin'),
          ],
        ],
      ),
      if (AccountNote.needed(r)) AccountNote(r),
    ],
  );
}

/// One account in a small window.
class AccountCard extends StatelessWidget {
  const AccountCard(this.r, {super.key, required this.onTap});
  final AccountRow r;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(
      color: AppColors.textMuted,
      fontSize: 13,
      height: 1.45,
    );
    return InfoCard(
      key: Key('account-${r.id}'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccountAvatar(r, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _NameLines(r),
                Text(orDash(r.email), style: muted),
                if (r.role == AccountRole.user) ...[
                  Text(_ageSex(r), style: muted),
                  Text(
                    '${orDash(labelOf(Goals.all, r.goal))} • '
                    '${orDash(labelOf(FitnessLevels.all, r.level))}',
                    style: muted,
                  ),
                ],
                Text('Joined ${joinedText(r.joinedOn)}', style: muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 10 / 25 / 50 per page, and Previous / Next.
class AccountPages extends StatelessWidget {
  const AccountPages({
    super.key,
    required this.query,
    required this.page,
    required this.onChange,
  });

  final UsersQuery query;
  final AccountPage page;
  final ValueChanged<UsersQuery> onChange;

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: AppColors.textMuted, fontSize: 13);
    final before = query.page * query.pageSize;
    final last = before + page.rows.length;
    return Wrap(
      spacing: 20,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Per page', style: muted),
            const SizedBox(width: 6),
            for (final n in UsersQuery.pageSizes)
              TextButton(
                key: Key('page-size-$n'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(40, 36),
                  padding: EdgeInsets.zero,
                  foregroundColor: n == query.pageSize
                      ? AppColors.text
                      : AppColors.textMuted,
                  backgroundColor: n == query.pageSize
                      ? AppColors.cardGradient.colors.first
                      : null,
                ),
                onPressed: () => onChange(query.change(pageSize: n)),
                child: Text('$n'),
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (page.rows.isNotEmpty)
              Text('${before + 1}–$last of ${page.total}', style: muted),
            const SizedBox(width: 6),
            IconButton(
              key: const Key('previous-page'),
              tooltip: 'Previous page',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: query.page == 0
                  ? null
                  : () => onChange(query.onPage(query.page - 1)),
            ),
            IconButton(
              key: const Key('next-page'),
              tooltip: 'Next page',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: last >= page.total
                  ? null
                  : () => onChange(query.onPage(query.page + 1)),
            ),
          ],
        ),
      ],
    );
  }
}
