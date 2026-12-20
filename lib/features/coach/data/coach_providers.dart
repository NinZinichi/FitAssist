import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/coach_controller.dart';
import '../domain/coach_repository.dart';

/// Asks the "coach" Edge Function. The Gemini key lives only in Supabase
/// secrets; the app sends just the question and the signed-in user's token.
class SupabaseCoachRepository implements CoachRepository {
  SupabaseCoachRepository(this.client);

  final SupabaseClient client;

  static const _busy = 'The coach is busy right now. Try again in a minute.';

  @override
  Future<CoachAnswer> ask(String question, List<CoachMessage> history) async {
    try {
      final res = await client.functions
          .invoke(
            'coach',
            body: {
              'question': question,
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
