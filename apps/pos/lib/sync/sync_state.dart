/// Keadaan sinkron yang ditampilkan ke kasir ("terakhir sinkron").
class SyncSnapshot {
  const SyncSnapshot({required this.connected, this.lastSyncedAt, this.hasPendingUploads = false});

  final bool connected;
  final DateTime? lastSyncedAt;

  /// Ada transaksi di perangkat yang belum diterima server.
  final bool hasPendingUploads;
}

/// Selama ini setelah sambungan terputus, penanda berbunyi "Menyambung…", bukan "Offline".
///
/// Android memutus koneksi aplikasi yang berada di belakang layar. Saat kasir kembali, PowerSync
/// menyambung lagi dalam beberapa detik; itu bukan gangguan yang perlu ditampilkan merah.
const reconnectGrace = Duration(seconds: 10);

/// Teks penanda sinkron di layar order. [now] disuntikkan supaya bisa dites.
/// [reconnecting]: baru saja terputus (lihat [reconnectGrace]).
///
/// Transaksi yang belum terkirim disebut lebih dulu daripada waktu sinkron, supaya tidak terpotong di HP.
String syncLabel(SyncSnapshot s, DateTime now, {bool reconnecting = false}) {
  if (!s.hasPendingUploads) {
    return !s.connected && reconnecting ? 'Menyambung…' : _syncBase(s, now);
  }
  final state = s.connected ? 'Mengirim' : (reconnecting ? 'Menyambung…' : 'Offline');
  return '$state · ada transaksi belum terkirim';
}

String _syncBase(SyncSnapshot s, DateTime now) {
  final last = s.lastSyncedAt;
  if (last == null) {
    return s.connected ? 'Menyinkronkan menu…' : 'Offline · menu belum pernah tersinkron';
  }
  final ago = now.difference(last);
  final String when;
  if (ago.inSeconds < 60) {
    when = 'baru saja';
  } else if (ago.inMinutes < 60) {
    when = '${ago.inMinutes} menit lalu';
  } else if (ago.inHours < 24 && now.day == last.day) {
    String two(int v) => v.toString().padLeft(2, '0');
    final local = last.toLocal();
    when = 'pukul ${two(local.hour)}.${two(local.minute)}';
  } else {
    when = '${ago.inDays < 1 ? 1 : ago.inDays} hari lalu';
  }
  return s.connected ? 'Tersinkron $when' : 'Offline · terakhir sinkron $when';
}
