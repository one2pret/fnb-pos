import 'pin_hash.dart';

/// Kasir yang boleh masuk di Perangkat ini (Keanggotaan aktif di Cabang perangkat).
class Cashier {
  const Cashier({required this.userId, required this.name, required this.roleLabel});

  final String userId;
  final String name;

  /// Label peran untuk UI, mis. "Kasir" atau "Manager".
  final String roleLabel;

  /// Boleh menyetujui void.
  bool get canApprove => roleLabel == managerRoleLabel;
}

/// Label peran manager di layar PIN.
const managerRoleLabel = 'Manager';

/// Sumber daftar kasir. Implementasi nyata membaca SQLite lokal (PowerSync) — tiket #8.
abstract interface class CashierDirectory {
  /// Daftar terkini, lalu daftar baru setiap kali data staf berubah. Perangkat yang baru
  /// didaftarkan mulai dari daftar kosong sampai sinkron pertama selesai.
  Stream<List<Cashier>> watchCashiers();
}

/// Memeriksa PIN secara offline. Implementasi nyata membandingkan hash PIN
/// dari Keanggotaan yang tersinkron — algoritma hash masih keputusan terbuka (#8).
abstract interface class PinVerifier {
  Future<bool> verify(String userId, String pin);
}

/// Data contoh untuk pengembangan dan tes. Bukan untuk produksi.
class InMemoryCashierDirectory implements CashierDirectory {
  const InMemoryCashierDirectory(this.cashiers);

  final List<Cashier> cashiers;

  @override
  Stream<List<Cashier>> watchCashiers() => Stream.value(cashiers);
}

/// PIN polos di memori, hanya untuk pengembangan dan tes.
class InMemoryPinVerifier implements PinVerifier {
  const InMemoryPinVerifier(this.pinsByUserId);

  final Map<String, String> pinsByUserId;

  @override
  Future<bool> verify(String userId, String pin) async => pinsByUserId[userId] == pin;
}

/// Verifikasi PIN sungguhan (ADR-0005): membandingkan dengan hash Argon2id yang
/// tersinkron dari `memberships.pin_hash`, murni offline — tidak ada panggilan jaringan.
/// [pinHashByUserId] datang dari baris Keanggotaan yang disinkron PowerSync (#8 lanjutan).
class Argon2PinVerifier implements PinVerifier {
  const Argon2PinVerifier(this.pinHashByUserId);

  final Map<String, String> pinHashByUserId;

  @override
  Future<bool> verify(String userId, String pin) async {
    final hash = pinHashByUserId[userId];
    if (hash == null) return false;
    return verifyPinHash(pin, hash);
  }
}

/// Staf ini terkunci sementara karena terlalu banyak PIN salah.
class PinLockedException implements Exception {
  const PinLockedException(this.until);
  final DateTime until;
}
