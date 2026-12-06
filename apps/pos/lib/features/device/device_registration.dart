import 'dart:convert';

import '../outlets/outlet_repository.dart';

/// Mode perangkat; nilainya sama dengan enum SQL `public.device_mode`.
enum DeviceMode {
  pos('pos', 'Kasir'),
  kds('kds', 'Dapur (KDS)');

  const DeviceMode(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static DeviceMode fromDb(String value) =>
      DeviceMode.values.firstWhere((m) => m.dbValue == value, orElse: () => DeviceMode.pos);
}

/// Akun login khusus perangkat (ADR-0006). Diberikan server satu kali saat pendaftaran,
/// hanya disimpan terenkripsi di perangkat.
class DeviceCredentials {
  const DeviceCredentials({required this.email, required this.password});

  final String email;
  final String password;

  /// Dari respons `register-device`; null bila bentuknya tidak sesuai.
  static DeviceCredentials? fromResponse(Object? data) {
    if (data is! Map) return null;
    final email = data['email'];
    final password = data['password'];
    if (email is! String || password is! String || email.isEmpty || password.isEmpty) return null;
    return DeviceCredentials(email: email, password: password);
  }
}

/// Perangkat ini sudah terdaftar ke satu Cabang. Disimpan di perangkat supaya
/// saat aplikasi dibuka ulang langsung masuk ke Cabang ini tanpa login owner.
class DeviceRegistration {
  const DeviceRegistration({
    required this.deviceId,
    required this.deviceName,
    required this.mode,
    required this.outlet,
    this.credentials,
  });

  /// UUID baris `devices`, dibuat di perangkat.
  final String deviceId;
  final String deviceName;
  final DeviceMode mode;

  /// Salinan data Cabang (nama + pengaturan hitung) saat didaftarkan.
  final Outlet outlet;

  /// Akun login perangkat. null = pendaftaran lama (sebelum ADR-0006) → perlu daftar ulang.
  final DeviceCredentials? credentials;

  String encode() => jsonEncode({
        'v': 2,
        'device_id': deviceId,
        'device_name': deviceName,
        'mode': mode.dbValue,
        'outlet': outlet.toRow(),
        if (credentials != null) 'email': credentials!.email,
        if (credentials != null) 'password': credentials!.password,
      });

  /// null bila data rusak — perangkat dianggap belum terdaftar.
  static DeviceRegistration? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DeviceRegistration(
        deviceId: map['device_id'] as String,
        deviceName: map['device_name'] as String,
        mode: DeviceMode.fromDb(map['mode'] as String),
        outlet: Outlet.fromRow(Map<String, dynamic>.from(map['outlet'] as Map)),
        credentials: DeviceCredentials.fromResponse(map),
      );
    } catch (_) {
      return null;
    }
  }
}
