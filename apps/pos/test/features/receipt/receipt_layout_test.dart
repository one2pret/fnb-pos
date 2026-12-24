import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/receipt/receipt.dart';
import 'package:fnb_pos/features/receipt/receipt_layout.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';

const _telur = ModifierOption(id: 'telur', name: 'Telur', price: 4000);
const _sedang = ModifierOption(id: 'sedang', name: 'Sedang', price: 0);
const _geprek = MenuItem(
  id: 'g',
  categoryId: 'c',
  name: 'Ayam Geprek',
  price: 20000,
  modifierGroups: [
    ModifierGroup(id: 'x', name: 'Pilihan', maxSelect: 2, options: [_sedang, _telur]),
  ],
);

ReceiptData _receipt({PaymentMethod method = PaymentMethod.cash}) {
  const pricing = OutletPricing(taxBps: 1000, serviceChargeBps: 500, taxOnService: true, roundingUnit: 100);
  final cart = CartCubit(pricing: pricing)
    ..add(_geprek, modifiers: const [_sedang, _telur])
    ..add(_geprek, modifiers: const [_sedang, _telur])
    ..add(const MenuItem(id: 't', categoryId: 'c', name: 'Es Teh', price: 3500));
  addTearDown(cart.close);
  return ReceiptData.fromOrder(
    PaidOrder(
      lines: cart.state.lines,
      orderType: OrderType.takeaway,
      pricing: pricing,
      totals: cart.state.totals,
      method: method,
      tendered: method == PaymentMethod.cash ? 100000 : null,
      cashierName: 'Bambang',
    ),
    outletName: 'Kopi Senja · Dago',
    receiptNo: 'A1B2C3-20261224-0001',
    at: DateTime(2026, 12, 24, 9, 5),
  );
}

String _text(List<ReceiptLine> lines) => lines.map((l) => l.text).join('\n');

void main() {
  test('struk tunai 58 mm: isi dan kolom persis', () {
    // 2 × (20.000 + 4.000) + 3.500 = 51.500; service 5% 2.575; PB1 10% × 54.075 = 5.408 (dibulatkan)
    // → 59.483 → pembulatan Rp100 terdekat 59.500.
    expect(_text(layoutReceipt(_receipt())), '''
       Kopi Senja - Dago
--------------------------------
No   : A1B2C3-20261224-0001
Tgl  : 24/12/2026 09:05
Kasir: Bambang
Tipe : Takeaway
--------------------------------
Ayam Geprek
  + Sedang
  + Telur (+4.000)
  2 x 20.000              48.000
Es Teh
  1 x 3.500                3.500
--------------------------------
Subtotal                  51.500
Service                    2.575
PB1 10%                    5.408
Pembulatan                    17
TOTAL                   Rp59.500
--------------------------------
Tunai                    100.000
Kembalian                 40.500

          Terima kasih''');
  });

  test('QRIS tanpa uang diterima; salinan dan void ditandai jelas', () {
    final text = _text(layoutReceipt(_receipt(method: PaymentMethod.qrisStatic), copy: true, voidReason: 'salah input'));
    expect(text, contains('QRIS                      59.500'));
    expect(text, isNot(contains('Kembalian')));
    expect(text, contains('*** SALINAN ***'));
    expect(text, contains('*** VOID / BATAL ***'));
    expect(text, contains('Alasan: salah input'));
  });

  test('nama panjang turun baris, tidak ada baris melebihi kertas, angka tidak terpotong', () {
    final r = ReceiptData.fromJson({
      ..._receipt().toJson(),
      'outlet': 'Rumah Makan Padang Sederhana Cabang Bandung Dago',
      'items': [
        {
          'name': 'Paket Nasi Ayam Bakar Taliwang Komplit Superpedasss' * 2,
          'qty': 100,
          'unit': 1250000,
          'gross': 125000000,
          'mods': [
            {'name': 'Sambal matah ekstra pedas sekali dan lalapan', 'price': 0},
          ],
        },
      ],
    });
    final lines = layoutReceipt(r);
    for (final l in lines) {
      expect(l.text.length, lessThanOrEqualTo(receiptColumns58mm), reason: l.text);
    }
    expect(_text(lines), contains('  100 x 1.250.000    125.000.000'));
  });

  test('disimpan sebagai JSON lalu dibaca lagi: hasil cetak sama', () {
    final r = _receipt();
    final back = ReceiptData.fromJson(jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>);
    expect(_text(layoutReceipt(back)), _text(layoutReceipt(r)));
  });

  test('persen pajak dari basis poin', () {
    expect([1000, 1050, 1025, 1005, 0].map(formatBps), ['10%', '10,5%', '10,25%', '10,05%', '0%']);
  });
}
