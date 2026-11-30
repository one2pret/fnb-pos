import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/order/cart_cubit.dart';
import '../features/order/menu_repository.dart';
import '../features/order/order_page.dart';
import '../features/pin_login/pin_login_cubit.dart';
import '../features/pin_login/pin_login_page.dart';
import '../features/pin_login/pin_login_repository.dart';
import 'theme.dart';

/// Akar aplikasi. Sumber data disuntikkan supaya tes dan produksi memakai jalur yang sama.
class PosApp extends StatelessWidget {
  const PosApp({
    super.key,
    required this.outletName,
    required this.outletPricing,
    required this.cashierDirectory,
    required this.pinVerifier,
    required this.menuRepository,
  });

  final String outletName;

  /// Pengaturan hitung Cabang (PB1, service, pembulatan) — kolom tabel `outlets`.
  final OutletPricing outletPricing;
  final CashierDirectory cashierDirectory;
  final PinVerifier pinVerifier;
  final MenuRepository menuRepository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS F&B',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      home: BlocProvider(
        create: (_) => PinLoginCubit(directory: cashierDirectory, verifier: pinVerifier)..load(),
        child: PinLoginPage(
          onLoggedIn: (context, cashier) => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => BlocProvider(
                create: (_) => CartCubit(pricing: outletPricing),
                child: OrderPage(
                  outletName: outletName,
                  cashierName: cashier.name,
                  menuRepository: menuRepository,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
