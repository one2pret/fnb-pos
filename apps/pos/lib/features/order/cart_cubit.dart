import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';

import '../open_bill/open_bill.dart';
import '../receipt/receipt_layout.dart' show formatBps;
import 'menu_repository.dart';

enum OrderType { dineIn, takeaway }

/// Satu Baris Order di keranjang.
class CartLine {
  const CartLine({required this.item, required this.qty, this.modifiers = const [], this.variant});

  final MenuItem item;
  final int qty;
  final List<ModifierOption> modifiers;

  /// Varian terpilih; wajib bila Produk punya varian, null bila tidak.
  final MenuVariant? variant;

  /// Nama yang dicetak dan disimpan di Baris Order, mis. "Es Kopi Susu (Large)".
  String get name => variant == null ? item.name : '${item.name} (${variant!.name})';

  /// Harga satuan sebelum modifier: harga varian bila ada, selain itu harga Produk.
  int get unitPrice => variant?.price ?? item.price;

  /// Identitas baris: produk yang sama dengan varian/modifier berbeda = baris berbeda.
  /// Tanpa varian dan modifier, kuncinya sama dengan id produk.
  String get key {
    final v = variant;
    final base = v == null ? item.id : '${item.id}@${v.id}';
    if (modifiers.isEmpty) return base;
    final ids = modifiers.map((m) => m.id).toList()..sort();
    return '$base|${ids.join(',')}';
  }

  CartLine withQty(int qty) => CartLine(item: item, qty: qty, modifiers: modifiers, variant: variant);
}

/// Diskon Order yang sudah disetujui manager dengan PIN (spesifikasi: diskon manual dengan PIN manager).
class ApprovedDiscount {
  const ApprovedDiscount({
    required this.discount,
    required this.reason,
    required this.approvedBy,
    required this.approverName,
  });

  /// Persen (basis poin) atau nominal rupiah; besarnya dihitung [OrderCalculator].
  final Discount discount;

  /// Alasan yang diisi kasir, mis. "Promo member".
  final String reason;

  /// user id manager yang memasukkan PIN; disimpan di `orders.discount_approved_by`.
  final String approvedBy;
  final String approverName;

  /// Kolom `orders.order_discount_type`.
  String get dbType => switch (discount) { PercentDiscount() => 'percent', AmountDiscount() => 'amount' };

  /// Kolom `orders.order_discount_value`: basis poin untuk persen, rupiah untuk nominal.
  int get dbValue => switch (discount) { PercentDiscount(:final bps) => bps, AmountDiscount(:final amount) => amount };

  /// Label di keranjang dan struk, mis. "Diskon 10%" atau "Diskon".
  String get label => switch (discount) {
        PercentDiscount(:final bps) => 'Diskon ${formatBps(bps)}',
        AmountDiscount() => 'Diskon',
      };
}

/// Meja (atau nama bebas) tempat Order di keranjang akan diikat.
class BillTarget {
  const BillTarget({required this.label, this.diningTableId});

  BillTarget.table(DiningTable table)
      : label = table.name,
        diningTableId = table.id;

  /// "Meja 5" atau nama pelanggan.
  final String label;

  /// null = bill bernama tanpa meja.
  final String? diningTableId;
}

class CartState {
  const CartState({
    required this.lines,
    required this.orderType,
    required this.totals,
    required this.pricing,
    this.discount,
    this.target,
    this.openBillId,
  });

  final List<CartLine> lines;
  final OrderType orderType;

  /// Selalu hasil [OrderCalculator] — UI tidak pernah menghitung uang sendiri (ADR-0003).
  final OrderTotals totals;

  /// Pengaturan hitung yang menghasilkan [totals]; disalin ke Order saat disimpan.
  final OutletPricing pricing;

  /// Diskon Order yang sedang berlaku; null = tanpa diskon. Besarnya ada di [OrderTotals.orderDiscount].
  final ApprovedDiscount? discount;

  /// Meja/nama bill terpilih; null = belum dipilih.
  final BillTarget? target;

  /// Bill terbuka yang sedang dibuka di keranjang; null = order baru.
  final String? openBillId;

  bool get isEmpty => lines.isEmpty;
}

/// Keranjang order di layar kasir. Setiap perubahan menghitung ulang total lewat packages/core.
class CartCubit extends Cubit<CartState> {
  /// [pricingUpdates]: pengaturan Cabang terbaru dari sinkron. Keranjang berjalan dihitung ulang;
  /// Order yang sudah di layar bayar tidak berubah karena memakai [CartState] saat dibuka.
  CartCubit({
    required OutletPricing pricing,
    Stream<OutletPricing>? pricingUpdates,
    OrderCalculator calculator = const OrderCalculator(),
  })  : _pricing = pricing,
        _calculator = calculator,
        super(CartState(
          lines: const [],
          orderType: OrderType.dineIn,
          totals: calculator.calculate(pricing: pricing, lines: const []),
          pricing: pricing,
        )) {
    _updates = pricingUpdates?.listen(
      (next) {
        _pricing = next;
        _emitWith(state.lines);
      },
      // Gagal dibaca: tetap memakai pengaturan terakhir yang diketahui.
      onError: (Object _) {},
    );
  }

