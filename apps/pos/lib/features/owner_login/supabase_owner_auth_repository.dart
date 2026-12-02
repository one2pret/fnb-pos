import 'package:supabase_flutter/supabase_flutter.dart';

import 'owner_auth_repository.dart';

/// Login owner ke Supabase Auth dengan email + password.
class SupabaseOwnerAuthRepository implements OwnerAuthRepository {
  SupabaseOwnerAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email.trim(), password: password);
    } on AuthRetryableFetchException {
      throw const LoginFailure(LoginFailureReason.network);
    } on AuthException catch (e) {
      throw LoginFailure(reasonForAuthError(code: e.code, statusCode: e.statusCode, message: e.message));
    } catch (_) {
      // SocketException, ClientException (web), TimeoutException, dsb.
      throw const LoginFailure(LoginFailureReason.network);
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}

/// Memetakan error Supabase Auth ke alasan yang dipahami layar.
/// Dipisah supaya bisa diuji tanpa server.
LoginFailureReason reasonForAuthError({String? code, String? statusCode, String? message}) {
  switch (code) {
    case 'invalid_credentials':
      return LoginFailureReason.invalidCredentials;
    case 'email_not_confirmed':
      return LoginFailureReason.emailNotConfirmed;
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return LoginFailureReason.tooManyRequests;
  }
  final text = (message ?? '').toLowerCase();
  if (text.contains('invalid login credentials')) return LoginFailureReason.invalidCredentials;
  if (text.contains('email not confirmed')) return LoginFailureReason.emailNotConfirmed;
  if (statusCode == '429') return LoginFailureReason.tooManyRequests;
  return LoginFailureReason.unknown;
}
