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
    if (row['status'] == 'paid') throw Exception('order_immutable');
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
}
