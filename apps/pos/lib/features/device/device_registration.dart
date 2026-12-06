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

/// Perangkat ini sudah terdaftar ke satu Cabang. Disimpan di perangkat supaya
/// saat aplikasi dibuka ulang langsung masuk ke Cabang ini tanpa login owner.
class DeviceRegistration {
  const DeviceRegistration({
    required this.deviceId,
    required this.deviceName,
    required this.mode,
    required this.outlet,
  });

  /// UUID baris `devices`, dibuat di perangkat.
  final String deviceId;
  final String deviceName;
  final DeviceMode mode;

  /// Salinan data Cabang (nama + pengaturan hitung) saat didaftarkan.
  final Outlet outlet;

  String encode() => jsonEncode({
        'v': 1,
        'device_id': deviceId,
        'device_name': deviceName,
        'mode': mode.dbValue,
        'outlet': outlet.toRow(),
      });

  /// null bila data rusak / format lama — perangkat dianggap belum terdaftar.
  static DeviceRegistration? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DeviceRegistration(
        deviceId: map['device_id'] as String,
        deviceName: map['device_name'] as String,
        mode: DeviceMode.fromDb(map['mode'] as String),
        outlet: Outlet.fromRow(Map<String, dynamic>.from(map['outlet'] as Map)),
      );
    } catch (_) {
      return null;
    }
  }
}
