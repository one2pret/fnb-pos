import 'package:fnb_core/fnb_core.dart';

/// Cabang milik tenant user yang sedang login.
class Outlet {
  const Outlet({required this.id, required this.tenantId, required this.name, required this.pricing});

  final String id;
  final String tenantId;
  final String name;

  /// Pengaturan hitung Cabang (PB1, service, pembulatan) dari tabel `outlets`.
  final OutletPricing pricing;

  /// Membaca satu baris tabel `outlets` (nama kolom = nama kolom SQL).
  factory Outlet.fromRow(Map<String, dynamic> row) {
    return Outlet(
      id: row['id'] as String,
      tenantId: row['tenant_id'] as String,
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

  /// Kebalikan [Outlet.fromRow]; dipakai untuk menyimpan Cabang terdaftar di perangkat.
  Map<String, Object> toRow() => {
        'id': id,
        'tenant_id': tenantId,
        'name': name,
        'tax_bps': pricing.taxBps,
        'prices_include_tax': pricing.pricesIncludeTax,
        'service_charge_bps': pricing.serviceChargeBps,
        'tax_on_service': pricing.taxOnService,
        'rounding_unit': pricing.roundingUnit,
      };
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
