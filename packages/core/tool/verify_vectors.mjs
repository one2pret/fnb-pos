#!/usr/bin/env node
// Implementasi referensi kedua (Node) dari aturan di test_vectors/README.md.
// Tujuan: memastikan angka expected yang dihitung manual konsisten dengan aturan,
// dan menjadi contoh untuk klien non-Dart (ADR-0003). Bukan dipakai di produksi.
//
// Pakai: node packages/core/tool/verify_vectors.mjs

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const vectorsDir = join(here, '..', 'test_vectors');

class CalcError extends Error {}

const roundBps = (x, bps) => Math.floor((x * bps + 5000) / 10000);
const roundDiv = (num, den) => Math.floor((2 * num + den) / (2 * den));

function discountOf(base, d) {
  if (!d) return 0;
  if (d.type === 'percent') return Math.min(roundBps(base, d.bps), base);
  if (d.type === 'amount') return Math.min(d.amount, base);
  throw new CalcError('unknown_discount_type');
}

function allocate(amount, weights) {
  const total = weights.reduce((a, b) => a + b, 0);
  if (amount === 0 || total === 0) return weights.map(() => 0);
  const shares = weights.map((w) => Math.floor((amount * w) / total));
  const rema = weights.map((w, i) => ({ i, r: (amount * w) % total }));
  let left = amount - shares.reduce((a, b) => a + b, 0);
  rema.sort((a, b) => b.r - a.r || a.i - b.i);
  for (const { i } of rema) {
    if (left === 0) break;
    shares[i] += 1;
    left -= 1;
  }
  return shares;
}

function calculate({ settings: s, lines, orderDiscount }) {
  if (s.pricesIncludeTax && s.serviceChargeBps > 0) {
    throw new CalcError('service_charge_not_supported_with_inclusive_tax');
  }
  const out = lines.map((l) => {
    if (!Number.isInteger(l.qty) || l.qty <= 0) throw new CalcError('qty_must_be_positive');
    const unit = l.unitPrice + (l.modifiers ?? []).reduce((a, m) => a + m.price, 0);
    const gross = unit * l.qty;
    const lineDiscount = discountOf(gross, l.lineDiscount);
    return { gross, lineDiscount, net: gross - lineDiscount };
  });
  const subtotal = out.reduce((a, l) => a + l.net, 0);
  const od = discountOf(subtotal, orderDiscount);
  const shares = allocate(od, out.map((l) => l.net));
  const discounted = subtotal - od;

  let service, taxBase, tax, total;
  if (s.pricesIncludeTax) {
    service = 0;
    taxBase = roundDiv(discounted * 10000, 10000 + s.taxBps);
    tax = discounted - taxBase;
    total = discounted;
  } else {
    service = roundBps(discounted, s.serviceChargeBps);
    taxBase = discounted + (s.taxOnService ? service : 0);
    tax = roundBps(taxBase, s.taxBps);
    total = discounted + service + tax;
  }
  const unit = s.roundingUnit;
  const grand = unit > 0 ? Math.floor((total + Math.floor(unit / 2)) / unit) * unit : total;

  return {
    subtotal, orderDiscount: od, discountedSubtotal: discounted, serviceCharge: service,
    taxBase, tax, totalBeforeRounding: total, rounding: grand - total, grandTotal: grand,
    lines: out.map((l, i) => ({ gross: l.gross, lineDiscount: l.lineDiscount, orderDiscountShare: shares[i] })),
  };
}

function splitEqually(total, parts) {
  if (!Number.isInteger(parts) || parts <= 0) throw new CalcError('parts_must_be_positive');
  const base = Math.floor(total / parts);
  const rem = total - base * parts;
  return Array.from({ length: parts }, (_, i) => base + (i < rem ? 1 : 0));
}

function shiftCash({ openingCash, cashSales, countedCash }) {
  if (openingCash < 0 || cashSales < 0 || countedCash < 0) throw new CalcError('amount_must_not_be_negative');
  const expectedCash = openingCash + cashSales;
  return { expectedCash, countedCash, cashDifference: countedCash - expectedCash };
}

function run(file, fn) {
  const { cases } = JSON.parse(readFileSync(join(vectorsDir, file), 'utf8'));
  let failed = 0;
  for (const c of cases) {
    let actual;
    try {
      actual = fn(c);
    } catch (e) {
      if (!(e instanceof CalcError)) throw e;
      actual = { error: e.message };
    }
    const expected = c.expectedError ? { error: c.expectedError } : c.expected;
    const pass = JSON.stringify(actual) === JSON.stringify(expected);
    if (!pass) failed++;
    console.log(`${pass ? 'ok  ' : 'FAIL'} ${file} :: ${c.name}`);
    if (!pass) console.log('  expected', JSON.stringify(expected), '\n  actual  ', JSON.stringify(actual));
  }
  return failed;
}

const failed =
  run('order_totals.json', (c) => calculate(c)) +
  run('split_equally.json', (c) => splitEqually(c.total, c.parts)) +
  run('shift_cash.json', (c) => shiftCash(c));

if (failed) {
  console.error(`\n${failed} kasus gagal`);
  process.exit(1);
}
console.log('\nSemua vectors konsisten.');
