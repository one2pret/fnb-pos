import 'package:flutter_bloc/flutter_bloc.dart';

import '../outlets/outlet_repository.dart';
import 'staff_repository.dart';

enum StaffPinStatus { loading, loaded, error }

class StaffPinState {
  const StaffPinState({required this.status, this.staff = const [], this.canAppointManagers = false});

  final StaffPinStatus status;

  /// Aktif dulu, lalu nama.
  final List<StaffMember> staff;
  final bool canAppointManagers;

  List<StaffMember> get active => [for (final s in staff) if (s.isActive) s];
  List<StaffMember> get inactive => [for (final s in staff) if (!s.isActive) s];

  /// Peran yang boleh dipilih saat menambah atau mengubah staf.
  List<StaffRole> get assignableRoles =>
      [for (final r in StaffRole.values) if (canAppointManagers || r != StaffRole.manager) r];

  /// Manager Cabang tidak boleh mengubah manager (termasuk dirinya sendiri); hanya owner.
  bool canManage(StaffMember member) => canAppointManagers || member.role != StaffRole.manager;

  StaffPinState withStaff(List<StaffMember> staff) =>
      StaffPinState(status: StaffPinStatus.loaded, staff: sortStaff(staff), canAppointManagers: canAppointManagers);
}

/// Kelola staf satu Cabang: tambah, ubah nama/peran, nonaktifkan/aktifkan lagi, atur PIN.
/// Semua perubahan butuh internet; server (RLS + Edge Function) yang memutuskan boleh atau tidak.
class StaffPinCubit extends Cubit<StaffPinState> {
  StaffPinCubit({required StaffRepository repository, required this.outlet})
      : _repository = repository,
        super(const StaffPinState(status: StaffPinStatus.loading));

  final StaffRepository _repository;
  final Outlet outlet;

  Future<void> load() async {
    emit(const StaffPinState(status: StaffPinStatus.loading));
    try {
      final roster = await _repository.rosterOfOutlet(outlet);
      emit(StaffPinState(
        status: StaffPinStatus.loaded,
        staff: sortStaff(roster.staff),
        canAppointManagers: roster.canAppointManagers,
      ));
    } on StaffLoadException {
      emit(const StaffPinState(status: StaffPinStatus.error));
    }
  }

  /// Melempar [StaffFailure]. [membershipId] dibuat sekali per isian formulir supaya tombol
  /// Simpan yang ditekan ulang setelah sinyal putus tidak membuat staf dobel.
  Future<StaffMember> add({
    required String membershipId,
    required String name,
    required StaffRole role,
    String? pin,
  }) async {
    final member = await _repository.addStaff(
      outlet: outlet,
      membershipId: membershipId,
      name: name,
      role: role,
      pin: pin,
    );
    emit(state.withStaff([
      for (final s in state.staff)
        if (s.membershipId != member.membershipId) s,
      member,
    ]));
    return member;
  }

  /// Melempar [StaffFailure]. Hanya bagian yang berubah yang dikirim.
  Future<void> update(StaffMember member, {required String name, required StaffRole role}) async {
    final tidy = tidyStaffName(name);
    if (tidy != member.name) {
      await _repository.rename(member, tidy);
      _change(member.membershipId, (s) => s.copyWith(name: tidy));
    }
    if (role != member.role) {
      await _repository.changeRole(member, role);
      _change(member.membershipId, (s) => s.copyWith(role: role));
    }
  }

  /// Melempar [StaffFailure].
  Future<void> setActive(StaffMember member, bool active) async {
    await _repository.setActive(member, active);
    _change(member.membershipId, (s) => s.copyWith(isActive: active));
  }

  /// Melempar [StaffFailure]; daftar diperbarui bila berhasil.
  Future<void> setPin(StaffMember member, String pin) async {
    await _repository.setPin(membershipId: member.membershipId, pin: pin);
    _change(member.membershipId, (s) => s.withPin());
  }

  void _change(String membershipId, StaffMember Function(StaffMember) change) {
    emit(state.withStaff([for (final s in state.staff) s.membershipId == membershipId ? change(s) : s]));
  }
}
