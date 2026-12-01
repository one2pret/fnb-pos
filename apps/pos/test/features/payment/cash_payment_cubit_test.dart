import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/payment/cash_payment_cubit.dart';

void main() {
  test('mulai dengan uang pas; kembalian nol dan cukup', () {
    final cubit = CashPaymentCubit(amountDue: 27700);
    expect(cubit.state.amountReceived, 27700);
    expect(cubit.state.change.change, 0);
    expect(cubit.state.change.isSufficient, isTrue);
    cubit.close();
  });

  test('ubah uang diterima mengubah kembalian lewat calculateCashChange', () {
    final cubit = CashPaymentCubit(amountDue: 27700)..setAmountReceived(50000);
    expect(cubit.state.change.change, 22300);
    cubit.close();
  });

  test('uang kurang: tidak cukup, confirmPaid gagal dan tidak mengubah state', () {
    final cubit = CashPaymentCubit(amountDue: 27700)..setAmountReceived(20000);
    expect(cubit.state.change.isSufficient, isFalse);
    expect(cubit.confirmPaid(), isFalse);
    expect(cubit.state.paid, isFalse);
    cubit.close();
  });

  test('uang cukup: confirmPaid berhasil dan mengunci state', () {
    final cubit = CashPaymentCubit(amountDue: 27700)..setAmountReceived(30000);
    expect(cubit.confirmPaid(), isTrue);
    expect(cubit.state.paid, isTrue);
    cubit.close();
  });

  test('setelah dibayar, mengubah uang diterima tidak berpengaruh', () {
    final cubit = CashPaymentCubit(amountDue: 27700)..setAmountReceived(30000);
    cubit.confirmPaid();
    cubit.setAmountReceived(100000);
    expect(cubit.state.amountReceived, 30000);
    cubit.close();
  });

  test('nilai negatif dari input dianggap nol, bukan error', () {
    final cubit = CashPaymentCubit(amountDue: 27700)..setAmountReceived(-5);
    expect(cubit.state.amountReceived, 0);
    cubit.close();
  });
}
