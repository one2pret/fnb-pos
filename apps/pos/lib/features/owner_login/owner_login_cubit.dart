import 'package:flutter_bloc/flutter_bloc.dart';

import 'owner_auth_repository.dart';

enum OwnerLoginStatus { editing, submitting, success, failure }

/// Kesalahan isian yang dicek sebelum menghubungi server.
enum OwnerLoginInputError { emptyFields, invalidEmail }

class OwnerLoginState {
  const OwnerLoginState({
    this.status = OwnerLoginStatus.editing,
    this.failure,
    this.inputError,
  });

  final OwnerLoginStatus status;

  /// Diisi bila [status] = failure karena server menolak / tidak terjangkau.
  final LoginFailureReason? failure;

  /// Diisi bila [status] = failure karena isian belum benar.
  final OwnerLoginInputError? inputError;

  bool get isSubmitting => status == OwnerLoginStatus.submitting;
}

class OwnerLoginCubit extends Cubit<OwnerLoginState> {
  OwnerLoginCubit({required OwnerAuthRepository auth})
      : _auth = auth,
        super(const OwnerLoginState());

  final OwnerAuthRepository _auth;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> submit({required String email, required String password}) async {
    if (state.isSubmitting) return;
    final trimmed = email.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      emit(const OwnerLoginState(
        status: OwnerLoginStatus.failure,
        inputError: OwnerLoginInputError.emptyFields,
      ));
      return;
    }
    if (!_emailPattern.hasMatch(trimmed)) {
      emit(const OwnerLoginState(
        status: OwnerLoginStatus.failure,
        inputError: OwnerLoginInputError.invalidEmail,
      ));
      return;
    }

    emit(const OwnerLoginState(status: OwnerLoginStatus.submitting));
    try {
      await _auth.signIn(email: trimmed, password: password);
      emit(const OwnerLoginState(status: OwnerLoginStatus.success));
    } on LoginFailure catch (e) {
      emit(OwnerLoginState(status: OwnerLoginStatus.failure, failure: e.reason));
    }
  }
}
