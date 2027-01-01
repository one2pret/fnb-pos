import 'package:flutter_bloc/flutter_bloc.dart';

import '../owner_login/owner_auth_repository.dart';

enum SignUpStatus { editing, submitting, signedIn, confirmEmail, failure }

/// Kesalahan isian yang dicek sebelum menghubungi server.
enum SignUpInputError { emptyFields, invalidEmail, passwordTooShort, passwordMismatch }

class SignUpState {
  const SignUpState({this.status = SignUpStatus.editing, this.failure, this.inputError, this.email = ''});

  final SignUpStatus status;
  final SignUpFailureReason? failure;
  final SignUpInputError? inputError;

  /// Email yang didaftarkan; ditampilkan di layar "cek email".
  final String email;

  bool get isSubmitting => status == SignUpStatus.submitting;
}

/// Membuat akun owner baru (langkah pertama pendaftaran usaha). Butuh internet.
class SignUpCubit extends Cubit<SignUpState> {
  SignUpCubit({required OwnerAuthRepository auth})
      : _auth = auth,
        super(const SignUpState());

  final OwnerAuthRepository _auth;

  /// Panjang minimal password. Server bisa meminta lebih; penolakannya ditampilkan sebagai weakPassword.
  static const minPasswordLength = 8;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> submit({required String email, required String password, required String confirm}) async {
    if (state.isSubmitting) return;
    final trimmed = email.trim();
    SignUpInputError? error;
    if (trimmed.isEmpty || password.isEmpty || confirm.isEmpty) {
      error = SignUpInputError.emptyFields;
    } else if (!_emailPattern.hasMatch(trimmed)) {
      error = SignUpInputError.invalidEmail;
    } else if (password.length < minPasswordLength) {
      error = SignUpInputError.passwordTooShort;
    } else if (password != confirm) {
      error = SignUpInputError.passwordMismatch;
    }
    if (error != null) {
      emit(SignUpState(status: SignUpStatus.failure, inputError: error));
      return;
    }

    emit(SignUpState(status: SignUpStatus.submitting, email: trimmed));
    try {
      final outcome = await _auth.signUp(email: trimmed, password: password);
      emit(SignUpState(
        status: outcome == SignUpOutcome.signedIn ? SignUpStatus.signedIn : SignUpStatus.confirmEmail,
        email: trimmed,
      ));
    } on SignUpFailure catch (e) {
      emit(SignUpState(status: SignUpStatus.failure, failure: e.reason, email: trimmed));
    }
  }
}
