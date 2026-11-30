/// Pengaturan hitung milik satu Cabang (kolom di tabel `outlets`).
class OutletPricing {
  const OutletPricing({
    required this.taxBps,
    this.pricesIncludeTax = false,
    this.serviceChargeBps = 0,
    this.taxOnService = true,
    this.roundingUnit = 0,
  });

  /// PB1 dalam basis poin.
  final int taxBps;

  /// `true` bila harga menu sudah termasuk PB1.
  final bool pricesIncludeTax;

  /// Service charge dalam basis poin.
  final int serviceChargeBps;

  /// `true` bila PB1 juga dikenakan atas service charge.
  final bool taxOnService;

  /// Satuan Pembulatan Grand Total (0 = tanpa pembulatan).
  final int roundingUnit;
}
