import 'package:powersync/powersync.dart';

import '../features/pin_login/pin_hash.dart';
import '../features/pin_login/pin_login_repository.dart';

/// Peran yang boleh login di layar kasir. Staf dapur memakai perangkat KDS.
const _posRoles = {'cashier': 'Kasir', 'manager': managerRoleLabel};

/// Menyusun daftar "Siapa yang bertugas?" dari baris tersinkron.
/// Sinkron hanya mengirim staf Cabang perangkat ini, jadi tidak perlu filter Cabang.
/// Staf tanpa PIN tidak ditampilkan (belum bisa login); urut nama.
List<Cashier> cashiersFromRows(
  List<Map<String, Object?>> memberships,
  List<Map<String, Object?>> profiles,
) {
  final nameOf = {for (final p in profiles) '${p['id']}': '${p['full_name'] ?? ''}'.trim()};
  final result = <Cashier>[];
  final seen = <String>{};
  for (final m in memberships) {
    final role = '${m['role']}';
    final label = _posRoles[role];
    final active = m['is_active'] == 1 || m['is_active'] == true;
    final hash = m['pin_hash'];
    final userId = '${m['user_id']}';
    if (label == null || !active || hash is! String || hash.isEmpty || !seen.add(userId)) continue;
    final name = nameOf[userId];
    result.add(Cashier(userId: userId, name: (name == null || name.isEmpty) ? 'Tanpa nama' : name, roleLabel: label));
  }
  result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return result;
}

/// Daftar staf dari SQLite lokal (offline).
class SyncedCashierDirectory implements CashierDirectory {
  SyncedCashierDirectory(this._db);

  final PowerSyncDatabase _db;

  @override
  Stream<List<Cashier>> watchCashiers() =>
      _db.onChange(const ['memberships', 'profiles'], triggerImmediately: true).asyncMap((_) => _load());

  Future<List<Cashier>> _load() async {
    final memberships = await _db.getAll('SELECT user_id, role, is_active, pin_hash FROM memberships');
    final profiles = await _db.getAll('SELECT id, full_name FROM profiles');
    return cashiersFromRows(
      [for (final r in memberships) Map<String, Object?>.from(r)],
      [for (final r in profiles) Map<String, Object?>.from(r)],
    );
  }
}

/// Verifikasi PIN terhadap hash tersinkron (ADR-0005), dibaca saat itu juga supaya
/// PIN yang baru diubah owner langsung berlaku tanpa restart.
///
/// Lima kali salah mengunci staf itu 5 menit. Hitungannya disimpan di perangkat, jadi menutup
/// aplikasi tidak membuka kunci; dipakai bersama oleh login kasir dan persetujuan void.
class SyncedPinVerifier implements PinVerifier {
  SyncedPinVerifier(this._db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const maxAttempts = 5;
  static const lockDuration = Duration(minutes: 5);

  final PowerSyncDatabase _db;
  final DateTime Function() _now;

  @override
  Future<bool> verify(String userId, String pin) async {
    final lock = await _db.getOptional('SELECT failed, locked_until FROM pin_locks WHERE id = ?', [userId]);
    final until = DateTime.tryParse('${lock?['locked_until']}');
    if (until != null && _now().isBefore(until)) throw PinLockedException(until);

    final row = await _db.getOptional(
      "SELECT pin_hash FROM memberships WHERE user_id = ? AND is_active = 1 AND role IN ('cashier','manager') "
      'AND pin_hash IS NOT NULL LIMIT 1',
      [userId],
    );
    final hash = row?['pin_hash'];
    if (hash is String && await verifyPinHash(pin, hash)) {
      await _db.execute('DELETE FROM pin_locks WHERE id = ?', [userId]);
      return true;
    }

    final failed = ((lock?['failed'] as int?) ?? 0) + 1;
    final lockedUntil = failed >= maxAttempts ? _now().add(lockDuration) : null;
    await _db.writeTransaction((tx) async {
      await tx.execute('DELETE FROM pin_locks WHERE id = ?', [userId]);
      await tx.execute('INSERT INTO pin_locks (id, failed, locked_until) VALUES (?, ?, ?)',
          [userId, lockedUntil == null ? failed : 0, lockedUntil?.toUtc().toIso8601String()]);
    });
    if (lockedUntil != null) throw PinLockedException(lockedUntil);
    return false;
  }
}
