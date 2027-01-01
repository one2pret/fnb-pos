import 'package:fnb_core/fnb_core.dart';

import '../order/cart_cubit.dart';
import '../sales/sales_repository.dart';

typedef ReceiptModifier = ({String name, int price});

class ReceiptItem {
  const ReceiptItem({required this.name, required this.qty, required this.unitPrice, required this.gross, this.modifiers = const []});

  final String name;
  final int qty;

  /// Harga produk tanpa modifier; modifier dicetak di barisnya sendiri.
  final int unitPrice;

  /// Nilai baris termasuk modifier.
  final int gross;
  final List<ReceiptModifier> modifiers;
}

/// Isi struk satu Order, disalin saat dibayar. Mencetak ulang selalu memakai salinan ini, sehingga
/// perubahan harga, pajak, atau nama produk sesudahnya tidak mengubah struk lama.
/// Semua angka hasil packages/core (ADR-0003); kelas ini tidak menghitung uang.
class ReceiptData {
  const ReceiptData({
    required this.outletName,
    required this.receiptNo,
    required this.at,
    required this.orderType,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.serviceCharge,
    required this.tax,
    required this.taxBps,
    required this.pricesIncludeTax,
    required this.rounding,
    required this.grandTotal,
    required this.method,
    this.cashierName = '',
    this.tendered,
    this.change,
    this.discountLabel,
    this.tableLabel,
  });

  factory ReceiptData.fromOrder(
    PaidOrder order, {
    required String outletName,
    required String receiptNo,
    required DateTime at,
  }) {
    final t = order.totals;
    final tendered = order.method == PaymentMethod.cash ? order.tendered : null;
    return ReceiptData(
      outletName: outletName,
      receiptNo: receiptNo,
      at: at,
      cashierName: order.cashierName,
      orderType: order.orderType,
      tableLabel: order.target?.label,
      items: [
        for (final (i, l) in order.lines.indexed)
          ReceiptItem(
            name: l.name,
            qty: l.qty,
            unitPrice: l.unitPrice,
            gross: t.lines[i].gross,
            modifiers: [for (final m in l.modifiers) (name: m.name, price: m.price)],
          ),
      ],
      subtotal: t.subtotal,
      discount: t.orderDiscount,
      discountLabel: t.orderDiscount > 0 ? order.discount?.label : null,
      serviceCharge: t.serviceCharge,
      tax: t.tax,
      taxBps: order.pricing.taxBps,
      pricesIncludeTax: order.pricing.pricesIncludeTax,
      rounding: t.rounding,
      grandTotal: t.grandTotal,
      method: order.method,
      tendered: tendered,
      change: tendered == null ? null : calculateCashChange(amountDue: t.grandTotal, amountReceived: tendered).change,
    );
  }

  factory ReceiptData.fromJson(Map<String, dynamic> j) => ReceiptData(
        outletName: j['outlet'] as String,
        receiptNo: j['no'] as String,
        at: DateTime.parse(j['at'] as String),
        cashierName: j['cashier'] as String? ?? '',
        orderType: OrderType.values.byName(j['type'] as String),
        tableLabel: j['table'] as String?,
        items: [
          for (final i in (j['items'] as List).cast<Map<String, dynamic>>())
            ReceiptItem(
              name: i['name'] as String,
              qty: i['qty'] as int,
              unitPrice: i['unit'] as int,
              gross: i['gross'] as int,
              modifiers: [
                for (final m in (i['mods'] as List).cast<Map<String, dynamic>>())
                  (name: m['name'] as String, price: m['price'] as int),
              ],
            ),
        ],
        subtotal: j['subtotal'] as int,
        discount: j['discount'] as int,
        discountLabel: j['discount_label'] as String?,
        serviceCharge: j['service'] as int,
        tax: j['tax'] as int,
        taxBps: j['tax_bps'] as int,
        pricesIncludeTax: j['tax_included'] as bool,
        rounding: j['rounding'] as int,
        grandTotal: j['total'] as int,
        method: PaymentMethod.fromDb(j['method']),
        tendered: j['tendered'] as int?,
        change: j['change'] as int?,
      );

  final String outletName;
  final String receiptNo;
  final DateTime at;
  final String cashierName;
  final OrderType orderType;

  /// Meja ("Meja 5") atau nama bill; null untuk order tanpa meja dan struk lama.
  final String? tableLabel;
  final List<ReceiptItem> items;
  final int subtotal;
  final int discount;

  /// Mis. "Diskon 10%"; null pada struk lama atau diskon nominal tanpa label khusus.
  final String? discountLabel;
  final int serviceCharge;
  final int tax;
  final int taxBps;
  final bool pricesIncludeTax;
  final int rounding;
  final int grandTotal;
  final PaymentMethod method;
  final int? tendered;
  final int? change;

  Map<String, dynamic> toJson() => {
        'outlet': outletName,
        'no': receiptNo,
        'at': at.toUtc().toIso8601String(),
        'cashier': cashierName,
        'type': orderType.name,
        if (tableLabel != null) 'table': tableLabel,
        'items': [
          for (final i in items)
            {
              'name': i.name,
              'qty': i.qty,
              'unit': i.unitPrice,
              'gross': i.gross,
              'mods': [
                for (final m in i.modifiers) {'name': m.name, 'price': m.price},
              ],
            },
        ],
        'subtotal': subtotal,
        'discount': discount,
        if (discountLabel != null) 'discount_label': discountLabel,
        'service': serviceCharge,
        'tax': tax,
        'tax_bps': taxBps,
        'tax_included': pricesIncludeTax,
        'rounding': rounding,
        'total': grandTotal,
        'method': method.dbValue,
        'tendered': tendered,
        'change': change,
      };
}
