import 'package:fnb_pos/sync/sync_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 8, 14, 30);

  test('belum pernah sinkron', () {
    expect(syncLabel(const SyncSnapshot(connected: true), now), 'Menyinkronkan menu…');
    expect(syncLabel(const SyncSnapshot(connected: false), now), 'Offline · menu belum pernah tersinkron');
  });

  test('online: baru saja / menit lalu', () {
    expect(syncLabel(SyncSnapshot(connected: true, lastSyncedAt: now.subtract(const Duration(seconds: 20))), now),
        'Tersinkron baru saja');
    expect(syncLabel(SyncSnapshot(connected: true, lastSyncedAt: now.subtract(const Duration(minutes: 5))), now),
        'Tersinkron 5 menit lalu');
  });

  test('transaksi yang belum terkirim disebutkan', () {
    expect(
      syncLabel(SyncSnapshot(connected: false, lastSyncedAt: now.subtract(const Duration(minutes: 5)), hasPendingUploads: true), now),
      'Offline · terakhir sinkron 5 menit lalu · ada transaksi belum terkirim',
    );
  });

  test('offline: tampil jam terakhir sinkron hari ini, atau hari lalu', () {
    expect(syncLabel(SyncSnapshot(connected: false, lastSyncedAt: DateTime(2026, 12, 8, 9, 5)), now),
        'Offline · terakhir sinkron pukul 09.05');
    expect(syncLabel(SyncSnapshot(connected: false, lastSyncedAt: DateTime(2026, 12, 6, 9, 5)), now),
        'Offline · terakhir sinkron 2 hari lalu');
  });
}
