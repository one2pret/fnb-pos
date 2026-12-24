import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';

import '../sales/sales_repository.dart';

class CashPaymentState {
  const CashPaymentState({
    required this.amountDue,
    required this.amountReceived,
    this.paid = false,
    this.saving = false,
    this.saveFailed = false,
    this.receiptNo,
    this.method = PaymentMethod.cash,
  });

  final int amountDue;
  final int amountReceived;
  final bool paid;

  /// Order sedang ditulis ke penyimpanan perangkat.
  final bool saving;
  final bool saveFailed;
  final PaymentMethod method;

  /// Nomor struk; null di mode demo (tidak disimpan).
  final String? receiptNo;

  /// Selalu hasil [calculateCashChange] — widget tidak menghitung selisih sendiri (ADR-0003).
  CashChange get change => calculateCashChange(amountDue: amountDue, amountReceived: amountReceived);

  List<int> get suggestions => suggestCashReceived(amountDue);

  CashPaymentState copyWith({
    int? amountReceived,
    bool? paid,
    bool? saving,
    bool? saveFailed,
    String? receiptNo,
    PaymentMethod? method,
  }) =>
      CashPaymentState(
        amountDue: amountDue,
        amountReceived: amountReceived ?? this.amountReceived,
        paid: paid ?? this.paid,
        saving: saving ?? this.saving,
        saveFailed: saveFailed ?? this.saveFailed,
        receiptNo: receiptNo ?? this.receiptNo,
        method: method ?? this.method,
      );
}

/// Layar bayar tunai: kasir memasukkan uang diterima, kembalian dihitung langsung.
/// Mulai dengan uang diterima = uang pas, supaya tombol Bayar langsung aktif.
class CashPaymentCubit extends Cubit<CashPaymentState> {
  CashPaymentCubit({required int amountDue, this.save, this.saveQris})
      : super(CashPaymentState(amountDue: amountDue, amountReceived: amountDue));

  /// Menyimpan Order lunas dan mengembalikan nomor struk. null = mode demo.
  final Future<String> Function(int tendered)? save;

  /// Menyimpan Order yang dibayar QRIS statis. null = QRIS tidak ditawarkan.
  final Future<String> Function()? saveQris;

  void selectMethod(PaymentMethod method) {
    if (state.paid || state.saving) return;
    emit(state.copyWith(method: method, saveFailed: false));
  }

  /// Menyimpan lalu menandai lunas. Layar "Berhasil" hanya muncul setelah Order benar-benar
  /// tersimpan di perangkat; ketukan ganda diabaikan supaya Order tidak tersimpan dua kali.
  Future<void> pay() async {
    if (state.saving || state.paid) return;
    final Future<String> Function() store;
    if (state.method == PaymentMethod.qrisStatic) {
      final saveQris = this.saveQris;
      if (saveQris == null) return;
      store = saveQris;
    } else {
      if (!state.change.isSufficient) return;
      final save = this.save;
      if (save == null) {
        confirmPaid();
        return;
      }
      final tendered = state.amountReceived;
      store = () => save(tendered);
    }
    emit(state.copyWith(saving: true, saveFailed: false));
    try {
      final receiptNo = await store();
      if (!isClosed) emit(state.copyWith(saving: false, paid: true, receiptNo: receiptNo));
    } catch (_) {
      if (!isClosed) emit(state.copyWith(saving: false, saveFailed: true));
    }
  }

  void setAmountReceived(int amount) {
    if (state.paid || state.saving) return;
    emit(state.copyWith(amountReceived: amount < 0 ? 0 : amount));
  }

  /// Menandai pembayaran selesai. Hanya berhasil bila uang diterima mencukupi;
  /// mengembalikan `true`/`false` supaya UI tahu tanpa membaca state lagi.
  bool confirmPaid() {
    if (!state.change.isSufficient) return false;
    emit(state.copyWith(paid: true));
    return true;
  }
}
