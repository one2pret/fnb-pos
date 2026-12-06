import 'package:supabase_flutter/supabase_flutter.dart';

import 'outlet_repository.dart';

/// Membaca tabel `outlets` lewat Supabase. RLS (`outlets_select`) yang menjamin
/// hanya Cabang milik tenant user yang ikut terbaca.
class SupabaseOutletRepository implements OutletRepository {
  SupabaseOutletRepository(this._client);

  final SupabaseClient _client;

  static const _columns =
      'id, tenant_id, name, tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit';

  @override
  Future<List<Outlet>> fetchOutlets() async {
    try {
      final rows = await _client
          .from('outlets')
          .select(_columns)
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .order('name');
      return [for (final row in rows) Outlet.fromRow(row)];
    } catch (_) {
      throw const OutletLoadException();
    }
  }
}
