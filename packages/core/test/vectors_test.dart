// Seam yang disepakati: OrderCalculator.calculate() dan splitEqually().
// Semua kasus berasal dari test_vectors/*.json (sumber kebenaran, ADR-0003).
// Jalankan dari folder packages/core: `dart test`.
import 'dart:convert';
import 'dart:io';

import 'package:fnb_core/fnb_core.dart';
import 'package:test/test.dart';

typedef Json = Map<String, dynamic>;

List<Json> _cases(String file) {
  final decoded = jsonDecode(File('test_vectors/$file').readAsStringSync()) as Json;
  return (decoded['cases'] as List<dynamic>).cast<Json>();
}

Discount? _discount(Object? raw) {
  if (raw == null) return null;
  final d = raw as Json;
  return switch (d['type'] as String) {
    'percent' => PercentDiscount(d['bps'] as int),
    'amount' => AmountDiscount(d['amount'] as int),
    final other => throw ArgumentError('tipe diskon tidak dikenal: $other'),
  };
}

OutletPricing _pricing(Json s) => OutletPricing(
      taxBps: s['taxBps'] as int,
      pricesIncludeTax: s['pricesIncludeTax'] as bool,
      serviceChargeBps: s['serviceChargeBps'] as int,
      taxOnService: s['taxOnService'] as bool,
      roundingUnit: s['roundingUnit'] as int,
    );

OrderLineInput _line(Json l) => OrderLineInput(
      name: l['name'] as String,
      unitPrice: l['unitPrice'] as int,
      qty: l['qty'] as int,
      modifiers: [
        for (final m in (l['modifiers'] as List<dynamic>? ?? const []).cast<Json>())
          ModifierInput(name: m['name'] as String, price: m['price'] as int),
      ],
      lineDiscount: _discount(l['lineDiscount']),
    );

Json _toJson(OrderTotals t) => {
      'subtotal': t.subtotal,
      'orderDiscount': t.orderDiscount,
      'discountedSubtotal': t.discountedSubtotal,
      'serviceCharge': t.serviceCharge,
      'taxBase': t.taxBase,
      'tax': t.tax,
      'totalBeforeRounding': t.totalBeforeRounding,
      'rounding': t.rounding,
      'grandTotal': t.grandTotal,
      'lines': [
        for (final l in t.lines)
          {
            'gross': l.gross,
            'lineDiscount': l.lineDiscount,
            'orderDiscountShare': l.orderDiscountShare,
          },
      ],
    };

void main() {
  const calculator = OrderCalculator();

  group('OrderCalculator.calculate (order_totals.json)', () {
    for (final c in _cases('order_totals.json')) {
      test(c['name'] as String, () {
        OrderTotals run() => calculator.calculate(
              pricing: _pricing(c['settings'] as Json),
              lines: [for (final l in (c['lines'] as List<dynamic>).cast<Json>()) _line(l)],
              orderDiscount: _discount(c['orderDiscount']),
            );

        final expectedError = c['expectedError'] as String?;
        if (expectedError != null) {
          expect(
            run,
            throwsA(isA<CalculationException>().having((e) => e.code, 'code', expectedError)),
          );
        } else {
          expect(_toJson(run()), equals(c['expected']));
        }
      });
    }
  });

  group('splitEqually (split_equally.json)', () {
    for (final c in _cases('split_equally.json')) {
      test(c['name'] as String, () {
        List<int> run() => splitEqually(c['total'] as int, c['parts'] as int);

        final expectedError = c['expectedError'] as String?;
        if (expectedError != null) {
          expect(
            run,
            throwsA(isA<CalculationException>().having((e) => e.code, 'code', expectedError)),
          );
        } else {
          expect(run(), equals(c['expected']));
        }
      });
    }
  });

  group('shift_cash.json', () {
    for (final c in _cases('shift_cash.json')) {
      test(c['name'] as String, () {
        ShiftCash run() => calculateShiftCash(
              openingCash: c['openingCash'] as int,
              cashSales: c['cashSales'] as int,
              countedCash: c['countedCash'] as int,
            );
        final expectedError = c['expectedError'] as String?;
        if (expectedError != null) {
          expect(run, throwsA(isA<CalculationException>().having((e) => e.code, 'code', expectedError)));
        } else {
          final r = run();
          expect({
            'expectedCash': r.expectedCash,
            'countedCash': r.countedCash,
            'cashDifference': r.cashDifference,
          }, c['expected']);
        }
      });
    }
  });

  test('jumlah semua Baris Order setelah diskon sama dengan discountedSubtotal', () {
    // Sifat yang wajib berlaku untuk setiap order: diskon order tidak "hilang" atau "bertambah"
    // saat dibagi ke baris. Diperiksa di semua vectors yang berhasil dihitung.
    for (final c in _cases('order_totals.json').where((c) => c['expected'] != null)) {
      final totals = calculator.calculate(
        pricing: _pricing(c['settings'] as Json),
        lines: [for (final l in (c['lines'] as List<dynamic>).cast<Json>()) _line(l)],
        orderDiscount: _discount(c['orderDiscount']),
      );
      final sumNet = totals.lines.fold<int>(0, (a, l) => a + l.net);
      expect(sumNet, totals.discountedSubtotal, reason: c['name'] as String);
    }
  });
}
