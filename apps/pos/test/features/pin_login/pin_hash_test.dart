import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/pin_login/pin_hash.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';

void main() {
  group('hashPin / verifyPinHash (ADR-0005)', () {
    test('PIN benar terverifikasi', () async {
      final hash = await hashPin('1234');
      expect(await verifyPinHash('1234', hash), isTrue);
    });

    test('PIN salah ditolak', () async {
      final hash = await hashPin('1234');
      expect(await verifyPinHash('9999', hash), isFalse);
    });

    test('hash berbeda setiap kali dibuat (salt acak), keduanya tetap valid', () async {
      final hashA = await hashPin('5678');
      final hashB = await hashPin('5678');
      expect(hashA, isNot(hashB));
      expect(await verifyPinHash('5678', hashA), isTrue);
      expect(await verifyPinHash('5678', hashB), isTrue);
    });

    test('format tersimpan sesuai ADR-0005: argon2id\$m=..,t=..,p=..\$salt\$hash', () async {
      final hash = await hashPin('1234');
      expect(hash, matches(RegExp(r'^argon2id\$m=19456,t=2,p=1\$[A-Za-z0-9+/=]+\$[A-Za-z0-9+/=]+$')));
    });

    test('parameter lama tetap bisa diverifikasi walau default dinaikkan nanti', () async {
      const parameterLama = PinHashParams(memory: 8192, iterations: 1, parallelism: 1);
      final hash = await hashPin('4321', params: parameterLama);
      expect(await verifyPinHash('4321', hash), isTrue);
    });

    test('string hash rusak/format tak dikenal mengembalikan false, bukan error', () async {
      expect(await verifyPinHash('1234', 'bukan-hash-valid'), isFalse);
      expect(await verifyPinHash('1234', 'argon2id\$m=abc,t=2,p=1\$x\$y'), isFalse);
      expect(await verifyPinHash('1234', ''), isFalse);
    });
  });

  group('Argon2PinVerifier', () {
    test('cocok dengan hash yang tersinkron untuk userId tersebut', () async {
      final hash = await hashPin('1234');
      final verifier = Argon2PinVerifier({'u1': hash});
      expect(await verifier.verify('u1', '1234'), isTrue);
      expect(await verifier.verify('u1', '0000'), isFalse);
    });

    test('userId yang belum tersinkron hash-nya selalu gagal, bukan error', () async {
      final verifier = Argon2PinVerifier({});
      expect(await verifier.verify('tidak-ada', '1234'), isFalse);
    });
  });

  group('kontrak dengan Edge Function set-pin', () {
    // Dibuat oleh supabase/functions/set-pin (hash-wasm) dengan salt 01..10, dicek silang argon2-cffi.
    const fromServer =
        r'argon2id$m=19456,t=2,p=1$AQIDBAUGBwgJCgsMDQ4PEA==$nktjF+E2PWwprhl6qG9dnTeIj0c3WSWS/aEyH3DBrgM=';

    test('tablet memverifikasi hash buatan server', () async {
      expect(await verifyPinHash('1234', fromServer), isTrue);
      expect(await verifyPinHash('1235', fromServer), isFalse);
    });
  });
}
