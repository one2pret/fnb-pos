import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/order/cart_cubit.dart';
import '../features/order/menu_repository.dart';
import '../features/order/order_page.dart';
import '../features/outlets/outlet_list_cubit.dart';
import '../features/outlets/outlet_list_page.dart';
import '../features/outlets/outlet_repository.dart';
import '../features/owner_login/owner_auth_repository.dart';
import '../features/owner_login/owner_login_cubit.dart';
import '../features/owner_login/owner_login_page.dart';
import '../features/pin_login/pin_login_cubit.dart';
import '../features/pin_login/pin_login_page.dart';
import '../features/pin_login/pin_login_repository.dart';
import 'theme.dart';

/// Akar aplikasi. Sumber data disuntikkan supaya tes dan produksi memakai jalur yang sama.
///
/// Bila [ownerAuth] dan [outletRepository] diisi, aplikasi dimulai dari login owner →
/// daftar Cabang → login PIN kasir di Cabang terpilih. Bila tidak, langsung ke login PIN
/// dengan [outletName]/[outletPricing] (mode demo tanpa server).
class PosApp extends StatelessWidget {
  const PosApp({
    super.key,
    required this.outletName,
    required this.outletPricing,
    required this.cashierDirectory,
    required this.pinVerifier,
    required this.menuRepository,
    this.ownerAuth,
    this.outletRepository,
  });

  final String outletName;

  /// Pengaturan hitung Cabang (PB1, service, pembulatan) — kolom tabel `outlets`.
  final OutletPricing outletPricing;
  final CashierDirectory cashierDirectory;
  final PinVerifier pinVerifier;
  final MenuRepository menuRepository;
  final OwnerAuthRepository? ownerAuth;
  final OutletRepository? outletRepository;

  @override
  Widget build(BuildContext context) {
    final auth = ownerAuth;
    final outlets = outletRepository;
    return MaterialApp(
      title: 'POS F&B',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      home: (auth != null && outlets != null)
          ? _ownerLogin(auth, outlets)
          : _cashierFlow(outletName, outletPricing),
    );
  }

  Widget _ownerLogin(OwnerAuthRepository auth, OutletRepository outlets) {
    return BlocProvider(
      create: (_) => OwnerLoginCubit(auth: auth),
      child: OwnerLoginPage(
        onLoggedIn: (context) => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => _outletList(auth, outlets)),
        ),
      ),
    );
  }

  Widget _outletList(OwnerAuthRepository auth, OutletRepository outlets) {
    return BlocProvider(
      create: (_) => OutletListCubit(repository: outlets)..load(),
      child: OutletListPage(
        onSelected: (context, outlet) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => _cashierFlow(outlet.name, outlet.pricing)),
        ),
        onSignOut: (context) async {
          final navigator = Navigator.of(context);
          await auth.signOut();
          navigator.pushReplacement(
            MaterialPageRoute<void>(builder: (_) => _ownerLogin(auth, outlets)),
          );
        },
      ),
    );
  }

  /// Login PIN kasir lalu layar order untuk satu Cabang.
  /// Kasir dan menu masih data contoh sampai sinkronisasi offline (#7, #8) selesai.
  Widget _cashierFlow(String name, OutletPricing pricing) {
    return BlocProvider(
      create: (_) => PinLoginCubit(directory: cashierDirectory, verifier: pinVerifier)..load(),
      child: PinLoginPage(
        onLoggedIn: (context, cashier) => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => BlocProvider(
              create: (_) => CartCubit(pricing: pricing),
              child: OrderPage(
                outletName: name,
                cashierName: cashier.name,
                menuRepository: menuRepository,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
