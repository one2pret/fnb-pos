import '../../sync/sync_session.dart';
import 'device_auth.dart';
import 'device_registration.dart';
import 'device_registry.dart';
import 'device_store.dart';

enum DetachResult {
  detached,

  /// Ditolak: Shift di perangkat ini belum ditutup.
  openShift,

  /// Ditolak: ada transaksi yang belum sampai server dan akan hilang bila data dihapus.
  pendingUploads,

  /// Akun ini bukan owner/manager Cabang perangkat.
  forbidden,

  /// Server tidak bisa dihubungi; tidak ada yang berubah.
  network,
}

/// Melepas perangkat ini dari Cabangnya: dicabut di server, lalu semua data lokal dihapus.
///
/// Urutannya penting. Server dulu, supaya perangkat tidak pernah kosong tetapi masih memakan kuota.
/// Pendaftaran lokal dihapus paling akhir: bila terputus di tengah, tombolnya masih ada dan
/// mengulang dari awal aman.
class DeviceDetacher {
  const DeviceDetacher({
    required this.registration,
    required this.revoker,
    required this.store,
    required this.auth,
    this.session,
  });

  final DeviceRegistration registration;

  /// Memakai sesi owner/manager yang sedang login.
  final DeviceRevoker revoker;
  final DeviceRegistrationStore store;
  final DeviceAuth auth;

  /// Database lokal perangkat. null = perangkat tanpa sinkron, tidak ada transaksi tersimpan.
  final Future<SyncSession>? session;

  Future<DetachResult> detach() async {
    final local = await session;
    if (local != null) {
      if (await local.sales.watchOpenShift().first != null) return DetachResult.openShift;
      if (await local.hasPendingUploads()) return DetachResult.pendingUploads;
    }
    try {
      await revoker.revoke(registration.deviceId);
    } on DeviceRegistrationFailure catch (e) {
      return e.reason == DeviceRegistrationFailureReason.forbidden ? DetachResult.forbidden : DetachResult.network;
    }
    await local?.wipe();
    try {
      await auth.signOut();
    } catch (_) {
      // Akun perangkat sudah dicabut di server; sesi yang tersisa tidak punya akses.
    }
    await store.clear();
    return DetachResult.detached;
  }
}
