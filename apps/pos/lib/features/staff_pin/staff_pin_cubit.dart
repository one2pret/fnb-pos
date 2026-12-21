import 'package:flutter_bloc/flutter_bloc.dart';

import '../outlets/outlet_repository.dart';
import 'staff_repository.dart';

enum StaffPinStatus { loading, loaded, error }

class StaffPinState {
  const StaffPinState({required this.status, this.staff = const []});

  final StaffPinStatus status;
  final List<StaffMember> staff;
}

class StaffPinCubit extends Cubit<StaffPinState> {
  StaffPinCubit({required StaffRepository repository, required this.outlet})
      : _repository = repository,
        super(const StaffPinState(status: StaffPinStatus.loading));

  final StaffRepository _repository;
  final Outlet outlet;

  Future<void> load() async {
    emit(const StaffPinState(status: StaffPinStatus.loading));
    try {
      emit(StaffPinState(status: StaffPinStatus.loaded, staff: await _repository.staffOfOutlet(outlet)));
    } on StaffLoadException {
      emit(const StaffPinState(status: StaffPinStatus.error));
    }
  }

  /// Melempar [StaffPinFailure]; daftar diperbarui bila berhasil.
  Future<void> setPin(StaffMember member, String pin) async {
    await _repository.setPin(membershipId: member.membershipId, pin: pin);
    emit(StaffPinState(
      status: StaffPinStatus.loaded,
      staff: [for (final s in state.staff) s.membershipId == member.membershipId ? s.withPin() : s],
    ));
  }
}
