import 'package:flutter_bloc/flutter_bloc.dart';

import '../outlets/outlet_repository.dart';
import 'business_registration_repository.dart';

enum RegisterBusinessStatus { editing, submitting, success, failure }

/// Kesalahan isian yang dicek sebelum menghubungi server.
enum RegisterBusinessInputError { emptyFields, tooLong }

class RegisterBusinessState {
  const RegisterBusinessState({this.status = RegisterBusinessStatus.editing, this.failure, this.inputError});

  final RegisterBusinessStatus status;
  final BusinessRegistrationFailureReason? failure;
  final RegisterBusinessInputError? inputError;

  bool get isSubmitting => status == RegisterBusinessStatus.submitting;
}

/// Mengisi data usaha (nama owner, nama usaha, Cabang pertama) lalu mendaftarkannya. Butuh internet.
class RegisterBusinessCubit extends Cubit<RegisterBusinessState> {
  RegisterBusinessCubit({required BusinessRegistrationRepository repository, required OutletRepository outlets})
      : _repository = repository,
        _outlets = outlets,
        super(const RegisterBusinessState());

  final BusinessRegistrationRepository _repository;
  final OutletRepository _outlets;

  static const maxNameLength = 80;

  Future<void> submit({required String ownerName, required String businessName, required String outletName}) async {
    if (state.isSubmitting) return;
    final names = [ownerName.trim(), businessName.trim(), outletName.trim()];
    if (names.any((n) => n.isEmpty)) {
      emit(const RegisterBusinessState(
        status: RegisterBusinessStatus.failure,
        inputError: RegisterBusinessInputError.emptyFields,
      ));
      return;
    }
    if (names.any((n) => n.length > maxNameLength)) {
      emit(const RegisterBusinessState(
        status: RegisterBusinessStatus.failure,
        inputError: RegisterBusinessInputError.tooLong,
      ));
      return;
    }

    emit(const RegisterBusinessState(status: RegisterBusinessStatus.submitting));
    try {
      await _repository.registerBusiness(ownerName: names[0], businessName: names[1], outletName: names[2]);
      emit(const RegisterBusinessState(status: RegisterBusinessStatus.success));
    } on BusinessRegistrationFailure catch (e) {
      // Sinyal bisa putus SETELAH server selesai membuat usaha. Sebelum owner menekan "Daftarkan"
      // lagi (dan membuat usaha kedua), cek apakah Cabangnya ternyata sudah ada.
      if (e.reason == BusinessRegistrationFailureReason.network && await _alreadyHasOutlet()) {
        emit(const RegisterBusinessState(status: RegisterBusinessStatus.success));
        return;
      }
      emit(RegisterBusinessState(status: RegisterBusinessStatus.failure, failure: e.reason));
    }
  }

  Future<bool> _alreadyHasOutlet() async {
    try {
      return (await _outlets.fetchOutlets()).isNotEmpty;
    } on OutletLoadException {
      return false;
    }
  }
}
