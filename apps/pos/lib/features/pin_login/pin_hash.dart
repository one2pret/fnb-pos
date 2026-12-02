import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Format string tersimpan di `memberships.pin_hash`, lihat ADR-0005:
/// `argon2id$m=<memory>,t=<iterations>,p=<parallelism>$<salt base64>$<hash base64>`.
class PinHashParams {
  const PinHashParams({this.memory = 19456, this.iterations = 2, this.parallelism = 1, this.hashLength = 32});

  /// Rekomendasi OWASP untuk Argon2id: memory ~19 MiB, 2 iterasi, paralel 1.
  static const owaspRecommended = PinHashParams();

  final int memory;
  final int iterations;
  final int parallelism;
  final int hashLength;

  Argon2id _algorithm() => Argon2id(
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      );
}

class _ParsedPinHash {
  const _ParsedPinHash({required this.params, required this.salt, required this.hash});

  final PinHashParams params;
  final List<int> salt;
  final List<int> hash;
}

/// Membuat hash PIN baru dengan format ADR-0005. Dipakai saat mengatur/mengubah PIN.
/// Di produksi ini berjalan di Edge Function, bukan di tablet (rahasia dibuat di server);
/// fungsi ini ada di apps/pos supaya tes offline punya oracle yang sama persis.
Future<String> hashPin(String pin, {PinHashParams params = PinHashParams.owaspRecommended}) async {
  final salt = _randomSalt();
  final hash = await _derive(pin, salt, params);
  return _encode(params, salt, hash);
}

/// Memverifikasi [pin] terhadap string hash tersimpan [encoded]. Mengembalikan `false`
/// (bukan melempar) untuk string yang rusak/format tak dikenal, supaya PIN salah dan
/// data rusak terlihat sama bagi kasir.
Future<bool> verifyPinHash(String pin, String encoded) async {
  final parsed = _tryParse(encoded);
  if (parsed == null) return false;
  final candidate = await _derive(pin, parsed.salt, parsed.params);
  return _constantTimeEquals(candidate, parsed.hash);
}

Future<List<int>> _derive(String pin, List<int> salt, PinHashParams params) async {
  final key = await params._algorithm().deriveKeyFromPassword(password: pin, nonce: salt);
  return key.extractBytes();
}

List<int> _randomSalt([int length = 16]) {
  final rng = Random.secure();
  return List<int>.generate(length, (_) => rng.nextInt(256));
}

String _encode(PinHashParams p, List<int> salt, List<int> hash) {
  return 'argon2id\$m=${p.memory},t=${p.iterations},p=${p.parallelism}'
      '\$${base64.encode(salt)}\$${base64.encode(hash)}';
}

_ParsedPinHash? _tryParse(String encoded) {
  final parts = encoded.split(r'$');
  if (parts.length != 4 || parts[0] != 'argon2id') return null;
  final paramMatch = RegExp(r'^m=(\d+),t=(\d+),p=(\d+)$').firstMatch(parts[1]);
  if (paramMatch == null) return null;
  try {
    final params = PinHashParams(
      memory: int.parse(paramMatch.group(1)!),
      iterations: int.parse(paramMatch.group(2)!),
      parallelism: int.parse(paramMatch.group(3)!),
    );
    final salt = base64.decode(parts[2]);
    final hash = base64.decode(parts[3]);
    return _ParsedPinHash(params: params.copyWithHashLength(hash.length), salt: salt, hash: hash);
  } on FormatException {
    return null;
  }
}

extension on PinHashParams {
  PinHashParams copyWithHashLength(int hashLength) =>
      PinHashParams(memory: memory, iterations: iterations, parallelism: parallelism, hashLength: hashLength);
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
