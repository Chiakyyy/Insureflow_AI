import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/internet_check_service.dart';

const int userDailyAiLimit = 3;

// Provides the optional server-side ai assistant service.
final aiAssistantServiceProvider = Provider<AiAssistantService>((ref) {
  return AiAssistantService(
    Supabase.instance.client,
    ref.read(internetCheckServiceProvider),
  );
});

// Loads remaining daily ai credits for the current authenticated user.
final aiQuotaProvider = FutureProvider<int>((ref) async {
  final client = Supabase.instance.client;
  final user = client.auth.currentUser;
  if (user == null) {
    return 0;
  }
  final today = DateTime.now().toUtc().toIso8601String().split('T').first;
  final rows = await client
      .from('ai_usage_logs')
      .select('id')
      .eq('user_id', user.id)
      .eq('usage_date', today)
      .eq('status', 'completed');

  final used = rows.length;
  final remaining = userDailyAiLimit - used;
  return remaining < 0 ? 0 : remaining;
});

// Invokes optional ai edge functions with offline pre-check and safe parsing.
class AiAssistantService {
  AiAssistantService(this._client, this._internetCheck);

  final SupabaseClient _client;
  final InternetCheckService _internetCheck;

  // Generates a fresh idempotency key for each intentional ai request.
  static String newIdempotencyKey() =>
      'ai_${DateTime.now().microsecondsSinceEpoch}';

  // Invokes an ai edge function after verifying internet reachability.
  Future<Map<String, dynamic>> invokeAiFunction(
    String functionName,
    Map<String, dynamic> body,
  ) async {
    final hasNet = await _internetCheck.hasInternetAccess();
    if (!hasNet) {
      throw StateError(
        'Assistant IA indisponible hors ligne — vous pouvez continuer manuellement.',
      );
    }

    try {
      final response = await _client.functions.invoke(functionName, body: body);
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      if (data is String && data.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(data) as Map);
      }
      throw StateError('Réponse IA invalide.');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map) {
        if (details['code'] != null) {
          debugPrint('AI function error code: ${details['code']}');
        }
        if (details['error'] != null) {
          throw StateError(details['error'].toString());
        }
      }
      if (details is String && details.isNotEmpty) {
        try {
          final parsed = jsonDecode(details);
          if (parsed is Map && parsed['error'] != null) {
            throw StateError(parsed['error'].toString());
          }
        } catch (inner) {
          if (inner is StateError) {
            rethrow;
          }
        }
      }
      throw StateError(
        error.reasonPhrase ?? 'Le service IA est temporairement indisponible.',
      );
    }
  }
}
