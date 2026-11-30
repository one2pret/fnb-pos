/// Kasir yang boleh masuk di Perangkat ini (Keanggotaan aktif di Cabang perangkat).
class Cashier {
  const Cashier({required this.userId, required this.name, required this.roleLabel});

  final String userId;
  final String name;

  /// Label peran untuk UI, mis. "Kasir" atau "Manager".
  final String roleLabel;
}

/// Sumber daftar kasir. Implementasi nyata membaca SQLite lokal (PowerSync) — tiket #8.
abstract interface class CashierDirectory {
  Future<List<Cashier>> cashiersForThisDevice();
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
  Future<List<Cashier>> cashiersForThisDevice() async => cashiers;
}

/// PIN polos di memori, hanya untuk pengembangan dan tes.
class InMemoryPinVerifier implements PinVerifier {
  const InMemoryPinVerifier(this.pinsByUserId);

  final Map<String, String> pinsByUserId;

  @override
  Future<bool> verify(String userId, String pin) async => pinsByUserId[userId] == pin;
}
