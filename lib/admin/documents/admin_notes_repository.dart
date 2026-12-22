import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One of the AI coach's notes (table rag_documents).
class AdminNote {
  const AdminNote({
    required this.id,
    required this.name,
    required this.title,
    required this.body,
    required this.source,
    required this.active,
    required this.version,
    this.addedBy,
  });

  final int id;

  /// The name tag, e.g. "protein-per-goal". Made by the database from the
  /// title; it never changes.
  final String name;
  final String title;

  /// The text the coach reads.
  final String body;

  /// Where the facts come from.
  final String source;

  /// Off = kept, but the coach does not use it.
  final bool active;

  /// When it was last saved, exactly as the database wrote it. Sent back on
  /// saving, so another admin's change is never overwritten.
  final String version;

  /// The admin who added it; null when that account was deleted.
  final String? addedBy;

  /// "Added by Ana Cruz".
  String get addedByText => 'Added by ${addedBy ?? 'a deleted admin'}';
}

/// What the form saves.
class NoteInput {
  const NoteInput({
    required this.title,
    required this.body,
    required this.source,
    required this.active,
  });

  final String title;
  final String body;
  final String source;
  final bool active;
}

/// A note the coach would find for a question.
class FoundNote {
  const FoundNote({
    required this.name,
    required this.title,
    required this.body,
  });

  final String name;
  final String title;
  final String body;
}

/// What the list shows: search, filter and page.
@immutable
class NotesQuery {
  const NotesQuery({
    this.search = '',
    this.active,
    this.pageSize = 10,
    this.page = 0,
  });

  final String search;

  /// On or off; null = all.
  final bool? active;
  final int pageSize;

  /// 0 = the first page.
  final int page;

  bool get hasFilters => search.trim().isNotEmpty || active != null;

  /// The same list on another page.
  NotesQuery onPage(int page) => NotesQuery(
    search: search,
    active: active,
    pageSize: pageSize,
    page: page,
  );

  /// A change of search, filter or page size: back to the first page.
  NotesQuery change({
    String? search,
    int? pageSize,
    ValueGetter<bool?>? active,
  }) => NotesQuery(
    search: search ?? this.search,
    active: active == null ? this.active : active(),
    pageSize: pageSize ?? this.pageSize,
  );
}

/// One page of the list, and how many notes match in all.
class NotesPageData {
  const NotesPageData(this.rows, this.total);
  final List<AdminNote> rows;
  final int total;
}

/// The RAG Documents page's server calls. Every method throws an AuthFailure
/// with plain words when it fails.
abstract class AdminNotesRepository {
  Future<NotesPageData> list(NotesQuery query);

  /// Null when the note no longer exists.
  Future<AdminNote?> note(int id);

  Future<void> add(NoteInput note);

  /// Refused when someone else changed [old] after it was opened.
  Future<void> save(AdminNote old, NoteInput note);

  Future<void> delete(int id);

  /// The notes the coach would find for [question], at most 3. Only the
  /// database's search; Gemini is not asked.
  Future<List<FoundNote>> tryQuestion(String question);
}

/// admin_app.dart gives the real one; tests give a pretend one.
final adminNotesRepositoryProvider = Provider<AdminNotesRepository>(
  (ref) => throw UnimplementedError('Set adminNotesRepositoryProvider'),
);

/// The list's search, filter and page, kept while a note's page is open.
final notesQueryProvider = NotifierProvider<NotesQueryNotifier, NotesQuery>(
  NotesQueryNotifier.new,
);

class NotesQueryNotifier extends Notifier<NotesQuery> {
  @override
  NotesQuery build() => const NotesQuery();

  void set(NotesQuery query) => state = query;
}
