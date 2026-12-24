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

  /// Ditolak: akun bukan owner/manager Cabang ini.
  forbidden,

  /// Sesi owner sudah habis; harus login ulang.
  sessionExpired,

  /// Perangkat dengan ID ini sudah pernah dicabut.
  deviceRevoked,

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

/// Mendaftarkan perangkat di server dan menerima akun login khusus perangkat (ADR-0006).
abstract interface class DeviceRegistry {
  /// Melempar [DeviceRegistrationFailure] bila gagal.
  /// Aman dipanggil ulang dengan [deviceId] yang sama (mis. koneksi putus setelah berhasil):
  /// server memberi password baru untuk akun perangkat yang sama.
  Future<DeviceCredentials> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  });
}

/// Mencabut perangkat di server: jatah kuota kembali dan akun perangkat langsung kehilangan akses.
abstract interface class DeviceRevoker {
  /// Melempar [DeviceRegistrationFailure] bila gagal. Aman diulang.
  Future<void> revoke(String deviceId);
}

/// RLS hanya mengizinkan owner/manager Cabang perangkat itu.
class SupabaseDeviceRevoker implements DeviceRevoker {
  SupabaseDeviceRevoker(this._client);

  final SupabaseClient _client;

  @override
  Future<void> revoke(String deviceId) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _client.from('devices').update({'is_active': false}).eq('id', deviceId).select('id');
    } on PostgrestException catch (e) {
      throw DeviceRegistrationFailure(reasonForDeviceError(code: e.code, message: e.message));
    } catch (_) {
      throw const DeviceRegistrationFailure(DeviceRegistrationFailureReason.network);
    }
    // Ditolak RLS tidak menghasilkan galat, hanya 0 baris.
    if (rows.isEmpty) throw const DeviceRegistrationFailure(DeviceRegistrationFailureReason.forbidden);
  }
}

/// Untuk tes.
class InMemoryDeviceRevoker implements DeviceRevoker {
  DeviceRegistrationFailureReason? failWith;
  final List<String> revoked = [];

  @override
  Future<void> revoke(String deviceId) async {
    if (failWith case final reason?) throw DeviceRegistrationFailure(reason);
    revoked.add(deviceId);
  }
}

/// Memanggil Edge Function `register-device` dengan sesi owner/manager yang sedang login.
/// Aplikasi tidak lagi menulis tabel `devices` langsung.
class SupabaseDeviceRegistry implements DeviceRegistry {
  SupabaseDeviceRegistry(this._client);

  final SupabaseClient _client;

  @override
  Future<DeviceCredentials> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  }) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke('register-device', body: {
        'device_id': deviceId,
        'tenant_id': outlet.tenantId,
        'outlet_id': outlet.id,
        'name': name,
        'mode': mode.dbValue,
      });
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      throw DeviceRegistrationFailure(reasonForDeviceError(message: code ?? '${e.status}'));
    } catch (_) {
      throw const DeviceRegistrationFailure(DeviceRegistrationFailureReason.network);
    }
    final credentials = DeviceCredentials.fromResponse(response.data);
    if (credentials == null) {
      throw const DeviceRegistrationFailure(DeviceRegistrationFailureReason.unknown);
    }
    return credentials;
  }
}

/// Memetakan kode galat dari `register-device` (atau pesan database) ke alasan yang dipahami layar.
DeviceRegistrationFailureReason reasonForDeviceError({String? code, String? message}) {
  final m = message ?? '';
  if (m.contains('quota_exceeded:devices')) return DeviceRegistrationFailureReason.quotaExceeded;
  if (m.contains('subscription_inactive:grace')) return DeviceRegistrationFailureReason.subscriptionGrace;
  if (m.contains('subscription_inactive')) return DeviceRegistrationFailureReason.subscriptionSuspended;
  if (m == 'unauthorized' || m == '401') return DeviceRegistrationFailureReason.sessionExpired;
  if (m == 'device_revoked') return DeviceRegistrationFailureReason.deviceRevoked;
  if (m == 'forbidden' || m == '403' || code == '42501' || m.contains('row-level security')) {
    return DeviceRegistrationFailureReason.forbidden;
  }
  return DeviceRegistrationFailureReason.unknown;
}

/// Untuk tes / mode demo.
class InMemoryDeviceRegistry implements DeviceRegistry {
  InMemoryDeviceRegistry({this.failWith});

  DeviceRegistrationFailureReason? failWith;
  final Map<String, ({String outletId, String name, DeviceMode mode})> devices = {};

  @override
  Future<DeviceCredentials> register({
    required String deviceId,
    required Outlet outlet,
    required String name,
    required DeviceMode mode,
  }) async {
    final forced = failWith;
    if (forced != null) throw DeviceRegistrationFailure(forced);
    devices[deviceId] = (outletId: outlet.id, name: name, mode: mode);
    return DeviceCredentials(email: 'device-$deviceId@devices.invalid', password: 'pw-$deviceId');
  }
}
