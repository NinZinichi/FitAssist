import 'package:supabase_flutter/supabase_flutter.dart';

import '../shell/admin_calls.dart';
import 'admin_notes_repository.dart';

/// The real server calls: database functions that answer only admins
/// (migration 20261223120000_admin_notes.sql), and the coach's own search.
class SupabaseAdminNotesRepository implements AdminNotesRepository {
  SupabaseAdminNotesRepository(this._client);

  final SupabaseClient _client;

  static const gone = 'This note no longer exists.';

  Future<List<Map<String, dynamic>>> _rows(
    String function,
    Map<String, dynamic> params,
  ) async {
    final rows = await _client.rpc<List<dynamic>>(function, params: params);
    return [for (final r in rows) (r as Map).cast<String, dynamic>()];
  }

  static AdminNote _note(Map<String, dynamic> r) => AdminNote(
    id: (r['id'] as num).toInt(),
    name: r['name'] as String,
    title: r['title'] as String,
    body: r['body'] as String,
    source: r['source'] as String,
    active: r['active'] as bool,
    version: r['updated_at'] as String,
    addedBy: r['added_by_name'] as String?,
  );

  @override
  Future<NotesPageData> list(NotesQuery q) => adminCall(() async {
    final rows = await _rows('admin_list_notes', {
      'p_search': q.search,
      'p_active': q.active,
      'p_limit': q.pageSize,
      'p_offset': q.page * q.pageSize,
    });
    return NotesPageData([
      for (final r in rows) _note(r),
    ], rows.isEmpty ? 0 : (rows.first['total'] as num).toInt());
  });

  @override
  Future<AdminNote?> note(int id) => adminCall(() async {
    final rows = await _rows('admin_list_notes', {'p_id': id});
    return rows.isEmpty ? null : _note(rows.first);
  });

  @override
  Future<void> add(NoteInput note) => _save(null, note);

  @override
  Future<void> save(AdminNote old, NoteInput note) => _save(old, note);

  Future<void> _save(AdminNote? old, NoteInput n) => adminCall(
    () => _client.rpc<dynamic>(
      'admin_save_note',
      params: {
        'p_id': old?.id,
        'p_updated_at': old?.version,
        'p_title': n.title,
        'p_body': n.body,
        'p_source': n.source,
        'p_active': n.active,
      },
    ),
    explain: (e) => switch (e.hint) {
      'changed' =>
        'Someone else changed this note while you had it open. '
            'Go back and open it again.',
      'gone' => gone,
      'title' => 'The title needs a letter (A to Z) or a number.',
      _ => null,
    },
  );

  @override
  Future<void> delete(int id) => adminCall(
    () => _client.rpc<dynamic>('admin_delete_note', params: {'p_id': id}),
    explain: (e) => e.hint == 'gone' ? gone : null,
  );

  @override
  Future<List<FoundNote>> tryQuestion(String question) => adminCall(
    () async => [
      for (final r in await _rows('search_rag_documents', {
        'p_question': question,
      }))
        FoundNote(
          name: r['name'] as String,
          title: r['title'] as String,
          body: r['body'] as String,
        ),
    ],
  );
}
