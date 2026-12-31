import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/open_bill/open_bill.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/sales/order_rows.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/features/table_admin/table_admin_repository.dart';

const _pricing = OutletPricing(taxBps: 1000);
const _kopi = MenuItem(
  id: 'kopi',
  categoryId: 'minum',
  name: 'Es Kopi Susu',
  price: 18000,
  variants: [MenuVariant(id: 'reg', name: 'Regular', price: 18000), MenuVariant(id: 'lg', name: 'Large', price: 24000)],
  modifierGroups: [
    ModifierGroup(id: 'g', name: 'Extra', maxSelect: 2, options: [
      ModifierOption(id: 'shot', name: 'Extra shot', price: 5000),
    ]),
  ],
);
const _nasi = MenuItem(id: 'nasi', categoryId: 'makan', name: 'Nasi Goreng', price: 25000);

const _discount = ApprovedDiscount(
  discount: PercentDiscount(1000),
  reason: 'Promo member',
  approvedBy: 'u-bos',
  approverName: 'Sari',
);

void main() {
  group('isi bill tersimpan', () {
    test('baris (varian, modifier) dan diskon kembali utuh setelah disimpan sebagai JSON', () {
      final cart = CartCubit(pricing: _pricing)
        ..add(_kopi,
            variant: const MenuVariant(id: 'lg', name: 'Large', price: 24000),
            modifiers: const [ModifierOption(id: 'shot', name: 'Extra shot', price: 5000)])
        ..add(_nasi)
        ..add(_nasi)
        ..applyDiscount(_discount);
      final before = cart.state;

      final json = jsonDecode(jsonEncode(openBillContentToJson(lines: before.lines, discount: before.discount)))
          as Map<String, dynamic>;
      final restored = openBillContentFromJson(json);

      expect([for (final l in restored.lines) l.key], [for (final l in before.lines) l.key]);
      expect([for (final l in restored.lines) l.name], ['Es Kopi Susu (Large)', 'Nasi Goreng']);
      expect([for (final l in restored.lines) l.qty], [1, 2]);
      expect(restored.lines.first.unitPrice, 24000);
      expect(restored.lines.first.modifiers.single.price, 5000);
      expect(restored.discount?.dbType, 'percent');
      expect(restored.discount?.dbValue, 1000);
      expect(restored.discount?.approvedBy, 'u-bos');

      // Dibuka lagi di keranjang: total sama persis (OrderCalculator, bukan angka tersimpan).
      final again = CartCubit(pricing: _pricing)
        ..loadOpenBill(OpenBill(
          id: 'b-1',
          label: 'Meja 5',
          diningTableId: 't-5',
          orderType: OrderType.dineIn,
          lines: restored.lines,
          discount: restored.discount,
          grandTotal: before.totals.grandTotal,
          openedAt: DateTime(2026, 12, 31, 12),
        ));
      expect(again.state.totals.grandTotal, before.totals.grandTotal);
      expect(again.state.openBillId, 'b-1');
      expect(again.state.target?.label, 'Meja 5');
      expect(again.state.target?.diningTableId, 't-5');
      expect(again.state.discount?.reason, 'Promo member');

      // Tambah item ke bill: baris yang sama bertambah jumlahnya, bukan baris baru.
      again.increment(again.state.lines.last.key);
      expect(again.state.lines.last.qty, 3);

      cart.close();
      again.close();
    });

    test('kosongkan keranjang melepas meja dan bill yang dibuka', () {
      final cart = CartCubit(pricing: _pricing)
        ..setTarget(const BillTarget(label: 'Meja 2', diningTableId: 't-2'))
        ..add(_nasi);
      expect(cart.state.target?.label, 'Meja 2');
      cart.clear();
      expect(cart.state.target, isNull);
      expect(cart.state.openBillId, isNull);
      expect(cart.state.isEmpty, isTrue);
      cart.close();
    });
  });

  test('Order dari bill menyimpan meja di dining_table_id; bill bernama di note', () {
    final cart = CartCubit(pricing: _pricing)..add(_nasi);
    Map<String, Object?> orderRow(BillTarget target) => rowsForPaidOrder(
          order: PaidOrder(
            lines: cart.state.lines,
            orderType: OrderType.dineIn,
            pricing: _pricing,
            totals: cart.state.totals,
            tendered: 50000,
            target: target,
          ),
          orderId: 'o-1',
          receiptNo: 'R-1',
          tenantId: 't',
          outletId: 'o',
          deviceId: 'd',
          shiftId: 's',
          now: DateTime(2026, 12, 31),
          newId: () => 'x',
        ).first.values;
    final atTable = orderRow(const BillTarget(label: 'Meja 5', diningTableId: 't-5'));
    expect(atTable['dining_table_id'], 't-5');
    expect(atTable.containsKey('note'), isFalse);
    final named = orderRow(const BillTarget(label: 'Pak Budi'));
    expect(named.containsKey('dining_table_id'), isFalse);
    expect(named['note'], 'Bill: Pak Budi');
    cart.close();
  });

  test('meja diurutkan per area lalu nomor alami', () {
    final sorted = sortDiningTables(const [
      DiningTable(id: '10', name: 'Meja 10', areaName: 'Indoor'),
      DiningTable(id: 'bar', name: 'Bar 1'),
      DiningTable(id: '2', name: 'Meja 2', areaName: 'Indoor'),
      DiningTable(id: 't1', name: 'T1', areaName: 'Teras'),
    ]);
    expect([for (final t in sorted) t.id], ['2', '10', 't1', 'bar']);
  });

  test('nama bill wajib diisi dan tidak terlalu panjang', () {
    expect(validateBillName('  '), isNotNull);
    expect(validateBillName('Pak Budi'), isNull);
    expect(validateBillName('x' * 41), isNotNull);
  });

  group('kelola meja', () {
    test('tambah beberapa meja melewati nama yang sudah ada', () {
      expect(tableNamesInRange(prefix: 'Meja', from: 1, to: 4, existing: ['meja 2']), ['Meja 1', 'Meja 3', 'Meja 4']);
      expect(tableNamesInRange(prefix: '', from: 7, to: 8), ['7', '8']);
      expect(tableNamesInRange(prefix: 'Meja', from: 5, to: 4), isEmpty);
      expect(tableNamesInRange(prefix: 'Meja', from: 1, to: 60), isEmpty, reason: 'maksimal 50 sekaligus');
    });

    test('nama meja unik dan kursi 1–99', () {
      expect(validateTableName('Meja 1', taken: ['meja 1']), isNotNull);
      expect(validateTableName('Meja 1', taken: ['Meja 2']), isNull);
      expect(validateSeats('0'), isNotNull);
      expect(validateSeats('6'), isNull);
    });

    test('denah: meja di area terhapus tampil tanpa area; urutan alami', () {
      final layout = layoutFromRows(
        areas: [
          {'id': 'a-in', 'name': 'Indoor', 'sort_order': 1, 'deleted_at': null},
          {'id': 'a-old', 'name': 'Lama', 'sort_order': 2, 'deleted_at': '2026-12-30T00:00:00Z'},
        ],
        tables: [
          {'id': 't10', 'name': 'Meja 10', 'seats': 2, 'area_id': 'a-in', 'sort_order': 0, 'deleted_at': null},
          {'id': 't2', 'name': 'Meja 2', 'seats': 4, 'area_id': 'a-in', 'sort_order': 0, 'deleted_at': null},
          {'id': 't3', 'name': 'Meja 3', 'seats': 4, 'area_id': 'a-old', 'sort_order': 0, 'deleted_at': null},
          {'id': 'tx', 'name': 'Meja X', 'seats': 4, 'area_id': null, 'sort_order': 0, 'deleted_at': '2026-12-30'},
        ],
      );
      expect([for (final a in layout.areas) a.id], ['a-in']);
      final grouped = layout.tablesByArea();
      expect([for (final t in grouped['a-in']!) t.id], ['t2', 't10']);
      expect([for (final t in grouped[null]!) t.id], ['t3']);
    });
  });
}
