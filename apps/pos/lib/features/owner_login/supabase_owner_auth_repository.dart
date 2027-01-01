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
  Future<SignUpOutcome> signUp({required String email, required String password}) async {
    final AuthResponse response;
    try {
      response = await _client.auth.signUp(email: email.trim(), password: password);
    } on AuthRetryableFetchException {
      throw const SignUpFailure(SignUpFailureReason.network);
    } on AuthException catch (e) {
      throw SignUpFailure(reasonForSignUpError(code: e.code, statusCode: e.statusCode, message: e.message));
    } catch (_) {
      throw const SignUpFailure(SignUpFailureReason.network);
    }
    return signUpOutcomeFor(
      hasSession: response.session != null,
      identityCount: response.user?.identities?.length,
    );
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}

/// Membaca jawaban signUp Supabase. Saat konfirmasi email aktif dan email SUDAH terdaftar,
/// Supabase tidak mengembalikan error (supaya email tidak bisa ditebak), tetapi user tanpa
/// identitas. Kasus itu dilaporkan sebagai email terdaftar supaya owner diarahkan ke login.
SignUpOutcome signUpOutcomeFor({required bool hasSession, required int? identityCount}) {
  if (hasSession) return SignUpOutcome.signedIn;
  if (identityCount == 0) throw const SignUpFailure(SignUpFailureReason.emailTaken);
  return SignUpOutcome.confirmEmail;
}

/// Memetakan error signUp Supabase Auth ke alasan yang dipahami layar.
SignUpFailureReason reasonForSignUpError({String? code, String? statusCode, String? message}) {
  switch (code) {
    case 'user_already_exists':
    case 'email_exists':
      return SignUpFailureReason.emailTaken;
    case 'weak_password':
      return SignUpFailureReason.weakPassword;
    case 'email_address_invalid':
    case 'validation_failed':
      return SignUpFailureReason.invalidEmail;
    case 'signup_disabled':
    case 'email_provider_disabled':
      return SignUpFailureReason.signupDisabled;
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return SignUpFailureReason.tooManyRequests;
  }
  final text = (message ?? '').toLowerCase();
  if (text.contains('already registered')) return SignUpFailureReason.emailTaken;
  if (text.contains('password should')) return SignUpFailureReason.weakPassword;
  if (text.contains('signups not allowed')) return SignUpFailureReason.signupDisabled;
  if (statusCode == '429') return SignUpFailureReason.tooManyRequests;
  return SignUpFailureReason.unknown;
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
