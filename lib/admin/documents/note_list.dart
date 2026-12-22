import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_widgets.dart';
import 'admin_notes_repository.dart';

/// "On" or a gray "Off".
class _OnOff extends StatelessWidget {
  const _OnOff(this.active);
  final bool active;

  @override
  Widget build(BuildContext context) => Text(
    active ? 'On' : 'Off',
    style: TextStyle(
      color: active ? AppColors.text : AppColors.textFaint,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// The list in a wide window. Click a line to open the note.
class NoteTable extends StatelessWidget {
  const NoteTable({super.key, required this.rows, required this.onOpen});

  final List<AdminNote> rows;
  final ValueChanged<AdminNote> onOpen;

  @override
  Widget build(BuildContext context) => AdminTable(
    columns: const [
      ('Title and name tag', 10),
      ('Source', 9),
      ('Status', 3),
      ('Added by', 5),
    ],
    rows: [
      for (final n in rows)
        AdminTableRow(
          key: Key('note-${n.id}'),
          onTap: () => onOpen(n),
          cells: [
            AdminNames(n.title, n.name),
            AdminTable.cell(n.source, lines: 2),
            _OnOff(n.active),
            Text(n.addedByText, style: adminMuted),
          ],
        ),
    ],
  );
}

/// One note in a small window.
class NoteCard extends StatelessWidget {
  const NoteCard(this.n, {super.key, required this.onTap});
  final AdminNote n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InfoCard(
    key: Key('note-${n.id}'),
    onTap: onTap,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: AdminNames(n.title, n.name)),
            const SizedBox(width: 12),
            _OnOff(n.active),
          ],
        ),
        const SizedBox(height: 4),
        Text(n.source, style: adminMuted),
        Text(n.addedByText, style: adminMuted),
      ],
    ),
  );
}
