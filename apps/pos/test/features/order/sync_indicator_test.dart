import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/order/order_page.dart';
import 'package:fnb_pos/sync/sync_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late StreamController<SyncSnapshot> status;
  setUp(() => status = StreamController<SyncSnapshot>());

  Future<void> pumpPage(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider(
        create: (_) => CartCubit(pricing: sampleOutletPricing),
        child: OrderPage(
          outletName: 'Warung A - Pusat',
          cashierName: 'Bambang',
          menuRepository: const InMemoryMenuRepository(sampleMenu),
          syncStatus: status.stream,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, {required bool connected, bool pending = false}) async {
    status.add(SyncSnapshot(connected: connected, lastSyncedAt: DateTime.now(), hasPendingUploads: pending));
    await tester.pumpAndSettle();
  }

  testWidgets('kembali tersambung dalam masa tenggang: kata Offline tidak pernah tampil', (tester) async {
    await pumpPage(tester, const Size(360, 780));
    await send(tester, connected: true);
    expect(find.text('Tersinkron baru saja'), findsOneWidget);

    await send(tester, connected: false);
    expect(find.text('Menyambung…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('Offline'), findsNothing);

    await send(tester, connected: true);
    await tester.pump(reconnectGrace);
    expect(find.text('Tersinkron baru saja'), findsOneWidget);
  });

  testWidgets('tetap terputus: menjadi Offline, dan transaksi tertunda disebut', (tester) async {
    await pumpPage(tester, const Size(360, 780));
    await send(tester, connected: false);
    await tester.pump(reconnectGrace);
    expect(find.textContaining('Offline · terakhir sinkron'), findsOneWidget);

    await send(tester, connected: false, pending: true);
    expect(find.text('Offline · ada transaksi belum terkirim'), findsOneWidget);
  });

  testWidgets('kembali dari belakang layar: diberi waktu menyambung lagi', (tester) async {
    await pumpPage(tester, const Size(360, 780));
    await send(tester, connected: false);
    await tester.pump(reconnectGrace);
    expect(find.textContaining('Offline'), findsOneWidget);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.text('Menyambung…'), findsOneWidget);
    await tester.pump(reconnectGrace);
    expect(find.textContaining('Offline'), findsOneWidget);
  });

  testWidgets('HP: baris sendiri di bawah nama Cabang; tetap hidup saat layar melebar', (tester) async {
    await pumpPage(tester, const Size(360, 780));
    await send(tester, connected: true);
    final name = tester.getRect(find.text('Warung A - Pusat'));
    final row = tester.getRect(find.byKey(const Key('sync-indicator')));
    expect(row.top, greaterThanOrEqualTo(name.bottom));
    expect(find.text('Bambang'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('Kasir: Bambang'), findsOneWidget);
    await send(tester, connected: true, pending: true);
    expect(find.text('Mengirim · ada transaksi belum terkirim'), findsOneWidget);
  });
}
