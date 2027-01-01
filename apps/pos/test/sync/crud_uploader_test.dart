import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/sync/crud_uploader.dart';

/// Meniru perilaku server (migrasi 0003): order lunas menolak baris/pembayaran, bahkan kiriman ulang,
/// karena trigger berjalan sebelum pemeriksaan "id sudah ada".
class _FakeServer implements RemoteTables {
  final rows = <String, Map<String, Map<String, Object?>>>{};
  int? failAfter;
  int calls = 0;

  void _network() {
    calls++;
    if (failAfter != null && calls > failAfter!) throw Exception('sinyal putus');
  }

  Map<String, Map<String, Object?>> table(String t) => rows.putIfAbsent(t, () => {});

  @override
  Future<void> insertIfAbsent(String t, Map<String, Object?> row) async {
    _network();
    final orderId = row['order_id'];
    if (orderId != null && table('orders')[orderId]?['status'] != 'open') throw Exception('order_not_open');
    table(t).putIfAbsent(row['id']! as String, () => {...row});
  }

  @override
  Future<void> update(String t, String id, Map<String, Object?> changes) async {
    _network();
    final row = table(t)[id];
    if (row == null) throw StateError('tidak ada');
    if (row['status'] == 'paid' || row['status'] == 'cancelled') throw Exception('order_immutable');
    if (row['reject'] == true) throw Exception('ditolak server');
    if (row['status'] == 'closed') throw Exception('shift_immutable');
    row.addAll(changes);
  }

  @override
  Future<String?> statusOf(String t, String id) async {
    _network();
    final row = table(t)[id];
    return row == null ? null : '${row['status'] ?? ''}';
  }
}

const _order = <UploadOp>[
  (isUpdate: false, table: 'orders', id: 'o1', data: {'status': 'open', 'prices_include_tax': 0, 'tax_on_service': 1}),
  (isUpdate: false, table: 'order_lines', id: 'l1', data: {'order_id': 'o1'}),
  (isUpdate: false, table: 'payments', id: 'p1', data: {'order_id': 'o1', 'status': 'succeeded'}),
  (isUpdate: true, table: 'orders', id: 'o1', data: {'status': 'paid'}),
];

void main() {
  test('order terkirim lengkap; boolean SQLite 0/1 jadi true/false', () async {
    final server = _FakeServer();
    await uploadOps(_order, server);
    expect(server.table('orders')['o1']!['status'], 'paid');
    expect(server.table('orders')['o1']!['prices_include_tax'], false);
    expect(server.table('orders')['o1']!['tax_on_service'], true);
    expect(server.table('order_lines').keys, ['l1']);
    expect(server.table('payments').keys, ['p1']);
  });

  test('sinyal putus di titik mana pun lalu diulang → tetap satu order lunas, satu pembayaran', () async {
    for (var cut = 0; cut < _order.length; cut++) {
      final server = _FakeServer()..failAfter = cut;
      await expectLater(uploadOps(_order, server), throwsA(anything), reason: 'putus setelah $cut operasi');
      server.failAfter = null;
      await uploadOps(_order, server);
      expect(server.table('orders')['o1']!['status'], 'paid');
      expect(server.table('payments'), hasLength(1));
    }
  });

  test('semua sudah tersimpan tapi jawaban hilang → kiriman ulang dianggap berhasil', () async {
    final server = _FakeServer();
    await uploadOps(_order, server);
    await uploadOps(_order, server);
    expect(server.table('order_lines'), hasLength(1));
    expect(server.table('payments'), hasLength(1));
  });

  test('tutup shift terkirim dua kali → dianggap berhasil', () async {
    final server = _FakeServer();
    const ops = <UploadOp>[
      (isUpdate: false, table: 'shifts', id: 's1', data: {'status': 'open'}),
      (isUpdate: true, table: 'shifts', id: 's1', data: {'status': 'closed', 'counted_cash': 5}),
    ];
    await uploadOps(ops, server);
    await uploadOps(ops, server);
    expect(server.table('shifts')['s1']!['status'], 'closed');
  });

  test('penolakan sungguhan dilempar, bukan dibuang diam-diam', () async {
    final server = _FakeServer();
    await expectLater(
      uploadOps(const [(isUpdate: false, table: 'order_lines', id: 'x', data: {'order_id': 'tidak-ada'})], server),
      throwsA(anything),
    );
    await expectLater(
      uploadOps(const [(isUpdate: false, table: 'products', id: 'x', data: {})], server),
      throwsStateError,
    );
  });

  group('bill terbuka', () {
    const content = '{"v":1,"lines":[{"product_id":"nasi","qty":2}]}';

    test('isi bill (teks JSON di SQLite) dikirim sebagai objek JSON', () async {
      final server = _FakeServer();
      await uploadOps(const [
        (isUpdate: false, table: 'open_bills', id: 'b1', data: {'status': 'open', 'label': 'Meja 1', 'content': content}),
        (isUpdate: true, table: 'open_bills', id: 'b1', data: {'content': '{"v":1,"lines":[]}', 'grand_total': 0}),
      ], server);
      final bill = server.table('open_bills')['b1']!;
      expect(bill['content'], {'v': 1, 'lines': <Object?>[]});
      expect(bill['grand_total'], 0);
    });

    test('bayar bill: Order sampai lebih dulu, bill lunas menunjuk Order; kiriman ulang aman', () async {
      final server = _FakeServer();
      final ops = <UploadOp>[
        (isUpdate: false, table: 'open_bills', id: 'b1', data: {'status': 'open', 'content': content}),
        ..._order,
        (isUpdate: true, table: 'open_bills', id: 'b1', data: {'status': 'paid', 'paid_order_id': 'o1'}),
      ];
      for (var cut = 0; cut < ops.length; cut++) {
        final s = _FakeServer()..failAfter = cut;
        await expectLater(uploadOps(ops, s), throwsA(anything), reason: 'putus setelah $cut operasi');
        s.failAfter = null;
        await uploadOps(ops, s);
        expect(s.table('open_bills')['b1']!['status'], 'paid');
        expect(s.table('payments'), hasLength(1));
      }
      await uploadOps(ops, server);
      await uploadOps(ops, server);
      expect(server.table('open_bills')['b1']!['paid_order_id'], 'o1');
    });

    test('bill sudah dibayar/dibatalkan tablet lain: perubahan dilewati, Order sesudahnya tetap terkirim', () async {
      final server = _FakeServer();
      server.table('open_bills')['b1'] = {'id': 'b1', 'status': 'cancelled'};
      await uploadOps([
        (isUpdate: true, table: 'open_bills', id: 'b1', data: {'content': content}),
        ..._order,
      ], server);
      expect(server.table('open_bills')['b1']!['status'], 'cancelled');
      expect(server.table('orders')['o1']!['status'], 'paid');
    });

    test('bill masih terbuka tetapi ditolak server: dilempar, antrean tidak dibuang', () async {
      final server = _FakeServer();
      server.table('open_bills')['b1'] = {'id': 'b1', 'status': 'open', 'reject': true};
      await expectLater(
        uploadOps(const [(isUpdate: true, table: 'open_bills', id: 'b1', data: {'content': content})], server),
        throwsA(anything),
      );
    });
  });
}
