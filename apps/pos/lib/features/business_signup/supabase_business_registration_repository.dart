import 'package:supabase_flutter/supabase_flutter.dart';

import 'business_registration_repository.dart';

/// Pendaftaran usaha lewat Supabase: simpan nama owner di `profiles`, lalu RPC `create_tenant`.
/// RPC memakai auth.uid() dari sesi, jadi aplikasi tidak bisa mendaftarkan usaha atas nama orang lain.
class SupabaseBusinessRegistrationRepository implements BusinessRegistrationRepository {
  SupabaseBusinessRegistrationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String> registerBusiness({
    required String ownerName,
    required String businessName,
    required String outletName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const BusinessRegistrationFailure(BusinessRegistrationFailureReason.notSignedIn);
    try {
      // Nama owner tampil di daftar staf dan pantau shift. Aman diulang (upsert milik sendiri, RLS).
      await _client.from('profiles').upsert({'user_id': userId, 'full_name': ownerName});
      return await _client.rpc<String>('create_tenant', params: {
        'p_tenant_name': businessName,
        'p_outlet_name': outletName,
      });
    } on PostgrestException catch (e) {
      throw BusinessRegistrationFailure(reasonForRegistrationError(code: e.code, message: e.message));
    } on AuthException {
      throw const BusinessRegistrationFailure(BusinessRegistrationFailureReason.notSignedIn);
    } catch (_) {
      // SocketException, ClientException (web), TimeoutException, dsb.
      throw const BusinessRegistrationFailure(BusinessRegistrationFailureReason.network);
    }
  }
}

/// Memetakan error Postgres/PostgREST ke alasan yang dipahami layar. Dipisah supaya bisa diuji.
BusinessRegistrationFailureReason reasonForRegistrationError({String? code, String? message}) {
  final text = message ?? '';
  if (text.contains('not_authenticated') || code == 'PGRST301' || code == '42501') {
    return BusinessRegistrationFailureReason.notSignedIn;
  }
  // 23514 = check_violation (nama kosong), 22001 = teks terlalu panjang.
  if (code == '23514' || code == '22001') return BusinessRegistrationFailureReason.invalidInput;
  return BusinessRegistrationFailureReason.unknown;
}
