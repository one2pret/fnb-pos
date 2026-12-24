/// Operasi tulis dari antrean lokal. [isUpdate] false = baris baru.
typedef UploadOp = ({bool isUpdate, String table, String id, Map<String, Object?> data});

/// Sisi server yang dibutuhkan pengunggah; implementasi nyata memakai Supabase (RLS akun perangkat).
abstract interface class RemoteTables {
  /// Menyisipkan baris; tidak melakukan apa-apa bila `id` sudah ada.
  Future<void> insertIfAbsent(String table, Map<String, Object?> row);

  Future<void> update(String table, String id, Map<String, Object?> changes);

  /// Kolom `status` baris itu, `''` bila tabel tanpa status, atau null bila baris belum ada di server.
  Future<String?> statusOf(String table, String id);
}

/// Tabel yang boleh ditulis perangkat. Selain ini berarti bug, bukan data yang boleh dibuang diam-diam.
const uploadableTables = {
  'shifts', 'orders', 'order_lines', 'order_line_modifiers', 'payments', 'order_voids',
};

/// Tabel server yang punya kolom `status`.
const tablesWithStatus = {'shifts', 'orders', 'payments'};

const _booleanColumns = {
  'orders': {'prices_include_tax', 'tax_on_service'},
};

/// Mengirim operasi satu per satu sesuai urutan di perangkat.
///
/// Aman diulang: bila sinyal putus setelah server menyimpan tetapi sebelum jawaban sampai,
/// percobaan berikutnya mengenali baris yang sudah masuk. Penolakan sungguhan dilempar,
/// sehingga antrean TIDAK dihapus — transaksi tidak pernah hilang diam-diam.
Future<void> uploadOps(List<UploadOp> ops, RemoteTables remote) async {
  for (final op in ops) {
    if (!uploadableTables.contains(op.table)) {
      throw StateError('Tabel ${op.table} tidak boleh ditulis dari perangkat');
    }
    final data = _forServer(op.table, op.data);
    try {
      if (op.isUpdate) {
        await remote.update(op.table, op.id, data);
      } else {
        await remote.insertIfAbsent(op.table, {'id': op.id, ...data});
      }
    } catch (_) {
      // Trigger server menolak baris untuk order yang sudah lunas, termasuk kiriman ulang.
      final status = await remote.statusOf(op.table, op.id);
      final alreadyApplied = op.isUpdate ? status != null && status == data['status'] : status != null;
      if (!alreadyApplied) rethrow;
    }
  }
}

Map<String, Object?> _forServer(String table, Map<String, Object?> data) {
  final booleans = _booleanColumns[table] ?? const <String>{};
  return {
    for (final e in data.entries) e.key: booleans.contains(e.key) ? (e.value == 1 || e.value == true) : e.value,
  };
}
