import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'device_registration.dart';
import 'device_registry.dart';
import 'register_device_cubit.dart';

/// Teks pesan gagal daftar perangkat (bahasa Indonesia).
String registerDeviceMessage(RegisterDeviceState state) {
  if (state.nameMissing) return 'Nama perangkat wajib diisi.';
  switch (state.failure) {
    case DeviceRegistrationFailureReason.quotaExceeded:
      return 'Kuota perangkat di paket Anda sudah penuh. Upgrade paket untuk menambah perangkat.';
    case DeviceRegistrationFailureReason.subscriptionGrace:
      return 'Langganan sedang dalam masa tenggang. Selesaikan pembayaran dulu untuk menambah perangkat.';
    case DeviceRegistrationFailureReason.subscriptionSuspended:
      return 'Langganan sedang dihentikan sementara. Perpanjang paket untuk menambah perangkat.';
    case DeviceRegistrationFailureReason.forbidden:
      return 'Akun Anda tidak punya izin mendaftarkan perangkat di Cabang ini (khusus owner/manager).';
    case DeviceRegistrationFailureReason.sessionExpired:
      return 'Sesi login Anda sudah habis. Keluar lalu login ulang sebagai owner/manager.';
    case DeviceRegistrationFailureReason.deviceRevoked:
      return 'Perangkat ini pernah dicabut. Tutup layar ini lalu daftarkan lagi sebagai perangkat baru.';
    case DeviceRegistrationFailureReason.network:
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.';
    case DeviceRegistrationFailureReason.unknown:
    case null:
      return 'Perangkat gagal didaftarkan. Coba lagi.';
  }
}

/// Mendaftarkan perangkat ini ke satu Cabang (setelah owner/manager login).
class RegisterDevicePage extends StatefulWidget {
  const RegisterDevicePage({super.key, required this.onRegistered});

  final void Function(BuildContext context, DeviceRegistration registration) onRegistered;

  @override
  State<RegisterDevicePage> createState() => _RegisterDevicePageState();
}

class _RegisterDevicePageState extends State<RegisterDevicePage> {
  final _name = TextEditingController(text: 'Kasir 1');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<RegisterDeviceCubit>();
    return BlocConsumer<RegisterDeviceCubit, RegisterDeviceState>(
      listenWhen: (prev, next) => next.status == RegisterDeviceStatus.success && prev.status != next.status,
      listener: (context, state) => widget.onRegistered(context, state.registration!),
      builder: (context, state) {
        final busy = state.isSubmitting;
        return Scaffold(
          appBar: AppBar(title: const Text('Daftarkan Perangkat')),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Cabang', style: theme.textTheme.labelLarge),
                    Text(cubit.outlet.name, key: const Key('register-outlet-name'), style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      'Perangkat ini akan terkunci ke Cabang di atas. Saat aplikasi dibuka lagi, '
                      'langsung masuk ke login kasir tanpa login owner.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      key: const Key('device-name'),
                      controller: _name,
                      enabled: !busy,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Nama perangkat',
                        helperText: 'Mis. "Kasir 1" atau "Tablet Dapur"',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text('Dipakai sebagai', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    SegmentedButton<DeviceMode>(
                      key: const Key('device-mode'),
                      segments: [
                        for (final m in DeviceMode.values)
                          ButtonSegment(value: m, label: Text(m.label)),
                      ],
                      selected: {state.mode},
                      onSelectionChanged: busy ? null : (s) => cubit.selectMode(s.first),
                    ),
                    if (state.status == RegisterDeviceStatus.failure) ...[
                      const SizedBox(height: 16),
                      Text(
                        registerDeviceMessage(state),
                        key: const Key('register-device-error'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        key: const Key('register-device-submit'),
                        onPressed: busy ? null : () => cubit.submit(_name.text),
                        child: busy
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Daftarkan perangkat'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
