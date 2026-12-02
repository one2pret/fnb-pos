/// Alamat project Supabase dan publishable key, diisi saat build:
///
///   flutter build web --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///                     --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
///
/// Publishable key memang boleh ada di aplikasi (setara anon key; akses dibatasi RLS).
/// Secret key / service role TIDAK PERNAH boleh dimasukkan ke sini (CLAUDE.md aturan 6).
class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.publishableKey});

  final String url;
  final String publishableKey;

  /// Konfigurasi dari --dart-define, atau null bila tidak diisi (mode demo tanpa server).
  static SupabaseConfig? fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    return parse(url: url, publishableKey: key);
  }

  /// Validasi terpisah supaya bisa diuji.
  static SupabaseConfig? parse({required String url, required String publishableKey}) {
    final u = url.trim();
    final k = publishableKey.trim();
    if (u.isEmpty || k.isEmpty) return null;
    if (k.startsWith('sb_secret_')) {
      throw ArgumentError('Secret key tidak boleh dipakai di aplikasi. Pakai publishable key.');
    }
    return SupabaseConfig(url: u.replaceAll(RegExp(r'/+$'), ''), publishableKey: k);
  }
}
