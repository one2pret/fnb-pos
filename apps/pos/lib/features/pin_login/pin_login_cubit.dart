import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'pin_login_repository.dart';

enum PinLoginStatus { loading, choosing, entering, verifying, success, wrongPin, locked }

class PinLoginState {
  const PinLoginState({
    required this.cashiers,
    required this.selected,
    required this.digits,
    required this.failedAttempts,
    required this.lockedUntil,
    required this.status,
  });

  const PinLoginState.initial()
      : cashiers = const [],
        selected = null,
        digits = '',
        failedAttempts = 0,
        lockedUntil = null,
        status = PinLoginStatus.loading;

  final List<Cashier> cashiers;
  final Cashier? selected;

  /// Digit PIN yang sudah diketik (tidak pernah ditampilkan, hanya jumlahnya).
  final String digits;
  final int failedAttempts;
  final DateTime? lockedUntil;
  final PinLoginStatus status;

  PinLoginState copyWith({
    List<Cashier>? cashiers,
    Cashier? selected,
    String? digits,
    int? failedAttempts,
    DateTime? lockedUntil,
    bool clearLock = false,
    PinLoginStatus? status,
  }) {
    return PinLoginState(
      cashiers: cashiers ?? this.cashiers,
      selected: selected ?? this.selected,
      digits: digits ?? this.digits,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntil: clearLock ? null : (lockedUntil ?? this.lockedUntil),
      status: status ?? this.status,
    );
  }
}

/// Login kasir dengan PIN, tetap jalan saat offline.
/// Salah [maxAttempts] kali berturut-turut → Perangkat terkunci selama [lockDuration].
class PinLoginCubit extends Cubit<PinLoginState> {
  PinLoginCubit({
    required CashierDirectory directory,
    required PinVerifier verifier,
    DateTime Function()? now,
    this.pinLength = 4,
    this.maxAttempts = 5,
    this.lockDuration = const Duration(minutes: 5),
  })  : _directory = directory,
        _verifier = verifier,
        _now = now ?? DateTime.now,
        super(const PinLoginState.initial());

  final CashierDirectory _directory;
  final PinVerifier _verifier;
  final DateTime Function() _now;
  final int pinLength;
  final int maxAttempts;
  final Duration lockDuration;

  int get remainingAttempts => maxAttempts - state.failedAttempts;

  bool get _isLocked {
    final until = state.lockedUntil;
    return until != null && _now().isBefore(until);
  }

  StreamSubscription<List<Cashier>>? _cashiers;

  /// Mulai memantau daftar staf; selesai setelah daftar pertama diterima.
  /// Memanggil lagi ("Muat ulang") membaca ulang dari awal.
  Future<void> load() {
    unawaited(_cashiers?.cancel());
    final first = Completer<void>();
    void done() {
      if (!first.isCompleted) first.complete();
    }

    _cashiers = _directory.watchCashiers().listen(
      (cashiers) {
        _onCashiers(cashiers);
        done();
      },
      onError: (Object _) {
        // Database lokal gagal dibuka: tampilkan keadaan kosong + "Muat ulang", bukan layar macet.
        if (state.status == PinLoginStatus.loading) _onCashiers(const []);
        done();
      },
      onDone: done,
    );
    return first.future;
  }

  /// Daftar baru tidak mengganggu kasir yang sedang mengetik PIN, kecuali staf itu sudah
  /// tidak boleh masuk lagi (dinonaktifkan / PIN dihapus).
  void _onCashiers(List<Cashier> cashiers) {
    final selected = state.selected;
    final selectedGone = selected != null && !cashiers.any((c) => c.userId == selected.userId);
    if (selectedGone && state.status != PinLoginStatus.success) {
      emit(PinLoginState(
        cashiers: cashiers,
        selected: null,
        digits: '',
        failedAttempts: state.failedAttempts,
        lockedUntil: state.lockedUntil,
        status: PinLoginStatus.choosing,
      ));
      return;
    }
    emit(state.copyWith(
      cashiers: cashiers,
      status: state.status == PinLoginStatus.loading ? PinLoginStatus.choosing : null,
    ));
  }

  @override
  Future<void> close() async {
    unawaited(_cashiers?.cancel());
    return super.close();
  }

  void selectCashier(Cashier cashier) {
    if (state.status == PinLoginStatus.verifying) return;
    emit(state.copyWith(
      selected: cashier,
      digits: '',
      status: _isLocked ? PinLoginStatus.locked : PinLoginStatus.entering,
    ));
  }

  Future<void> addDigit(String digit) async {
    final selected = state.selected;
    if (selected == null || state.status == PinLoginStatus.verifying) return;
    if (_isLocked) {
      emit(state.copyWith(digits: '', status: PinLoginStatus.locked));
      return;
    }
    if (state.digits.length >= pinLength) return;

    final digits = state.digits + digit;
    emit(state.copyWith(digits: digits, status: PinLoginStatus.entering, clearLock: true));
    if (digits.length < pinLength) return;

    emit(state.copyWith(status: PinLoginStatus.verifying));
    final bool ok;
    try {
      ok = await _verifier.verify(selected.userId, digits);
    } on PinLockedException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(digits: '', failedAttempts: 0, lockedUntil: e.until, status: PinLoginStatus.locked));
      }
      return;
    }
    // Staf dicabut saat PIN diperiksa, atau layar sudah ditutup.
    if (isClosed || state.status != PinLoginStatus.verifying) return;
    if (ok) {
      emit(state.copyWith(failedAttempts: 0, status: PinLoginStatus.success));
      return;
    }

    final failed = state.failedAttempts + 1;
    if (failed >= maxAttempts) {
      emit(state.copyWith(
        digits: '',
        failedAttempts: 0,
        lockedUntil: _now().add(lockDuration),
        status: PinLoginStatus.locked,
      ));
    } else {
      emit(state.copyWith(digits: '', failedAttempts: failed, status: PinLoginStatus.wrongPin));
    }
  }

  void removeDigit() {
    if (state.digits.isEmpty || state.status == PinLoginStatus.verifying) return;
    emit(state.copyWith(
      digits: state.digits.substring(0, state.digits.length - 1),
      status: PinLoginStatus.entering,
    ));
  }
}