  OutletPricing _pricing;
  ApprovedDiscount? _discount;
  BillTarget? _target;
  String? _openBillId;
  StreamSubscription<OutletPricing>? _updates;

  @override
  Future<void> close() async {
    await _updates?.cancel();
    return super.close();
  }

  final OrderCalculator _calculator;

  /// Menambah satu unit. Melempar [ArgumentError] bila [modifiers] tidak memenuhi
  /// aturan grup modifier Produk (mis. level pedas wajib belum dipilih), atau bila
  /// [variant] tidak sah (Produk bervarian wajib memakai tepat satu variannya).
  void add(MenuItem item, {List<ModifierOption> modifiers = const [], MenuVariant? variant}) {
    if (item.soldOut) return;
    if (!item.acceptsVariant(variant)) {
      throw ArgumentError('Varian tidak sah untuk ${item.name}');
    }
    if (!item.acceptsSelection({for (final m in modifiers) m.id})) {
      throw ArgumentError('Pilihan modifier tidak memenuhi aturan grup untuk ${item.name}');
    }
    final line = CartLine(item: item, qty: 1, modifiers: List.unmodifiable(modifiers), variant: variant);
    final lines = [...state.lines];
    final index = lines.indexWhere((l) => l.key == line.key);
    if (index >= 0) {
      lines[index] = lines[index].withQty(lines[index].qty + 1);
    } else {
      lines.add(line);
    }
    _emitWith(lines);
  }

  /// [lineKey] = [CartLine.key].
  void increment(String lineKey) {
    _emitWith([
      for (final l in state.lines) l.key == lineKey ? l.withQty(l.qty + 1) : l,
    ]);
  }

  /// Mengurangi jumlah; baris dihapus bila jumlahnya menjadi 0.
  void decrement(String lineKey) {
    _emitWith([
      for (final l in state.lines)
        if (l.key != lineKey)
          l
        else if (l.qty > 1)
          l.withQty(l.qty - 1),
    ]);
  }

  void setOrderType(OrderType type) => _emitState(orderType: type);

  /// Memilih meja atau nama bill. Bisa diganti kapan saja sebelum bill disimpan atau dibayar
  /// (termasuk memindah bill terbuka ke meja lain).
  void setTarget(BillTarget target) {
    _target = target;
    _emitState();
  }

  void clearTarget() {
    _target = null;
    _emitState();
  }

  /// Membuka bill terbuka di keranjang: isi, diskon, dan mejanya. Item baru bisa ditambahkan lalu
  /// bill disimpan lagi atau dibayar.
  void loadOpenBill(OpenBill bill) {
    _openBillId = bill.id;
    _target = BillTarget(label: bill.label, diningTableId: bill.diningTableId);
    _discount = bill.discount;
    _emitWith(bill.lines, orderType: bill.orderType);
  }

  /// Memasang Diskon Order yang sudah disetujui manager. Diskon persen ikut menyesuaikan saat
  /// isi keranjang berubah; diskon nominal tidak pernah melebihi Subtotal (packages/core).
  /// Diabaikan bila keranjang kosong.
  void applyDiscount(ApprovedDiscount discount) {
    if (state.isEmpty) return;
    _discount = discount;
    _emitWith(state.lines);
  }

  /// Membatalkan diskon sebelum bayar. Tidak perlu PIN karena harga kembali normal.
  void removeDiscount() {
    _discount = null;
    _emitWith(state.lines);
  }

  /// Mengosongkan keranjang, termasuk diskon, meja, dan bill yang sedang dibuka.
  /// Bill yang sudah tersimpan tidak berubah.
  void clear() {
    _target = null;
    _openBillId = null;
    _emitWith(const []);
  }

  void _emitState({OrderType? orderType}) {
    emit(CartState(
      lines: state.lines,
      orderType: orderType ?? state.orderType,
      totals: state.totals,
      pricing: state.pricing,
      discount: state.discount,
      target: _target,
      openBillId: _openBillId,
    ));
  }

  void _emitWith(List<CartLine> lines, {OrderType? orderType}) {
    // Order berikutnya tidak boleh mewarisi diskon order sebelumnya.
    if (lines.isEmpty) _discount = null;
    final totals = _calculator.calculate(
      pricing: _pricing,
      orderDiscount: _discount?.discount,
      lines: [
        for (final l in lines) OrderLineInput(
            name: l.name,
            unitPrice: l.unitPrice,
            qty: l.qty,
            modifiers: [for (final m in l.modifiers) ModifierInput(name: m.name, price: m.price)],
          ),
      ],
    );
    emit(CartState(
      lines: List.unmodifiable(lines),
      orderType: orderType ?? state.orderType,
      totals: totals,
      pricing: _pricing,
      discount: _discount,
      target: _target,
      openBillId: _openBillId,
    ));
  }
}
