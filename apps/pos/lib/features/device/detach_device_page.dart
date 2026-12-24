import 'package:material_ui/material_ui.dart';

import 'device_detacher.dart';
import 'device_registration.dart';

/// Konfirmasi melepas perangkat ini dari Cabang (owner/manager).
class DetachDevicePage extends StatefulWidget {
  const DetachDevicePage({super.key, required this.registration, required this.detach, required this.onDetached});

  final DeviceRegistration registration;
  final Future<DetachResult> Function() detach;
  final void Function(BuildContext context) onDetached;

  @override
  State<DetachDevicePage> createState() => _DetachDevicePageState();
}

class _DetachDevicePageState extends State<DetachDevicePage> {
  bool _busy = false;
  String? _error;

  Future<void> _detach() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = switch (await widget.detach()) {
        DetachResult.detached => null,
        DetachResult.openShift => 'Shift di perangkat ini masih terbuka. Tutup shift dulu, lalu coba lagi.',
        DetachResult.pendingUploads =>
          'Ada transaksi yang belum terkirim ke server. Sambungkan internet, tunggu sampai terkirim, lalu coba lagi.',
        DetachResult.forbidden => 'Akun ini bukan owner atau manager Cabang perangkat ini.',
        DetachResult.network => 'Server tidak bisa dihubungi. Periksa koneksi internet, lalu coba lagi.',
      };
    } catch (_) {
      error = 'Perangkat gagal dilepas. Coba lagi.';
    }
    if (!mounted) return;
    if (error == null) {
      widget.onDetached(context);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reg = widget.registration;
    // Selama proses berjalan tidak bisa mundur, supaya hasilnya selalu terlihat.
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Lepas perangkat')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(reg.deviceName, style: theme.textTheme.headlineSmall),
                  Text(reg.outlet.name),
                  const SizedBox(height: 24),
                  const Text(
                    'Setelah dilepas, perangkat ini tidak bisa dipakai berjualan sampai didaftarkan lagi. '
                    'Jatah perangkat di paket Anda kosong satu.',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Transaksi yang sudah terkirim tetap ada di laporan. Salinan struk di perangkat ini terhapus.',
                  ),
                  const SizedBox(height: 24),
                  if (_error case final error?) ...[
                    Text(
                      error,
                      key: const Key('detach-error'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      key: const Key('confirm-detach'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                      onPressed: _busy ? null : _detach,
                      child: Text(_busy ? 'Melepas…' : 'Lepas perangkat ini', style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Batal'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
