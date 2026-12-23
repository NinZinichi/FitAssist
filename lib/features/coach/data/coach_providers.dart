import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/coach_controller.dart';
import '../domain/coach_meal.dart';
import '../domain/coach_repository.dart';

/// Asks the "coach" Edge Function. The Gemini key lives only in Supabase
/// secrets; the app sends just the question, the chat and the signed-in user's token.
/// The saved chats are read straight from the database (own chats only, RLS).
class SupabaseCoachRepository implements CoachRepository {
  SupabaseCoachRepository(this.client);

  final SupabaseClient client;

  static const _wait = Duration(seconds: 15);
  static const _busy = 'The coach is busy right now. Try again in a minute.';

  @override
  Future<List<CoachChat>> chats() async {
    final rows = await client
        .from('coach_chats')
        .select('id, title')
        .order('last_message_at', ascending: false)
        .order('id', ascending: false)
        .timeout(_wait);
    return [
      for (final r in rows)
        CoachChat(id: (r['id'] as num).toInt(), title: r['title'] as String),
    ];
  }

  @override
  Future<List<CoachMessage>> messages(int chatId) async {
    // Newest first, so a very long chat loses its start and not its end.
    final rows = await client
        .from('coach_messages')
        .select('role, body, meals')
        .eq('chat_id', chatId)
        .order('id', ascending: false)
        .limit(1000)
        .timeout(_wait);
    return [
      for (final r in rows.reversed)
        r['role'] == 'user'
            ? CoachMessage.user(r['body'] as String)
            : CoachMessage.coach(
                r['body'] as String,
                meals: CoachMeal.listFrom(r['meals']),
              ),
    ];
  }

  @override
  Future<void> deleteChat(int chatId) =>
      client.from('coach_chats').delete().eq('id', chatId).timeout(_wait);

  @override
  Future<CoachAnswer> ask(
    String question,
    List<CoachMessage> history, {
    int? chatId,
  }) async {
    try {
      final res = await client.functions
          .invoke(
            'coach',
            body: {
              'question': question,
              'save': true,
              'cards': true, // this app can show meal cards
              'chat_id': chatId,
              'history': [
                for (final m in history)
                  {
                    'role': m.role == CoachRole.user ? 'user' : 'coach',
                    'text': m.text,
                  },
              ],
            },
          )
          .timeout(const Duration(seconds: 45));
      final data = res.data;
      if (data is Map && data['reply'] is String) {
        return CoachAnswer(
          reply: data['reply'] as String,
          questionsLeft: (data['questions_left'] as num?)?.toInt(),
          chatId: (data['chat_id'] as num?)?.toInt(),
          meals: CoachMeal.listFrom(data['meals']),
        );
      }
      throw _failure(data);
    } on FunctionException catch (e) {
      throw _failure(e.details);
    } on CoachFailure {
      rethrow;
    } on TimeoutException {
      throw const CoachFailure('busy', _busy);
    } catch (_) {
      throw const CoachFailure(
        'offline',
        'Could not reach the coach. Check your internet connection and try again.',
      );
    }
  }

  CoachFailure _failure(Object? data) {
    if (data is Map && data['message'] is String) {
      return CoachFailure(
        (data['error'] as String?) ?? 'error',
        data['message'] as String,
        questionsLeft: (data['questions_left'] as num?)?.toInt(),
      );
    }
    return const CoachFailure('busy', _busy);
  }
}

/// The real one talks to Supabase; tests give a pretend one.
final coachRepositoryProvider = Provider<CoachRepository>(
  (ref) => SupabaseCoachRepository(Supabase.instance.client),
);

final coachControllerProvider = Provider<CoachController>((ref) {
  final c = CoachController(
    repo: ref.watch(coachRepositoryProvider),
    auth: ref.watch(authRepositoryProvider),
  );
  ref.onDispose(c.dispose);
  return c;
});
