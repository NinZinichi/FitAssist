import 'package:fitassist/admin/documents/admin_notes_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// Pretend notes for the RAG Documents page: no server.
class FakeAdminNotes implements AdminNotesRepository {
  final notes = <AdminNote>[
    _make(1, 'rest-days', 'Rest days', 'No training (pahinga).', 'admin'),
    _make(2, 'test-off', 'TEST off', 'Kept for later.', 'Ana Cruz', on: false),
    _make(3, 'test-old', 'TEST old', 'Line 1\nLine 2', null),
  ];

  /// Set to make every call fail.
  AuthFailure? failure;

  /// What the page asked for, last.
  NotesQuery? lastQuery;
  String? tried;

  /// What was sent to save, last.
  NoteInput? saved;
  int actions = 0;

  static AdminNote _make(
    int id,
    String name,
    String title,
    String body,
    String? addedBy, {
    bool on = true,
    String source = 'TEST source',
    String version = 'v1',
  }) => AdminNote(
    id: id,
    name: name,
    title: title,
    body: body,
    source: source,
    active: on,
    addedBy: addedBy,
    version: version,
  );

  void _check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<NotesPageData> list(NotesQuery q) async {
    lastQuery = q;
    _check();
    final all = [
      for (final n in notes)
        if ('${n.title} ${n.name} ${n.body}'.toLowerCase().contains(
              q.search.trim().toLowerCase(),
            ) &&
            (q.active == null || n.active == q.active))
          n,
    ];
    return NotesPageData(
      all.skip(q.page * q.pageSize).take(q.pageSize).toList(),
      all.length,
    );
  }

  @override
  Future<AdminNote?> note(int id) async {
    _check();
    return notes.where((n) => n.id == id).firstOrNull;
  }

  @override
  Future<void> add(NoteInput n) async {
    actions++;
    _check();
    saved = n;
    notes.add(
      _make(
        100 + notes.length,
        'new-${notes.length}',
        n.title,
        n.body,
        'Ana Cruz',
        on: n.active,
        source: n.source,
      ),
    );
  }

  @override
  Future<void> save(AdminNote old, NoteInput n) async {
    actions++;
    _check();
    saved = n;
    notes[notes.indexWhere((x) => x.id == old.id)] = _make(
      old.id,
      old.name,
      n.title,
      n.body,
      old.addedBy,
      on: n.active,
      source: n.source,
      version: 'v2',
    );
  }

  @override
  Future<void> delete(int id) async {
    actions++;
    _check();
    notes.removeWhere((n) => n.id == id);
  }

  @override
  Future<List<FoundNote>> tryQuestion(String question) async {
    tried = question;
    _check();
    return [
      for (final n in notes)
        if (n.active &&
            question
                .toLowerCase()
                .split(' ')
                .any(n.body.toLowerCase().contains))
          FoundNote(name: n.name, title: n.title, body: n.body),
    ].take(3).toList();
  }
}
