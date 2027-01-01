import 'package:supabase_flutter/supabase_flutter.dart';

import '../outlets/outlet_repository.dart';

/// Peran staf Cabang yang bisa dikelola dari aplikasi. Owner tidak terikat Cabang, jadi tidak di sini.
enum StaffRole {
  manager('manager', 'Manager'),
  cashier('cashier', 'Kasir'),
  kitchen('kitchen', 'Dapur');

  const StaffRole(this.code, this.label);

  /// Nilai kolom `memberships.role`.
  final String code;
  final String label;

  static StaffRole? fromCode(Object? code) {
    for (final r in values) {
      if (r.code == code) return r;
    }
    return null;
  }
}

/// Staf satu Cabang (satu baris `memberships`).
class StaffMember {
  const StaffMember({
    required this.membershipId,
    required this.userId,
    required this.name,
    required this.role,
    required this.hasPin,
    this.isActive = true,
  });

  final String membershipId;
  final String userId;
  final String name;
  final StaffRole role;
  final bool hasPin;

  /// Staf nonaktif tidak tersinkron ke tablet, jadi tidak bisa login PIN. Riwayatnya tetap ada.
  final bool isActive;

  String get roleLabel => role.label;

  StaffMember copyWith({String? name, StaffRole? role, bool? hasPin, bool? isActive}) => StaffMember(
        membershipId: membershipId,
        userId: userId,
        name: name ?? this.name,
        role: role ?? this.role,
        hasPin: hasPin ?? this.hasPin,
        isActive: isActive ?? this.isActive,
      );

  StaffMember withPin() => copyWith(hasPin: true);
}

/// Daftar staf Cabang beserta hak pengguna yang sedang login.
class StaffRoster {
  const StaffRoster({required this.staff, required this.canAppointManagers});

  final List<StaffMember> staff;

  /// Hanya owner yang boleh menambah atau mengubah manager. Manager Cabang hanya mengelola kasir dan dapur.
  final bool canAppointManagers;
}

enum StaffFailureReason {
  forbidden,
  weakPin,
  invalidPin,
  invalidName,
  quotaFull,
  subscriptionInactive,
  hasOpenShift,
  sessionExpired,
  network,
  unknown,
}

class StaffFailure implements Exception {
  const StaffFailure(this.reason);
  final StaffFailureReason reason;
}

class StaffLoadException implements Exception {
  const StaffLoadException();
}

abstract interface class StaffRepository {
  /// Semua staf Cabang, aktif maupun nonaktif. Melempar [StaffLoadException] bila gagal dimuat.
  Future<StaffRoster> rosterOfOutlet(Outlet outlet);

  /// Menambah staf baru. [membershipId] dibuat di perangkat; memanggil lagi dengan id yang sama
  /// (mis. setelah sinyal putus) tidak membuat staf dobel. PIN boleh kosong dan diatur belakangan.
  /// Melempar [StaffFailure].
  Future<StaffMember> addStaff({
    required Outlet outlet,
    required String membershipId,
    required String name,
    required StaffRole role,
    String? pin,
  });

  /// Melempar [StaffFailure].
  Future<void> rename(StaffMember member, String name);

  /// Melempar [StaffFailure].
  Future<void> changeRole(StaffMember member, StaffRole role);

  /// Menonaktifkan atau mengaktifkan lagi. Melempar [StaffFailure].
  Future<void> setActive(StaffMember member, bool active);

  /// Melempar [StaffFailure]. PIN dikirim ke server lewat HTTPS dan langsung di-hash di sana (ADR-0005).
  Future<void> setPin({required String membershipId, required String pin});
}

/// Validasi di perangkat sebelum dikirim (server memeriksa lagi). null = valid.
String? validateNewPin(String pin, String confirm) {
  if (!RegExp(r'^\d{4}$').hasMatch(pin)) return 'PIN harus 4 angka.';
  if (RegExp(r'^(\d)\1{3}$').hasMatch(pin)) return 'PIN tidak boleh 4 angka yang sama.';
  if (pin != confirm) return 'Konfirmasi PIN tidak sama.';
  return null;
}

