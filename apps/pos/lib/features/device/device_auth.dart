import 'package:supabase_flutter/supabase_flutter.dart';

import 'device_registration.dart';

/// Login ke server memakai akun perangkat (ADR-0006), bukan akun owner.
abstract interface class DeviceAuth {
  /// Pastikan sesi aktif milik akun perangkat ini. Bila sesi lain (owner) masih ada,
  /// diganti. Melempar bila gagal; pemanggil boleh mengabaikan saat offline karena
  /// login PIN dan order tetap jalan tanpa server.
  Future<void> ensureSignedIn(DeviceCredentials credentials);

  /// Menghapus sesi akun perangkat (saat perangkat dilepas).
  Future<void> signOut();
}

class SupabaseDeviceAuth implements DeviceAuth {
  SupabaseDeviceAuth(this._client);

  final SupabaseClient _client;

  @override
  Future<void> ensureSignedIn(DeviceCredentials credentials) async {
    final current = _client.auth.currentUser;
    if (current != null && current.email == credentials.email) return;
    await _client.auth.signInWithPassword(email: credentials.email, password: credentials.password);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}

/// Untuk tes / mode demo.
class InMemoryDeviceAuth implements DeviceAuth {
  InMemoryDeviceAuth({this.offline = false});

  bool offline;
  String? signedInEmail;

  @override
  Future<void> ensureSignedIn(DeviceCredentials credentials) async {
    if (offline) throw Exception('offline');
    signedInEmail = credentials.email;
  }

  @override
  Future<void> signOut() async => signedInEmail = null;
}
