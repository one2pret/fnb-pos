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

/// Hasil membuat akun owner baru.
enum SignUpOutcome {
  /// Akun dibuat dan langsung masuk (server tidak meminta konfirmasi email).
  signedIn,

  /// Akun dibuat, tetapi email harus dikonfirmasi lewat tautan sebelum bisa masuk.
  confirmEmail,
}

/// Kenapa pembuatan akun gagal. Teks untuk pengguna dipilih di layar.
enum SignUpFailureReason {
  /// Email sudah terdaftar.
  emailTaken,

  /// Server menolak password (terlalu pendek / lemah).
  weakPassword,

  /// Server menolak alamat email.
  invalidEmail,

  /// Pendaftaran akun baru dimatikan di server.
  signupDisabled,

  /// Server tidak bisa dihubungi.
  network,

  /// Terlalu banyak percobaan / email terkirim dalam waktu singkat.
  tooManyRequests,

  unknown,
}

class SignUpFailure implements Exception {
  const SignUpFailure(this.reason);
  final SignUpFailureReason reason;

  @override
  String toString() => 'SignUpFailure($reason)';
}

/// Login owner/manager dengan email ke server. Butuh internet (login PIN kasir yang offline).
abstract interface class OwnerAuthRepository {
  /// Melempar [LoginFailure] bila gagal.
  Future<void> signIn({required String email, required String password});

  /// Membuat akun owner baru dengan email + password. Melempar [SignUpFailure] bila gagal.
  Future<SignUpOutcome> signUp({required String email, required String password});

  Future<void> signOut();
}

/// Untuk tes dan mode demo: akun disimpan di memori.
class InMemoryOwnerAuthRepository implements OwnerAuthRepository {
  InMemoryOwnerAuthRepository(
    this._passwordByEmail, {
    this.failWith,
    this.signUpFailWith,
    this.requireEmailConfirmation = false,
  });

  final Map<String, String> _passwordByEmail;

  /// Bila diisi, setiap login gagal dengan alasan ini (mensimulasikan offline, dsb.).
  LoginFailureReason? failWith;

  /// Bila diisi, setiap pembuatan akun gagal dengan alasan ini.
  SignUpFailureReason? signUpFailWith;

  /// Meniru server yang meminta konfirmasi email: akun dibuat tetapi belum masuk.
  bool requireEmailConfirmation;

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
  Future<SignUpOutcome> signUp({required String email, required String password}) async {
    final forced = signUpFailWith;
    if (forced != null) throw SignUpFailure(forced);
    final key = email.trim().toLowerCase();
    if (_passwordByEmail.containsKey(key)) throw const SignUpFailure(SignUpFailureReason.emailTaken);
    _passwordByEmail[key] = password;
    if (requireEmailConfirmation) return SignUpOutcome.confirmEmail;
    signedInEmail = key;
    return SignUpOutcome.signedIn;
  }

  @override
  Future<void> signOut() async => signedInEmail = null;
}