/// Nama staf dirapikan seperti di server (spasi ganda jadi satu).
String tidyStaffName(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

/// null = valid.
String? validateStaffName(String name) {
  final n = tidyStaffName(name);
  if (n.isEmpty) return 'Nama wajib diisi.';
  if (n.length > 60) return 'Nama paling banyak 60 huruf.';
  return null;
}

/// Kode galat dari Edge Function, atau pesan/kode Postgres, menjadi alasan yang dipahami layar.
StaffFailureReason reasonForStaffError(String? code) => switch (code) {
      'forbidden' || '403' || '42501' => StaffFailureReason.forbidden,
      'weak_pin' => StaffFailureReason.weakPin,
      'invalid_pin' => StaffFailureReason.invalidPin,
      'invalid_name' || '22023' => StaffFailureReason.invalidName,
      'unauthorized' || '401' || 'PGRST301' => StaffFailureReason.sessionExpired,
      'staff_has_open_shift' => StaffFailureReason.hasOpenShift,
      final c? when c.startsWith('quota_exceeded') => StaffFailureReason.quotaFull,
      final c? when c.startsWith('subscription_inactive') => StaffFailureReason.subscriptionInactive,
      _ => StaffFailureReason.unknown,
    };

/// Urutan tampil: aktif dulu, lalu nama.
List<StaffMember> sortStaff(Iterable<StaffMember> staff) => [...staff]..sort((a, b) {
    if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

class SupabaseStaffRepository implements StaffRepository {
  SupabaseStaffRepository(this._client);

  final SupabaseClient _client;

  static final _roleCodes = [for (final r in StaffRole.values) r.code];

  @override
  Future<StaffRoster> rosterOfOutlet(Outlet outlet) async {
    try {
      final rows = await _client
          .from('memberships')
          .select('id, user_id, role, pin_hash, is_active')
          .eq('outlet_id', outlet.id)
          .inFilter('role', _roleCodes);
      final userIds = [for (final r in rows) r['user_id'] as String];
      final profiles = userIds.isEmpty
          ? const <Map<String, dynamic>>[]
          : await _client.from('profiles').select('user_id, full_name').inFilter('user_id', userIds);
      final names = {for (final p in profiles) p['user_id'] as String: ((p['full_name'] as String?) ?? '').trim()};
      final staff = <StaffMember>[];
      for (final r in rows) {
        final role = StaffRole.fromCode(r['role']);
        if (role == null) continue;
        final name = names[r['user_id']] ?? '';
        staff.add(StaffMember(
          membershipId: r['id'] as String,
          userId: r['user_id'] as String,
          name: name.isEmpty ? 'Tanpa nama' : name,
          role: role,
          hasPin: r['pin_hash'] != null,
          isActive: r['is_active'] as bool? ?? true,
        ));
      }
      return StaffRoster(staff: sortStaff(staff), canAppointManagers: await _isOwnerOf(outlet.tenantId));
    } catch (_) {
      throw const StaffLoadException();
    }
  }

  Future<bool> _isOwnerOf(String tenantId) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return false;
    final rows = await _client
        .from('memberships')
        .select('id')
        .eq('user_id', me)
        .eq('tenant_id', tenantId)
        .eq('role', 'owner')
        .eq('is_active', true)
        .isFilter('outlet_id', null)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<StaffMember> addStaff({
    required Outlet outlet,
    required String membershipId,
    required String name,
    required StaffRole role,
    String? pin,
  }) async {
    final full = tidyStaffName(name);
    final response = await _invoke('add-staff', {
      'membership_id': membershipId,
      'tenant_id': outlet.tenantId,
      'outlet_id': outlet.id,
      'full_name': full,
      'role': role.code,
      if (pin != null) 'pin': pin,
    });
    final data = response.data;
    final userId = data is Map ? data['user_id'] as String? : null;
    if (userId == null) throw const StaffFailure(StaffFailureReason.unknown);
    return StaffMember(membershipId: membershipId, userId: userId, name: full, role: role, hasPin: pin != null);
  }

  @override
  Future<void> rename(StaffMember member, String name) => _guard(() async {
        await _client.rpc(
          'set_staff_name',
          params: {'p_membership_id': member.membershipId, 'p_full_name': tidyStaffName(name)},
        );
      });

  @override
  Future<void> changeRole(StaffMember member, StaffRole role) =>
      _updateMembership(member, {'role': role.code});

  @override
  Future<void> setActive(StaffMember member, bool active) => _updateMembership(member, {'is_active': active});

  /// RLS yang memutuskan boleh atau tidak; 0 baris berubah berarti tidak berhak.
  Future<void> _updateMembership(StaffMember member, Map<String, Object> values) => _guard(() async {
        final rows = await _client.from('memberships').update(values).eq('id', member.membershipId).select('id');
        if (rows.length != 1) throw const StaffFailure(StaffFailureReason.forbidden);
      });

  @override
  Future<void> setPin({required String membershipId, required String pin}) async {
    await _invoke('set-pin', {'membership_id': membershipId, 'pin': pin});
  }

  Future<FunctionResponse> _invoke(String function, Map<String, Object> body) async {
    try {
      return await _client.functions.invoke(function, body: body);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      throw StaffFailure(reasonForStaffError(code ?? '${e.status}'));
    } catch (_) {
      throw const StaffFailure(StaffFailureReason.network);
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on StaffFailure {
      rethrow;
    } on PostgrestException catch (e) {
      final byMessage = reasonForStaffError(e.message);
      throw StaffFailure(byMessage != StaffFailureReason.unknown ? byMessage : reasonForStaffError(e.code));
    } catch (_) {
      throw const StaffFailure(StaffFailureReason.network);
    }
  }
}

/// Untuk tes / mode demo.
class InMemoryStaffRepository implements StaffRepository {
  InMemoryStaffRepository(List<StaffMember> staff, {this.failWith, this.canAppointManagers = true})
      : staff = [...staff];

  List<StaffMember> staff;
  StaffFailureReason? failWith;
  bool canAppointManagers;
  final Map<String, String> pins = {};

  /// Berapa kali addStaff benar-benar membuat staf (untuk tes idempoten).
  int created = 0;

  /// Tes: staf berikutnya tersimpan, tapi jawabannya "tidak sampai" (galat jaringan).
  bool dropNextReply = false;

  void _maybeFail() {
    final f = failWith;
    if (f != null) throw StaffFailure(f);
  }

  void _replace(String membershipId, StaffMember Function(StaffMember) change) {
    staff = [for (final s in staff) s.membershipId == membershipId ? change(s) : s];
  }

  @override
  Future<StaffRoster> rosterOfOutlet(Outlet outlet) async =>
      StaffRoster(staff: sortStaff(staff), canAppointManagers: canAppointManagers);

  @override
  Future<StaffMember> addStaff({
    required Outlet outlet,
    required String membershipId,
    required String name,
    required StaffRole role,
    String? pin,
  }) async {
    _maybeFail();
    for (final s in staff) {
      if (s.membershipId == membershipId) return s;
    }
    final member = StaffMember(
      membershipId: membershipId,
      userId: 'u-$membershipId',
      name: tidyStaffName(name),
      role: role,
      hasPin: pin != null,
    );
    staff = [...staff, member];
    created++;
    if (pin != null) pins[membershipId] = pin;
    if (dropNextReply) {
      dropNextReply = false;
      throw const StaffFailure(StaffFailureReason.network);
    }
    return member;
  }

  @override
  Future<void> rename(StaffMember member, String name) async {
    _maybeFail();
    _replace(member.membershipId, (s) => s.copyWith(name: tidyStaffName(name)));
  }

  @override
  Future<void> changeRole(StaffMember member, StaffRole role) async {
    _maybeFail();
    _replace(member.membershipId, (s) => s.copyWith(role: role));
  }

  @override
  Future<void> setActive(StaffMember member, bool active) async {
    _maybeFail();
    _replace(member.membershipId, (s) => s.copyWith(isActive: active));
  }

  @override
  Future<void> setPin({required String membershipId, required String pin}) async {
    _maybeFail();
    pins[membershipId] = pin;
    _replace(membershipId, (s) => s.withPin());
  }
}
