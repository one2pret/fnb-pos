/// Keadaan sinkron yang ditampilkan ke kasir ("terakhir sinkron").
class SyncSnapshot {
  const SyncSnapshot({required this.connected, this.lastSyncedAt, this.hasPendingUploads = false});

  final bool connected;
  final DateTime? lastSyncedAt;

  /// Ada transaksi di perangkat yang belum diterima server.
  final bool hasPendingUploads;
}

/// Teks penanda sinkron di layar order. [now] disuntikkan supaya bisa dites.
String syncLabel(SyncSnapshot s, DateTime now) {
  final base = _syncBase(s, now);
  return s.hasPendingUploads ? '$base · ada transaksi belum terkirim' : base;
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
