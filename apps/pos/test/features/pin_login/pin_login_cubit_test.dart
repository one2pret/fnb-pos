import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/pin_login/pin_login_cubit.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';

const rina = Cashier(userId: 'u-rina', name: 'Rina', roleLabel: 'Kasir');
const dimas = Cashier(userId: 'u-dimas', name: 'Dimas', roleLabel: 'Kasir');

/// Jam palsu yang bisa dimajukan, supaya tes penguncian tidak perlu menunggu 5 menit.
class FakeClock {
  DateTime now = DateTime(2026, 12, 1, 8);
  void advance(Duration d) => now = now.add(d);
}

PinLoginCubit buildCubit(FakeClock clock) => PinLoginCubit(
      directory: const InMemoryCashierDirectory([rina, dimas]),
      verifier: const InMemoryPinVerifier({'u-rina': '1234', 'u-dimas': '5678'}),
      now: () => clock.now,
    );

/// Daftar staf yang datang belakangan, seperti hasil sinkron pertama.
class _LiveDirectory implements CashierDirectory {
  final controller = StreamController<List<Cashier>>();

  @override
  Stream<List<Cashier>> watchCashiers() => controller.stream;
}

Future<void> typePin(PinLoginCubit cubit, String pin) async {
  for (final d in pin.split('')) {
    await cubit.addDigit(d);
  }
}

void main() {
  late FakeClock clock;
  late PinLoginCubit cubit;

  setUp(() async {
    clock = FakeClock();
    cubit = buildCubit(clock);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  test('memuat daftar kasir perangkat ini', () {
    expect(cubit.state.status, PinLoginStatus.choosing);
    expect(cubit.state.cashiers.map((c) => c.name), ['Rina', 'Dimas']);
  });

  test('PIN benar membuat login berhasil', () async {
    cubit.selectCashier(rina);
    await typePin(cubit, '1234');
    expect(cubit.state.status, PinLoginStatus.success);
    expect(cubit.state.selected?.userId, 'u-rina');
  });

  test('PIN kasir lain tidak berlaku', () async {
    cubit.selectCashier(rina);
    await typePin(cubit, '5678');
    expect(cubit.state.status, PinLoginStatus.wrongPin);
  });

  test('PIN salah mengosongkan isian dan mengurangi sisa percobaan', () async {
    cubit.selectCashier(rina);
    await typePin(cubit, '1111');
    expect(cubit.state.status, PinLoginStatus.wrongPin);
    expect(cubit.state.digits, isEmpty);
    expect(cubit.remainingAttempts, 4);
  });

  test('mengetik tanpa memilih kasir tidak berpengaruh', () async {
    await typePin(cubit, '1234');
    expect(cubit.state.digits, isEmpty);
    expect(cubit.state.status, PinLoginStatus.choosing);
  });

  test('hapus menghilangkan digit terakhir', () async {
    cubit.selectCashier(rina);
    await typePin(cubit, '12');
    cubit.removeDigit();
    expect(cubit.state.digits, '1');
  });

  test('salah 5 kali mengunci perangkat 5 menit, lalu terbuka lagi', () async {
    cubit.selectCashier(rina);
    for (var i = 0; i < 5; i++) {
      await typePin(cubit, '0000');
    }
    expect(cubit.state.status, PinLoginStatus.locked);

    // Selama terkunci, PIN benar pun ditolak — juga untuk kasir lain di perangkat yang sama.
    clock.advance(const Duration(minutes: 4, seconds: 59));
    cubit.selectCashier(dimas);
    await typePin(cubit, '5678');
    expect(cubit.state.status, PinLoginStatus.locked);

    clock.advance(const Duration(seconds: 1));
    cubit.selectCashier(rina);
    await typePin(cubit, '1234');
    expect(cubit.state.status, PinLoginStatus.success);
  });

  group('daftar staf berubah saat layar terbuka', () {
    late _LiveDirectory live;
    late PinLoginCubit liveCubit;

    setUp(() async {
      live = _LiveDirectory();
      liveCubit = PinLoginCubit(directory: live, verifier: const InMemoryPinVerifier({'u-rina': '1234'}));
      live.controller.add(const []);
      await liveCubit.load();
    });

    tearDown(() => liveCubit.close());

    test('perangkat baru: kosong dulu, staf muncul sendiri setelah sinkron pertama', () async {
      expect(liveCubit.state.cashiers, isEmpty);
      live.controller.add(const [rina]);
      await pumpEventQueue();
      expect(liveCubit.state.cashiers.map((c) => c.name), ['Rina']);
      expect(liveCubit.state.status, PinLoginStatus.choosing);
    });

    test('staf lain bertambah saat Rina mengetik → ketikan tidak hilang', () async {
      live.controller.add(const [rina]);
      await pumpEventQueue();
      liveCubit.selectCashier(rina);
      await typePin(liveCubit, '12');
      live.controller.add(const [dimas, rina]);
      await pumpEventQueue();
      expect(liveCubit.state.digits, '12');
      expect(liveCubit.state.selected?.userId, 'u-rina');
      expect(liveCubit.state.status, PinLoginStatus.entering);
    });

    test('staf terpilih dinonaktifkan → pilihan dibatalkan', () async {
      live.controller.add(const [rina, dimas]);
      await pumpEventQueue();
      liveCubit.selectCashier(rina);
      live.controller.add(const [dimas]);
      await pumpEventQueue();
      expect(liveCubit.state.selected, isNull);
      expect(liveCubit.state.status, PinLoginStatus.choosing);
    });
  });
}
