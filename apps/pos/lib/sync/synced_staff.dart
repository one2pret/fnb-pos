import 'package:powersync/powersync.dart';

import '../features/pin_login/pin_hash.dart';
import '../features/pin_login/pin_login_repository.dart';

/// Peran yang boleh login di layar kasir. Staf dapur memakai perangkat KDS.
const _posRoles = {'cashier': 'Kasir', 'manager': 'Manager'};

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
class SyncedPinVerifier implements PinVerifier {
  SyncedPinVerifier(this._db);

  final PowerSyncDatabase _db;

  @override
  Future<bool> verify(String userId, String pin) async {
    final row = await _db.getOptional(
      "SELECT pin_hash FROM memberships WHERE user_id = ? AND is_active = 1 AND role IN ('cashier','manager') "
      'AND pin_hash IS NOT NULL LIMIT 1',
      [userId],
    );
    final hash = row?['pin_hash'];
    if (hash is! String) return false;
    return verifyPinHash(pin, hash);
  }
}
