import 'package:supabase_flutter/supabase_flutter.dart';

import '../outlets/outlet_repository.dart';
import 'device_registration.dart';

enum DeviceRegistrationFailureReason {
  /// `quota_exceeded:devices` — jumlah perangkat sudah mencapai batas paket.
  quotaExceeded,

  /// `subscription_inactive:grace` — langganan dalam masa tenggang.
  subscriptionGrace,

  /// `subscription_inactive:suspended` — langganan dihentikan sementara.
  subscriptionSuspended,

  /// Ditolak RLS: akun bukan owner/manager Cabang ini.
  forbidden,

  /// Server tidak bisa dihubungi.
  network,

  unknown,
}

class DeviceRegistrationFailure implements Exception {
  const DeviceRegistrationFailure(this.reason);
  final DeviceRegistrationFailureReason reason;

  @override
  String toString() => 'DeviceRegistrationFailure($reason)';
}

/// Mencatat perangkat ke tabel `devices` di server.
abstract interface class DeviceRegistry {
  /// Melempar [DeviceRegistrationFailure] bila gagal.
  /// Aman dipanggil ulang dengan [deviceId] yang sama (mis. koneksi putus setelah berhasil).
  Future<void> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  });
}

class SupabaseDeviceRegistry implements DeviceRegistry {
  SupabaseDeviceRegistry(this._client);

  final SupabaseClient _client;

  @override
  Future<void> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  }) async {
    try {
      await _client.from('devices').insert({
        'id': deviceId,
        'tenant_id': outlet.tenantId,
        'outlet_id': outlet.id,
        'name': name,
        'mode': mode.dbValue,
        'registered_by': _client.auth.currentUser?.id,
      });
    } on PostgrestException catch (e) {
      // Percobaan sebelumnya ternyata sudah tersimpan (respons hilang di jalan).
      if (e.code == '23505' && e.message.contains('devices_pkey')) return;
      throw DeviceRegistrationFailure(reasonForDeviceError(code: e.code, message: e.message));
    } catch (_) {
      throw const DeviceRegistrationFailure(DeviceRegistrationFailureReason.network);
    }
  }
}

/// Memetakan error database (trigger kuota, RLS) ke alasan yang dipahami layar.
DeviceRegistrationFailureReason reasonForDeviceError({String? code, String? message}) {
  final m = message ?? '';
  if (m.contains('quota_exceeded:devices')) return DeviceRegistrationFailureReason.quotaExceeded;
  if (m.contains('subscription_inactive:grace')) return DeviceRegistrationFailureReason.subscriptionGrace;
  if (m.contains('subscription_inactive')) return DeviceRegistrationFailureReason.subscriptionSuspended;
  if (code == '42501' || m.contains('row-level security')) return DeviceRegistrationFailureReason.forbidden;
  return DeviceRegistrationFailureReason.unknown;
}

/// Untuk tes / mode demo.
class InMemoryDeviceRegistry implements DeviceRegistry {
  InMemoryDeviceRegistry({this.failWith});

  DeviceRegistrationFailureReason? failWith;
  final Map<String, ({String outletId, String name, DeviceMode mode})> devices = {};

  @override
  Future<void> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  }) async {
    final forced = failWith;
    if (forced != null) throw DeviceRegistrationFailure(forced);
    devices[deviceId] = (outletId: outlet.id, name: name, mode: mode);
  }
}
