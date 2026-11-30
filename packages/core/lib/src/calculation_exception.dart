/// Input order tidak valid. [code] stabil dan sama dengan `expectedError`
/// di test vectors, sehingga UI bisa memetakannya ke pesan berbahasa Indonesia.
class CalculationException implements Exception {
  const CalculationException(this.code);

  final String code;

  @override
  String toString() => 'CalculationException($code)';
}
