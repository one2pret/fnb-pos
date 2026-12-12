import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/sync/synced_staff.dart';

void main() {
  test('hanya kasir & manager aktif yang punya PIN, urut nama, nama dari profil', () {
    final cashiers = cashiersFromRows(
      [
        {'user_id': 'u-rina', 'role': 'cashier', 'is_active': 1, 'pin_hash': 'argon2id\$x'},
        {'user_id': 'u-sari', 'role': 'manager', 'is_active': 1, 'pin_hash': 'argon2id\$y'},
        {'user_id': 'u-dimas', 'role': 'cashier', 'is_active': 1, 'pin_hash': null},
        {'user_id': 'u-koki', 'role': 'kitchen', 'is_active': 1, 'pin_hash': 'argon2id\$z'},
        {'user_id': 'u-lama', 'role': 'cashier', 'is_active': 0, 'pin_hash': 'argon2id\$w'},
      ],
      [
        {'id': 'u-rina', 'full_name': 'Rina'},
        {'id': 'u-sari', 'full_name': 'Ani Sari'},
        {'id': 'u-dimas', 'full_name': 'Dimas'},
      ],
    );
    expect(cashiers.map((c) => '${c.name}/${c.roleLabel}'), ['Ani Sari/Manager', 'Rina/Kasir']);
  });

  test('profil belum tersinkron → "Tanpa nama", tetap bisa login', () {
    final cashiers = cashiersFromRows(
      [
        {'user_id': 'u-1', 'role': 'cashier', 'is_active': 1, 'pin_hash': 'h'},
      ],
      const [],
    );
    expect(cashiers.single.name, 'Tanpa nama');
  });
}
