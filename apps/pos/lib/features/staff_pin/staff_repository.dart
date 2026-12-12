import 'package:supabase_flutter/supabase_flutter.dart';

import '../outlets/outlet_repository.dart';

/// Staf Cabang yang bisa login PIN di tablet kasir.
class StaffMember {
  const StaffMember({
    required this.membershipId,
    required this.userId,
    required this.name,
    required this.roleLabel,
    required this.hasPin,
  });

  final String membershipId;
  final String userId;
  final String name;
  final String roleLabel;
  final bool hasPin;

  StaffMember withPin() =>
      StaffMember(membershipId: membershipId, userId: userId, name: name, roleLabel: roleLabel, hasPin: true);
}

enum StaffPinFailureReason { forbidden, weakPin, invalidPin, sessionExpired, network, unknown }

class StaffPinFailure implements Exception {
  const StaffPinFailure(this.reason);
  final StaffPinFailureReason reason;
}

class StaffLoadException implements Exception {
  const StaffLoadException();
}

abstract interface class StaffRepository {
  /// Melempar [StaffLoadException] bila gagal dimuat.
  Future<List<StaffMember>> staffOfOutlet(Outlet outlet);

  /// Melempar [StaffPinFailure]. PIN dikirim ke server lewat HTTPS dan langsung di-hash di sana (ADR-0005).
  Future<void> setPin({required String membershipId, required String pin});
}

const _roleLabels = {'cashier': 'Kasir', 'manager': 'Manager'};

/// Validasi di perangkat sebelum dikirim (server memeriksa lagi). null = valid.
String? validateNewPin(String pin, String confirm) {
  if (!RegExp(r'^\d{4}$').hasMatch(pin)) return 'PIN harus 4 angka.';
  if (RegExp(r'^(\d)\1{3}$').hasMatch(pin)) return 'PIN tidak boleh 4 angka yang sama.';
  if (pin != confirm) return 'Konfirmasi PIN tidak sama.';
  return null;
}

StaffPinFailureReason reasonForSetPinError(String? code) => switch (code) {
      'forbidden' || '403' => StaffPinFailureReason.forbidden,
      'weak_pin' => StaffPinFailureReason.weakPin,
      'invalid_pin' => StaffPinFailureReason.invalidPin,
      'unauthorized' || '401' => StaffPinFailureReason.sessionExpired,
      _ => StaffPinFailureReason.unknown,
    };

class SupabaseStaffRepository implements StaffRepository {
  SupabaseStaffRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<StaffMember>> staffOfOutlet(Outlet outlet) async {
    try {
      final rows = await _client
          .from('memberships')
          .select('id, user_id, role, pin_hash')
          .eq('outlet_id', outlet.id)
          .eq('is_active', true)
          .inFilter('role', _roleLabels.keys.toList());
      final userIds = [for (final r in rows) r['user_id'] as String];
      final profiles = userIds.isEmpty
          ? const <Map<String, dynamic>>[]
          : await _client.from('profiles').select('user_id, full_name').inFilter('user_id', userIds);
      final names = {for (final p in profiles) p['user_id'] as String: (p['full_name'] as String?) ?? ''};
      final staff = [
        for (final r in rows)
          StaffMember(
            membershipId: r['id'] as String,
            userId: r['user_id'] as String,
            name: (names[r['user_id']] ?? '').trim().isEmpty ? 'Tanpa nama' : names[r['user_id']]!.trim(),
            roleLabel: _roleLabels[r['role']] ?? '${r['role']}',
            hasPin: r['pin_hash'] != null,
          ),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return staff;
    } catch (_) {
      throw const StaffLoadException();
    }
  }

  @override
  Future<void> setPin({required String membershipId, required String pin}) async {
    try {
      await _client.functions.invoke('set-pin', body: {'membership_id': membershipId, 'pin': pin});
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      throw StaffPinFailure(reasonForSetPinError(code ?? '${e.status}'));
    } catch (_) {
      throw const StaffPinFailure(StaffPinFailureReason.network);
    }
  }
}

/// Untuk tes / mode demo.
class InMemoryStaffRepository implements StaffRepository {
  InMemoryStaffRepository(this.staff, {this.failWith});

  List<StaffMember> staff;
  StaffPinFailureReason? failWith;
  final Map<String, String> pins = {};

  @override
  Future<List<StaffMember>> staffOfOutlet(Outlet outlet) async => staff;

  @override
  Future<void> setPin({required String membershipId, required String pin}) async {
    final f = failWith;
    if (f != null) throw StaffPinFailure(f);
    pins[membershipId] = pin;
    staff = [for (final s in staff) s.membershipId == membershipId ? s.withPin() : s];
  }
}
