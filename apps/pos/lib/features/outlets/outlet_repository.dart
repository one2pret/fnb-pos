import 'package:fnb_core/fnb_core.dart';

/// Cabang milik tenant user yang sedang login.
class Outlet {
  const Outlet({required this.id, required this.name, required this.pricing});

  final String id;
  final String name;

  /// Pengaturan hitung Cabang (PB1, service, pembulatan) dari tabel `outlets`.
  final OutletPricing pricing;

  /// Membaca satu baris tabel `outlets` (nama kolom = nama kolom SQL).
  factory Outlet.fromRow(Map<String, dynamic> row) {
    return Outlet(
      id: row['id'] as String,
      name: row['name'] as String,
      pricing: OutletPricing(
        taxBps: (row['tax_bps'] as num).toInt(),
        pricesIncludeTax: row['prices_include_tax'] as bool? ?? false,
        serviceChargeBps: (row['service_charge_bps'] as num?)?.toInt() ?? 0,
        taxOnService: row['tax_on_service'] as bool? ?? true,
        roundingUnit: (row['rounding_unit'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

class OutletLoadException implements Exception {
  const OutletLoadException();
}

/// Sumber daftar Cabang. Penyaringan per tenant dilakukan RLS di server (ADR-0004),
/// bukan oleh aplikasi — aplikasi tidak pernah mengirim tenant_id.
abstract interface class OutletRepository {
  /// Cabang aktif, urut nama. Melempar [OutletLoadException] bila gagal memuat.
  Future<List<Outlet>> fetchOutlets();
}

class InMemoryOutletRepository implements OutletRepository {
  InMemoryOutletRepository(this.outlets, {this.fail = false});

  List<Outlet> outlets;
  bool fail;

  @override
  Future<List<Outlet>> fetchOutlets() async {
    if (fail) throw const OutletLoadException();
    return List.unmodifiable(outlets);
  }
}
