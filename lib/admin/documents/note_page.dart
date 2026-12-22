import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../admin_router.dart';
import '../foods/food_form_parts.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import '../workouts/workout_form_parts.dart'
    show
        ChoiceRow,
        DeleteWorkoutDialog,
        WorkoutFormFrame,
        WorkoutFormHeader,
        bulletList;
import 'admin_notes_repository.dart';

/// One note of the AI coach. [id] null = Add Note.
class NotePage extends ConsumerStatefulWidget {
  const NotePage({super.key, this.id});
  final int? id;

  @override
  ConsumerState<NotePage> createState() => _NotePageState();
}

class _NotePageState extends ConsumerState<NotePage> {
  /// The database's limits.
  static const _titleMax = 120;
  static const _bodyMax = 2000;
  static const _sourceMax = 200;

  final _title = TextEditingController();
  final _body = TextEditingController();
  final _source = TextEditingController();
  bool _active = true;

  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);
  AdminNote? _old;
  (String, String, String, bool)? _opened;
  bool _tried = false;
  bool _busy = false;
  String? _loadError;
  String? _problem;

  bool get _isNew => widget.id == null;
  bool get _ready => _opened != null;
  (String, String, String, bool) get _state =>
      (_title.text.trim(), _body.text.trim(), _source.text.trim(), _active);
  bool get _changed => _ready && _state != _opened;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      _opened = _state;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _source.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final n = await ref.read(adminNotesRepositoryProvider).note(widget.id!);
      if (!mounted) return;
      setState(() {
        if (n == null) {
          _loadError = 'This note no longer exists.';
          return;
        }
        _old = n;
        _title.text = n.title;
        _body.text = n.body;
        _source.text = n.source;
        _active = n.active;
        _opened = _state;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _edited([String? _]) => setState(() {
    _problem = null;
    _unsaved.any = _changed;
  });

  // ---------- rules of the form ----------

  static int _letters(TextEditingController c) => c.text.trim().runes.length;

  /// Too long shows at once; an empty box turns red only after a try to save.
  String? _error(TextEditingController c, int max, String empty) {
    final n = _letters(c);
    if (n > max) return '$n letters. Use at most $max.';
    return n == 0 && _tried ? empty : null;
  }

  bool get _formOk => [
    (_title, _titleMax),
    (_body, _bodyMax),
    (_source, _sourceMax),
  ].every((f) => _letters(f.$1) > 0 && _letters(f.$1) <= f.$2);

  // ---------- save and delete ----------

  void _toList() => context.go(AdminPage.documents.route);

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _problem = _formOk ? null : 'Check the parts marked in red.';
    });
    if (!_formOk) return;
    final repo = ref.read(adminNotesRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final (title, body, source, active) = _state;
    final note = NoteInput(
      title: title,
      body: body,
      source: source,
      active: active,
    );
    setState(() => _busy = true);
    try {
      _isNew ? await repo.add(note) : await repo.save(_old!, note);
      if (!mounted) return;
      _unsaved.any = false;
      messenger.showSnackBar(
        SnackBar(content: Text('$title was ${_isNew ? 'added' : 'saved'}.')),
      );
      _toList();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = e.message;
      });
      await leaveIfAccessLost(e, auth, messenger);
    }
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(adminNotesRepositoryProvider);
    final n = _old!;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteWorkoutDialog(
        what: 'note',
        name: n.title,
        points: bulletList(const [
          'The coach can no longer use it',
          'To keep it for later, switch it off instead',
          'Answers in old chats stay as they were',
        ]),
        onDelete: () => repo.delete(n.id),
      ),
    );
    if (done != true || !mounted) return;
    _unsaved.any = false;
    messenger.showSnackBar(SnackBar(content: Text('${n.title} was deleted.')));
    _toList();
  }

  // ---------- what it shows ----------

  @override
  Widget build(BuildContext context) => WorkoutFormFrame(
    onBack: _toList,
    loadError: _loadError,
    onRetry: () {
      setState(() => _loadError = null);
      _load();
    },
    ready: _ready,
    header: () => WorkoutFormHeader(
      title: _old?.title ?? 'Add Note',
      badges: [?_old?.addedByText],
      deleteKey: _isNew ? null : const Key('delete-note'),
      deleteLabel: 'Delete Note',
      onDelete: _busy ? null : _delete,
    ),
    left: () => [_noteCard()],
    right: () => [_statusCard(), _tipsCard()],
    problem: _problem,
    saveKey: const Key('save-note'),
    saveLabel: _isNew ? 'Add Note' : 'Save Changes',
    busy: _busy,
    onSave: _isNew || _changed ? _save : null,
  );

  Widget _noteCard() => FormCard('Note', [
    LabeledField(
      label: 'Title',
      controller: _title,
      fieldKey: const Key('note-title'),
      helper: '${_letters(_title)} of $_titleMax letters',
      error: _error(_title, _titleMax, 'Enter a title'),
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Text',
      controller: _body,
      fieldKey: const Key('note-body'),
      minLines: 8,
      maxLines: 18,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      helper: '${_letters(_body)} of $_bodyMax letters',
      error: _error(_body, _bodyMax, 'Enter the text the coach reads'),
      onChanged: _edited,
    ),
    LabeledField(
      label: 'Source',
      controller: _source,
      fieldKey: const Key('note-source'),
      helper: '${_letters(_source)} of $_sourceMax letters',
      error: _error(_source, _sourceMax, 'Enter where these facts come from'),
      onChanged: _edited,
    ),
    Text(
      _old == null
          ? 'The name tag is made from the title and never changes after '
                'saving.'
          : 'Name tag: ${_old!.name} (never changes)',
      key: const Key('name-tag'),
      style: adminMuted,
    ),
  ]);

  Widget _statusCard() => FormCard('Status', [
    ChoiceRow<bool>(
      name: 'active',
      value: _active,
      choices: const [(true, 'On'), (false, 'Off')],
      onChanged: (v) {
        _active = v;
        _edited();
      },
    ),
    Text(
      _active
          ? 'The coach can use this note from the next question on.'
          : 'The note is kept here, but the coach does not use it.',
      style: adminMuted,
    ),
  ]);

  Widget _tipsCard() => FormCard('Writing a good note', [
    Text(
      bulletList(const [
        'Only facts that our team or the dietitian confirmed',
        'One topic per note',
        'Use the words users type, in English and Tagalog: that is how the '
            'coach finds the note',
        'Leave out facts that change often, like how many meals there are',
        'No personal information: normal users can read notes that are on',
      ]),
      style: adminMuted,
    ),
  ]);
}
