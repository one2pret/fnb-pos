/// Kenapa login owner gagal. Teks untuk pengguna dipilih di layar (bahasa Indonesia),
/// supaya lapisan data tidak bergantung pada bahasa UI.
enum LoginFailureReason {
  /// Email atau password salah.
  invalidCredentials,

  /// Akun ada tetapi email belum dikonfirmasi.
  emailNotConfirmed,

  /// Server tidak bisa dihubungi (offline, DNS, timeout).
  network,

  /// Terlalu banyak percobaan dalam waktu singkat.
  tooManyRequests,

  /// Penyebab lain yang tidak dikenali.
  unknown,
}

class LoginFailure implements Exception {
  const LoginFailure(this.reason);
  final LoginFailureReason reason;

  @override
  String toString() => 'LoginFailure($reason)';
}

/// Login owner/manager dengan email ke server. Butuh internet (login PIN kasir yang offline).
abstract interface class OwnerAuthRepository {
  /// Melempar [LoginFailure] bila gagal.
  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}

/// Untuk tes dan mode demo: akun disimpan di memori.
class InMemoryOwnerAuthRepository implements OwnerAuthRepository {
  InMemoryOwnerAuthRepository(this._passwordByEmail, {this.failWith});

  final Map<String, String> _passwordByEmail;

  /// Bila diisi, setiap login gagal dengan alasan ini (mensimulasikan offline, dsb.).
  LoginFailureReason? failWith;

  String? signedInEmail;

  @override
  Future<void> signIn({required String email, required String password}) async {
    final forced = failWith;
    if (forced != null) throw LoginFailure(forced);
    if (_passwordByEmail[email.trim().toLowerCase()] != password) {
      throw const LoginFailure(LoginFailureReason.invalidCredentials);
    }
    signedInEmail = email.trim().toLowerCase();
  }

  @override
  Future<void> signOut() async => signedInEmail = null;
}
