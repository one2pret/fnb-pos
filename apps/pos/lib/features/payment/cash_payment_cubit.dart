import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';

class CashPaymentState {
  const CashPaymentState({required this.amountDue, required this.amountReceived, this.paid = false});

  final int amountDue;
  final int amountReceived;
  final bool paid;

  /// Selalu hasil [calculateCashChange] — widget tidak menghitung selisih sendiri (ADR-0003).
  CashChange get change => calculateCashChange(amountDue: amountDue, amountReceived: amountReceived);

  List<int> get suggestions => suggestCashReceived(amountDue);

  CashPaymentState copyWith({int? amountReceived, bool? paid}) => CashPaymentState(
        amountDue: amountDue,
        amountReceived: amountReceived ?? this.amountReceived,
        paid: paid ?? this.paid,
      );
}

/// Layar bayar tunai: kasir memasukkan uang diterima, kembalian dihitung langsung.
/// Mulai dengan uang diterima = uang pas, supaya tombol Bayar langsung aktif.
class CashPaymentCubit extends Cubit<CashPaymentState> {
  CashPaymentCubit({required int amountDue})
      : super(CashPaymentState(amountDue: amountDue, amountReceived: amountDue));

  void setAmountReceived(int amount) {
    if (state.paid) return;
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
