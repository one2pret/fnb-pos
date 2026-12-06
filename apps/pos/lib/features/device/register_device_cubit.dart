import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/uuid.dart';
import '../outlets/outlet_repository.dart';
import 'device_registration.dart';
import 'device_registry.dart';

enum RegisterDeviceStatus { editing, submitting, success, failure }

class RegisterDeviceState {
  const RegisterDeviceState({
    this.status = RegisterDeviceStatus.editing,
    this.mode = DeviceMode.pos,
    this.failure,
    this.nameMissing = false,
    this.registration,
  });

  final RegisterDeviceStatus status;
  final DeviceMode mode;
  final DeviceRegistrationFailureReason? failure;
  final bool nameMissing;

  /// Terisi saat [status] = success.
  final DeviceRegistration? registration;

  bool get isSubmitting => status == RegisterDeviceStatus.submitting;

  RegisterDeviceState copyWith({
    RegisterDeviceStatus? status,
    DeviceMode? mode,
    DeviceRegistrationFailureReason? failure,
    bool nameMissing = false,
    DeviceRegistration? registration,
  }) =>
      RegisterDeviceState(
        status: status ?? this.status,
        mode: mode ?? this.mode,
        failure: failure,
        nameMissing: nameMissing,
        registration: registration,
      );
}

class RegisterDeviceCubit extends Cubit<RegisterDeviceState> {
  RegisterDeviceCubit({required this.outlet, required DeviceRegistry registry, String Function()? newId})
      : _registry = registry,
        // Satu ID per layar: percobaan ulang memakai ID yang sama, jadi tidak ada perangkat ganda.
        deviceId = (newId ?? newUuidV4)(),
        super(const RegisterDeviceState());

  final Outlet outlet;
  final DeviceRegistry _registry;
  final String deviceId;

  void selectMode(DeviceMode mode) =>
      emit(state.copyWith(status: RegisterDeviceStatus.editing, mode: mode));

  Future<void> submit(String name) async {
    if (state.isSubmitting) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      emit(state.copyWith(status: RegisterDeviceStatus.failure, nameMissing: true));
      return;
    }
    emit(state.copyWith(status: RegisterDeviceStatus.submitting));
    try {
      final credentials =
          await _registry.register(deviceId: deviceId, outlet: outlet, name: trimmed, mode: state.mode);
      emit(state.copyWith(
        status: RegisterDeviceStatus.success,
        registration: DeviceRegistration(
          deviceId: deviceId,
          deviceName: trimmed,
          mode: state.mode,
          outlet: outlet,
          credentials: credentials,
        ),
      ));
    } on DeviceRegistrationFailure catch (e) {
      emit(state.copyWith(status: RegisterDeviceStatus.failure, failure: e.reason));
    }
  }
}
