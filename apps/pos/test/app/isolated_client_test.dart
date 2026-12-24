import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/isolated_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const url = 'https://abcdef.supabase.co';

  test('nama kanal siaran sesi (label pertama host) berbeda dari klien utama', () {
    String channel(String u) => Uri.parse(u).host.split('.').first;
    expect(channel(isolatedUrl(url)), isNot(channel(url)));
  });

  test('login tetap dikirim ke host asli, dengan isi dan header utuh', () async {
    late http.Request sent;
    final client = isolatedSupabaseClient(
      url: url,
      publishableKey: 'sb_publishable_uji',
      httpClient: MockClient((request) async {
        sent = request;
        return http.Response(
          jsonEncode({'code': 400, 'error_code': 'invalid_credentials', 'msg': 'Invalid login credentials'}),
          400,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);

    await expectLater(
      client.auth.signInWithPassword(email: 'owner@contoh.id', password: 'uji'),
      throwsA(anything),
    );

    expect(sent.url.host, 'abcdef.supabase.co');
    expect(sent.url.path, '/auth/v1/token');
    expect(sent.headers['apikey'], 'sb_publishable_uji');
    expect((jsonDecode(sent.body) as Map)['email'], 'owner@contoh.id');
  });
}
