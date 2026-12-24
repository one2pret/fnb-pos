import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Klien Supabase kedua yang sesinya benar-benar terpisah dari klien utama.
///
/// Di web, pustaka Supabase menyiarkan setiap login/logout lewat BroadcastChannel yang namanya
/// diambil dari host URL. Dua klien dengan URL sama saling menimpa sesi: login owner membuat
/// Order kasir terkirim atas nama owner. Karena itu klien ini memakai nama host lain, lalu
/// [HostRewriteClient] mengembalikannya ke host asli tepat sebelum dikirim.
SupabaseClient isolatedSupabaseClient({
  required String url,
  required String publishableKey,
  http.Client? httpClient,
}) {
  final real = Uri.parse(url);
  return SupabaseClient(
    isolatedUrl(url),
    publishableKey,
    httpClient: HostRewriteClient(real, httpClient ?? http.Client()),
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
}

String isolatedUrl(String url) {
  final real = Uri.parse(url);
  return real.replace(host: 'owner-${real.host}').toString();
}

/// Mengirim semua permintaan ke [target], apa pun host yang tertulis di permintaannya.
class HostRewriteClient extends http.BaseClient {
  HostRewriteClient(this.target, this._inner);

  final Uri target;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().toBytes();
    final copy = http.Request(
      request.method,
      request.url.replace(scheme: target.scheme, host: target.host, port: target.port),
    )
      ..headers.addAll(request.headers)
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection
      ..bodyBytes = body;
    return _inner.send(copy);
  }

  @override
  void close() => _inner.close();
}
