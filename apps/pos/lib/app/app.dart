import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/device/device_auth.dart';
import '../sync/sync_session.dart';
import '../sync/sync_state.dart';
import '../features/device/device_registration.dart';
import '../features/device/device_registry.dart';
import '../features/device/device_store.dart';
import '../features/device/kds_placeholder_page.dart';
import '../features/device/register_device_cubit.dart';
import '../features/device/register_device_page.dart';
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

/// Sambungan ke server untuk login owner dan pendaftaran perangkat.
/// null = mode demo tanpa server.
class ServerServices {
  const ServerServices({
    required this.ownerAuth,
    required this.outlets,
    required this.devices,
    required this.deviceStore,
    required this.deviceAuth,
    this.openSync,
  });

  final OwnerAuthRepository ownerAuth;
  final OutletRepository outlets;
  final DeviceRegistry devices;
  final DeviceRegistrationStore deviceStore;

  /// Login sebagai akun perangkat setelah pendaftaran (ADR-0006).
  final DeviceAuth deviceAuth;

  /// Membuka database lokal + sinkron PowerSync untuk perangkat terdaftar. Dipanggil setelah
  /// tablet login sebagai akun perangkat. null = belum dikonfigurasi → menu contoh.
  final Future<SyncSession> Function()? openSync;
}

/// Akar aplikasi. Sumber data disuntikkan supaya tes dan produksi memakai jalur yang sama.
///
/// Dengan [server]:
/// - perangkat sudah terdaftar ([registration] berisi akun perangkat) → langsung login PIN Cabang itu;
/// - belum → login owner → pilih Cabang → daftarkan perangkat → login PIN.
/// Tanpa [server]: mode demo, langsung login PIN dengan [outletName]/[outletPricing].
class PosApp extends StatelessWidget {
  const PosApp({
    super.key,
    required this.outletName,
    required this.outletPricing,
    required this.cashierDirectory,
    required this.pinVerifier,
    required this.menuRepository,
    this.server,
    this.registration,
  });

  final String outletName;

  /// Pengaturan hitung Cabang (PB1, service, pembulatan) — kolom tabel `outlets`.
  final OutletPricing outletPricing;
  final CashierDirectory cashierDirectory;
  final PinVerifier pinVerifier;
  final MenuRepository menuRepository;
  final ServerServices? server;

  /// Hasil pendaftaran yang tersimpan di perangkat (dibaca saat aplikasi dibuka).
  final DeviceRegistration? registration;

  @override
  Widget build(BuildContext context) {
    final s = server;
    final reg = registration;
    final Widget home;
    if (s == null) {
      home = _cashierFlow(outletName, outletPricing);
    } else if (reg != null && reg.credentials != null) {
      home = _registeredHome(reg, s);
    } else {
      home = _ownerLogin(s);
    }
    return MaterialApp(
      title: 'POS F&B',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      home: home,
    );
  }

  Widget _ownerLogin(ServerServices s) {
    return BlocProvider(
      create: (_) => OwnerLoginCubit(auth: s.ownerAuth),
      child: OwnerLoginPage(
        onLoggedIn: (context) => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => _outletList(s)),
        ),
      ),
    );
  }

  Widget _outletList(ServerServices s) {
    return BlocProvider(
      create: (_) => OutletListCubit(repository: s.outlets)..load(),
      child: OutletListPage(
        onSelected: (context, outlet) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => _registerDevice(s, outlet)),
        ),
        onSignOut: (context) async {
          final navigator = Navigator.of(context);
          await s.ownerAuth.signOut();
          navigator.pushReplacement(
            MaterialPageRoute<void>(builder: (_) => _ownerLogin(s)),
          );
        },
      ),
    );
  }

  Widget _registerDevice(ServerServices s, Outlet outlet) {
    return BlocProvider(
      create: (_) => RegisterDeviceCubit(outlet: outlet, registry: s.devices),
      child: RegisterDevicePage(
        onRegistered: (context, reg) async {
          final navigator = Navigator.of(context);
          await s.deviceStore.save(reg);
          // Sesi owner tidak dibiarkan di perangkat kasir: kasir tidak boleh punya hak owner.
          try {
            await s.ownerAuth.signOut();
          } catch (_) {
            // Gagal logout (offline) tidak menghalangi; sesi kedaluwarsa sendiri.
          }
          // Login sebagai akun perangkat (hak setara kasir, hanya Cabang ini).
          // Gagal (mis. sinyal putus) tidak menghalangi: dicoba lagi saat aplikasi dibuka.
          final credentials = reg.credentials;
          if (credentials != null) {
            try {
              await s.deviceAuth.ensureSignedIn(credentials);
            } catch (_) {}
          }
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => _registeredHome(reg, s)),
            (_) => false,
          );
        },
      ),
    );
  }

  Widget _registeredHome(DeviceRegistration reg, ServerServices s) {
    final open = s.openSync;
    final session = open?.call();
    return switch (reg.mode) {
      DeviceMode.pos => _cashierFlow(
          reg.outlet.name,
          reg.outlet.pricing,
          menu: session == null ? null : LazyMenuRepository(session.then((x) => x.menu)),
          syncStatus: session == null ? null : () => Stream.fromFuture(session).asyncExpand((x) => x.status),
        ),
      DeviceMode.kds => KdsPlaceholderPage(outletName: reg.outlet.name, deviceName: reg.deviceName),
    };
  }

  /// Login PIN kasir lalu layar order untuk satu Cabang.
  /// Kasir dan menu masih data contoh sampai sinkronisasi offline (#7, #8) selesai.
  Widget _cashierFlow(
    String name,
    OutletPricing pricing, {
    MenuRepository? menu,
    Stream<SyncSnapshot> Function()? syncStatus,
  }) {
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
                menuRepository: menu ?? menuRepository,
                syncStatus: syncStatus?.call(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
