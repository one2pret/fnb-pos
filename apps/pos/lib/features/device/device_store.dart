import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'device_registration.dart';

/// Tempat menyimpan status "perangkat ini terdaftar ke Cabang X" di perangkat.
abstract interface class DeviceRegistrationStore {
  Future<DeviceRegistration?> load();
  Future<void> save(DeviceRegistration registration);
  Future<void> clear();
}

/// Disimpan terenkripsi oleh sistem: Android Keystore di tablet,
/// WebCrypto di browser (preview).
class SecureDeviceRegistrationStore implements DeviceRegistrationStore {
  SecureDeviceRegistrationStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'device_registration';
  final FlutterSecureStorage _storage;

  @override
  Future<DeviceRegistration?> load() async {
    try {
      return DeviceRegistration.decode(await _storage.read(key: _key));
    } catch (_) {
      // Penyimpanan tidak bisa dibaca (mis. data lama tidak cocok kunci) → daftar ulang.
      return null;
    }
  }

  @override
  Future<void> save(DeviceRegistration registration) =>
      _storage.write(key: _key, value: registration.encode());

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class InMemoryDeviceRegistrationStore implements DeviceRegistrationStore {
  InMemoryDeviceRegistrationStore([this.saved]);

  DeviceRegistration? saved;

  @override
  Future<DeviceRegistration?> load() async => saved;

  @override
  Future<void> save(DeviceRegistration registration) async => saved = registration;

  @override
  Future<void> clear() async => saved = null;
}
