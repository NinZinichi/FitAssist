import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/documents/admin_notes_repository.dart';
import 'package:fitassist/admin/documents/supabase_admin_notes_repository.dart';
import 'package:fitassist/admin/shell/admin_calls.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Types, then waits until searches have come.
Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pumpAndSettle();
}

/// Logged in, on the RAG Documents page.
Future<Browser> onNotes(WidgetTester tester, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-documents');
  return b;
}

void main() {
  group('Notes list', () {
    testWidgets('Title, name tag, on/off and who added each', (tester) async {
      await onNotes(tester);
      expect(find.text('3 notes'), findsOneWidget);
      expect(find.text('rest-days'), findsOneWidget);
      expect(find.text('On'), findsNWidgets(2));
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Added by admin'), findsOneWidget);
      expect(find.text('Added by Ana Cruz'), findsOneWidget);
      expect(find.text('Added by a deleted admin'), findsOneWidget);
    });

    testWidgets('Search, On / Off filter, Clear, kept after a note', (
      tester,
    ) async {
      final b = await onNotes(tester);
      await type(tester, 'note-search', 'pahinga');
      expect(find.text('1 note'), findsOneWidget);
      await tapKey(tester, 'note-1');
      await press(tester, '←  Back');
      expect(find.text('pahinga'), findsOneWidget);
      expect(find.text('1 note'), findsOneWidget);
      await tapKey(tester, 'clear-filters');

      await tapKey(tester, 'filter-status');
      await tester.tap(find.text('Off').last);
      await tester.pumpAndSettle();
      expect(b.notes.lastQuery!.active, isFalse);
      expect(find.text('TEST off'), findsOneWidget);
      expect(find.text('Rest days'), findsNothing);
      await tapKey(tester, 'filter-status');
      await tester.tap(find.text('On').last);
      await tester.pumpAndSettle();
      expect(b.notes.lastQuery!.active, isTrue);
      expect(find.text('2 notes'), findsOneWidget);
      await tapKey(tester, 'filter-status');
      await tester.tap(find.text('Status: All').last);
      await tester.pumpAndSettle();
      expect(b.notes.lastQuery!.active, isNull);
      await type(tester, 'note-search', 'zzz');
      expect(
        find.text('No notes match your search or filter.'),
        findsOneWidget,
      );
    });

    testWidgets('Pages; a problem shows Try Again; a lost admin leaves', (
      tester,
    ) async {
      final b = await onNotes(tester);
      for (var i = 0; i < 12; i++) {
        await b.notes.add(
          NoteInput(title: 'TEST $i', body: 'x', source: 'x', active: true),
        );
      }
      b.notes.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'page-size-10');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.notes.failure = null;
      await press(tester, 'Try Again');
      expect(find.text('1–10 of 15'), findsOneWidget);
      await tapKey(tester, 'next-page');
      expect(find.text('11–15 of 15'), findsOneWidget);
      b.notes.failure = const AdminAccessLost('Not an admin any more.');
      await tapKey(tester, 'previous-page');
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('Small window: cards, the form and the question window fit', (
      tester,
    ) async {
      await onNotes(tester, size: const Size(390, 800));
      expect(find.text('rest-days'), findsOneWidget);
      await tapKey(tester, 'try-question');
      await press(tester, 'Close');
      await tapKey(tester, 'note-1');
      expect(find.byKey(const Key('delete-note')), findsOneWidget);
    });
  });

  group('Try a question', () {
    testWidgets('Shows the notes that are on; says when none match', (
      tester,
    ) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'try-question');
      // Nothing typed: the button is off.
      await tapKey(tester, 'find-notes');
      expect(b.notes.tried, isNull);
      await type(tester, 'question', ' may training ba? ');
      await tapKey(tester, 'find-notes');
      expect(b.notes.tried, 'may training ba?');
      expect(find.text('1. Rest days'), findsOneWidget);
      // Typing again takes the old answer away.
      await type(tester, 'question', 'later');
      expect(find.text('1. Rest days'), findsNothing);
      await tapKey(tester, 'find-notes');
      expect(find.byKey(const Key('no-notes')), findsOneWidget);

      b.notes.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'find-notes');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      await press(tester, 'Close');
      expect(b.notes.actions, 0);
    });
  });

  group("Note's page", () {
    testWidgets('Add: needs every box, starts On, saves trimmed', (
      tester,
    ) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'add-note');
      await tapKey(tester, 'save-note');
      expect(find.text('Enter a title'), findsOneWidget);
      expect(find.text('Enter the text the coach reads'), findsOneWidget);
      expect(find.text('Enter where these facts come from'), findsOneWidget);
      expect(b.notes.actions, 0);

      await type(tester, 'note-title', ' TEST new ');
      expect(find.text('8 of 120 letters'), findsOneWidget);
      await type(tester, 'note-body', 'Line 1\nLine 2\n');
      await type(tester, 'note-source', 'TEST');
      await tapKey(tester, 'save-note');
      final s = b.notes.saved!;
      expect(
        (s.title, s.body, s.source, s.active),
        ('TEST new', 'Line 1\nLine 2', 'TEST', true),
      );
      expect(find.text('TEST new was added.'), findsOneWidget);
      expect(find.byKey(const Key('note-search')), findsOneWidget);
    });

    testWidgets('Too long is refused at once', (tester) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'note-1');
      await type(tester, 'note-body', 'x' * 2001);
      expect(find.text('2001 letters. Use at most 2000.'), findsOneWidget);
      await tapKey(tester, 'save-note');
      expect(b.notes.actions, 0);
      await type(tester, 'note-body', 'x' * 2000);
      await tapKey(tester, 'save-note');
      expect(b.notes.saved!.body, hasLength(2000));
    });

    testWidgets('Edit and switch off; the name tag stays', (tester) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'note-1');
      expect(find.text('Name tag: rest-days (never changes)'), findsOneWidget);
      // Nothing changed yet: the button is off.
      await tapKey(tester, 'save-note');
      expect(b.notes.actions, 0);
      await tapKey(tester, 'active-1');
      expect(find.textContaining('does not use it'), findsOneWidget);
      await type(tester, 'note-title', 'Rest');
      await tapKey(tester, 'save-note');
      expect(b.notes.saved!.active, isFalse);
      expect(b.notes.saved!.body, 'No training (pahinga).');
      expect(b.notes.notes.first.name, 'rest-days');
      expect(find.text('Rest was saved.'), findsOneWidget);
    });

    testWidgets("Another admin's change: refused, typing is kept", (
      tester,
    ) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'note-1');
      await type(tester, 'note-title', 'Mine');
      b.notes.failure = const AuthFailure('Someone else changed this note.');
      await tapKey(tester, 'save-note');
      expect(find.text('Someone else changed this note.'), findsOneWidget);
      expect(find.text('Mine'), findsOneWidget);
    });

    testWidgets('Leaving with changes asks first; not when taken back', (
      tester,
    ) async {
      await onNotes(tester);
      await tapKey(tester, 'note-1');
      await tapKey(tester, 'active-1');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      await tapKey(tester, 'active-0');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byKey(const Key('note-search')), findsOneWidget);
    });

    testWidgets('Delete: a warning without a password; Cancel keeps it', (
      tester,
    ) async {
      final b = await onNotes(tester);
      await tapKey(tester, 'note-2');
      await tapKey(tester, 'delete-note');
      expect(find.text('Delete this note?'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(b.notes.actions, 0);
      await tapKey(tester, 'delete-note');
      await tapKey(tester, 'confirm-delete-note');
      expect(find.text('TEST off was deleted.'), findsOneWidget);
      expect(find.text('2 notes'), findsOneWidget);
    });

    testWidgets('A note that is gone says so', (tester) async {
      final b = await onNotes(tester);
      b.notes.notes.removeWhere((n) => n.id == 3);
      await tapKey(tester, 'note-3');
      expect(find.text('This note no longer exists.'), findsOneWidget);
    });
  });

  /// The real server calls against a pretend server.
  group('Server calls', () {
    late List<(String, Map<String, dynamic>)> sent;

    SupabaseAdminNotesRepository repo(int status, Object? body) {
      sent = [];
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((r) async {
          sent.add((
            r.url.path.split('/').last,
            jsonDecode(r.body) as Map<String, dynamic>,
          ));
          return http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
            request: r,
          );
        }),
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
      );
      addTearDown(client.dispose);
      return SupabaseAdminNotesRepository(client);
    }

    const row = {
      'id': 7,
      'name': 'test-water',
      'title': 'TEST Water',
      'body': 'x',
      'source': 'TEST',
      'active': false,
      'added_by_name': null,
      'updated_at': '2026-12-22T01:02:03.123456+00:00',
      'total': 23,
    };
    const input = NoteInput(title: 'T', body: 'B', source: 'S', active: true);

    test('List, page and question read the answers', () async {
      final r = repo(200, [row]);
      final page = await r.list(
        const NotesQuery(search: 'w', active: false, pageSize: 25, page: 2),
      );
      expect(page.total, 23);
      expect(page.rows.single.addedByText, 'Added by a deleted admin');
      expect(sent.single.$1, 'admin_list_notes');
      expect(sent.single.$2, {
        'p_search': 'w',
        'p_active': false,
        'p_limit': 25,
        'p_offset': 50,
      });
      expect((await r.note(7))!.version, row['updated_at']);
      expect((await r.tryQuestion('tubig')).single.title, 'TEST Water');
      expect(sent.last.$1, 'search_rag_documents');
      expect(await repo(200, <Object>[]).note(7), isNull);
    });

    test('Saving sends the version that was opened', () async {
      final r = repo(200, 7);
      await r.add(input);
      expect(sent.single.$2['p_id'], isNull);
      final old = (await repo(200, [row]).note(7))!;
      final r2 = repo(200, 7);
      await r2.save(old, input);
      expect(sent.single.$2, {
        'p_id': 7,
        'p_updated_at': row['updated_at'],
        'p_title': 'T',
        'p_body': 'B',
        'p_source': 'S',
        'p_active': true,
      });
    });

    test("The database's refusals in plain words", () async {
      Future<String> refused(String hint, {String code = 'P0001'}) async {
        try {
          await repo(400, {
            'code': code,
            'message': 'x',
            'hint': hint,
          }).add(input);
        } on AuthFailure catch (e) {
          return e.message;
        }
        return 'not refused';
      }

      expect(await refused('changed'), contains('Someone else changed'));
      expect(await refused('gone'), SupabaseAdminNotesRepository.gone);
      expect(await refused('title'), contains('needs a letter'));
      expect(await refused('', code: '42501'), contains('not an admin'));
    });
  });
}
