import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/sync/models.dart';

/// Outcome of a single HTTP sync attempt.
class SyncCallResult {
  const SyncCallResult.ok(this.response)
    : errorMessage = null,
      isUnauthorized = false;

  const SyncCallResult.error(this.errorMessage, {this.isUnauthorized = false})
    : response = null;

  final SyncResponse? response;
  final String? errorMessage;
  final bool isUnauthorized;

  bool get isOk => response != null;
}

/// HTTP client for `POST /api/v1/sync`.
class SyncClient {
  SyncClient([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  Future<SyncCallResult> sync({
    required String baseUrl,
    required String token,
    required int since,
    required List<Reminder> reminders,
    required List<HabitEntry> habitEntries,
  }) async {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$normalized/api/v1/sync');

    final body = jsonEncode({
      'since': since,
      'device': 'phone',
      'reminders': [for (final r in reminders) r.toSyncJson()],
      'habits': const <dynamic>[],
      'habit_entries': [for (final e in habitEntries) e.toSyncJson()],
    });

    try {
      final resp = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 20));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        return SyncCallResult.ok(SyncResponse.fromJson(decoded));
      }
      if (resp.statusCode == 401) {
        return const SyncCallResult.error(
          'Unauthorized (401): update token in Settings',
          isUnauthorized: true,
        );
      }
      return SyncCallResult.error('Server error (${resp.statusCode})');
    } on Exception catch (e) {
      return SyncCallResult.error('Sync failed: $e');
    }
  }
}
