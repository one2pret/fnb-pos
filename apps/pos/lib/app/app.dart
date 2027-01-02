import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/business_signup/business_registration_repository.dart';
import '../features/business_signup/register_business_cubit.dart';
import '../features/business_signup/register_business_page.dart';
import '../features/business_signup/sign_up_cubit.dart';
import '../features/business_signup/sign_up_page.dart';
import '../features/daily_sales/daily_sales_page.dart';
import '../features/daily_sales/daily_sales_repository.dart';
import '../features/menu_admin/menu_admin_cubit.dart';
import '../features/menu_admin/menu_admin_page.dart';
import '../features/menu_admin/menu_admin_repository.dart';
import '../features/device/detach_device_page.dart';
import '../features/device/device_auth.dart';
import '../features/device/device_detacher.dart';
import '../features/sales/open_shift_page.dart';
import '../features/sales/order_history_page.dart';
import '../features/sales/sales_repository.dart';
import '../features/shift_monitor/shift_monitor_page.dart';
import '../features/shift_monitor/shift_monitor_repository.dart';
import '../features/staff_pin/staff_pin_cubit.dart';
import '../features/staff_pin/staff_pin_page.dart';
import '../features/staff_pin/staff_repository.dart';
import '../features/table_admin/table_admin_cubit.dart';
import '../features/table_admin/table_admin_page.dart';
import '../features/table_admin/table_admin_repository.dart';
import '../sync/relistenable.dart';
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
import '../features/printer/receipt_printer.dart';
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
    this.staff,
    this.shifts,
    this.dailySales,
    this.tableAdmin,
    this.menuAdmin,
    this.ownerArea,
    this.businessRegistration,
  });

  final OwnerAuthRepository ownerAuth;
  final OutletRepository outlets;
  final DeviceRegistry devices;
  final DeviceRegistrationStore deviceStore;

  /// Login sebagai akun perangkat setelah pendaftaran (ADR-0006).
  final DeviceAuth deviceAuth;

  /// Membuka database lokal + sinkron PowerSync untuk perangkat terdaftar. Dipanggil setelah
  /// tablet login sebagai akun perangkat. null = belum dikonfigurasi → menu contoh.
  final Future<SyncSession> Function(DeviceRegistration device)? openSync;

  /// Mengatur PIN staf (owner/manager, butuh internet). null = tombol tidak tampil.
  final StaffRepository? staff;

  /// Pantau Shift (owner/manager, butuh internet). null = tombol tidak tampil.
  final ShiftMonitorRepository? shifts;

  /// Laporan harian (owner/manager, butuh internet). null = tombol tidak tampil.
  final DailySalesRepository? dailySales;

  /// Kelola menu (owner, butuh internet). null = tombol tidak tampil.
  final MenuAdminRepository? menuAdmin;

  /// Kelola meja Cabang (owner/manager, butuh internet). null = tombol tidak tampil.
  final TableAdminRepository? tableAdmin;

  /// Akses owner/manager dari perangkat yang SUDAH terdaftar. Sesinya terpisah dari akun perangkat,
  /// supaya sinkron dan pengiriman transaksi kasir tidak terganggu. null = tombol tidak tampil.
  final OwnerArea? ownerArea;

  /// Pendaftaran usaha baru dari layar login (butuh internet). null = tombol tidak tampil.
  final BusinessRegistrationRepository? businessRegistration;
}

/// Layanan untuk owner/manager di perangkat kasir; sesi hanya di memori, hilang saat keluar.
class OwnerArea {
  const OwnerArea({
    required this.auth,
    required this.outlets,
    required this.staff,
    required this.shifts,
    required this.dailySales,
    required this.devices,
    this.menuAdmin,
    this.tableAdmin,
  });

  final OwnerAuthRepository auth;
  final OutletRepository outlets;
  final StaffRepository staff;
  final ShiftMonitorRepository shifts;
  final DailySalesRepository dailySales;
  final DeviceRevoker devices;

  /// Kelola menu. null = tombol tidak tampil.
  final MenuAdminRepository? menuAdmin;

  /// Kelola meja. null = tombol tidak tampil.
  final TableAdminRepository? tableAdmin;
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
    this.receiptPrinter,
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

  /// Printer struk Bluetooth perangkat ini. null = tombol cetak dan menu printer tidak tampil.
  final ReceiptPrinter? receiptPrinter;

  @override
  Widget build(BuildContext context) {
    final s = server;
    final reg = registration;
    final printer = receiptPrinter;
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
      builder: printer == null ? null : (context, child) => ReceiptPrinterScope(printer: printer, child: child!),
    );
  }

  Widget _ownerLogin(ServerServices s) {
    return BlocProvider(
      create: (_) => OwnerLoginCubit(auth: s.ownerAuth),
      child: OwnerLoginPage(
        onLoggedIn: (context) => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => _outletList(s)),
        ),
        onSignUp: s.businessRegistration == null
            ? null
            : (context) => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => _signUp(s)),
                ),
      ),
    );
  }

  /// Pendaftaran usaha baru, langkah 1: akun owner. Konfirmasi email (bila diminta server)
  /// kembali ke login; selain itu langsung ke data usaha.
  Widget _signUp(ServerServices s) {
    return BlocProvider(
      create: (_) => SignUpCubit(auth: s.ownerAuth),
      child: SignUpPage(
        onBackToLogin: (context) => Navigator.of(context).pop(),
        onSignedIn: (context) => Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => _registerBusiness(s)),
          (_) => false,
        ),
      ),
    );
  }

  /// Pendaftaran usaha baru, langkah 2: nama usaha dan Cabang pertama. Setelah itu owner memilih
  /// Cabang barunya untuk mendaftarkan perangkat ini (alur yang sudah ada).
  Widget _registerBusiness(ServerServices s) {
    return BlocProvider(
      create: (_) => RegisterBusinessCubit(repository: s.businessRegistration!, outlets: s.outlets),
      child: RegisterBusinessPage(
        onRegistered: (context) => Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => _outletList(
              s,
              notice: 'Usaha terdaftar. Ketuk Cabang di bawah untuk mendaftarkan perangkat ini sebagai kasir.',
            ),
          ),
          (_) => false,
        ),
        onSignOut: (context) async {
          final navigator = Navigator.of(context);
          try {
            await s.ownerAuth.signOut();
          } catch (_) {}
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => _ownerLogin(s)),
            (_) => false,
          );
        },
      ),
    );
  }

  Widget _outletList(ServerServices s, {String? notice}) {
    return BlocProvider(
      create: (_) => OutletListCubit(repository: s.outlets)..load(),
      child: OutletListPage(
        notice: notice,
        onRegisterBusiness: s.businessRegistration == null
            ? null
            : (context) => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => _registerBusiness(s)),
                ),
        onSelected: (context, outlet) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => _registerDevice(s, outlet)),
        ),
        onManagePins: s.staff == null
            ? null
            : (context, outlet) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider(
                      create: (_) => StaffPinCubit(repository: s.staff!, outlet: outlet)..load(),
                      child: const StaffPinPage(),
                    ),
                  ),
                ),
        onMonitorShifts: s.shifts == null
            ? null
            : (context, outlet) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ShiftMonitorPage(outletId: outlet.id, outletName: outlet.name, repository: s.shifts!),
                  ),
                ),
        onDailySales: switch (s.dailySales) {
          null => null,
          final repository => (context, outlet) => _openDailySales(context, outlet, repository),
        },
        onManageMenu: switch (s.menuAdmin) {
          null => null,
          final repository => (context, outlet) => _openMenuAdmin(context, outlet, repository),
        },
        onManageTables: switch (s.tableAdmin) {
          null => null,
          final repository => (context, outlet) => _openTableAdmin(context, outlet, repository),
        },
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

  void _openDailySales(BuildContext context, Outlet outlet, DailySalesRepository repository) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => DailySalesPage(outletId: outlet.id, outletName: outlet.name, repository: repository),
    ));
  }

  void _openMenuAdmin(BuildContext context, Outlet outlet, MenuAdminRepository repository) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => MenuAdminCubit(repository: repository, tenantId: outlet.tenantId)..load(),
        child: const MenuAdminPage(),
      ),
    ));
  }

  void _openTableAdmin(BuildContext context, Outlet outlet, TableAdminRepository repository) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) =>
            TableAdminCubit(repository: repository, tenantId: outlet.tenantId, outletId: outlet.id)..load(),
        child: TableAdminPage(outletName: outlet.name),
      ),
    ));
  }

  void _openOwnerArea(
    BuildContext context,
    OwnerArea area,
    ServerServices s,
    DeviceRegistration reg,
    Future<SyncSession>? session,
  ) {
    void detach(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => DetachDevicePage(
            registration: reg,
            detach: DeviceDetacher(
              registration: reg,
              revoker: area.devices,
              store: s.deviceStore,
              auth: s.deviceAuth,
              session: session,
            ).detach,
            onDetached: (context) {
              unawaited(area.auth.signOut().catchError((Object _) {}));
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute<void>(builder: (_) => _ownerLogin(s)),
                (_) => false,
              );
            },
          ),
        ));
    void monitor(BuildContext context, Outlet outlet) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ShiftMonitorPage(outletId: outlet.id, outletName: outlet.name, repository: area.shifts),
          ),
        );
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => OwnerLoginCubit(auth: area.auth),
        child: OwnerLoginPage(
          onCancel: (context) => Navigator.of(context).pop(),
          onLoggedIn: (context) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            // Keluar lewat tombol mana pun (termasuk tombol kembali HP) menghapus sesi owner.
            builder: (_) => PopScope<void>(
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) unawaited(area.auth.signOut().catchError((Object _) {}));
              },
              child: BlocProvider(
                create: (_) => OutletListCubit(repository: area.outlets)..load(),
                child: OutletListPage(
                  title: 'Owner / Manager',
                  onSelected: monitor,
                  onMonitorShifts: monitor,
                  onDailySales: (context, outlet) => _openDailySales(context, outlet, area.dailySales),
                  onManageMenu: switch (area.menuAdmin) {
                    null => null,
                    final repository => (context, outlet) => _openMenuAdmin(context, outlet, repository),
                  },
                  onManageTables: switch (area.tableAdmin) {
                    null => null,
                    final repository => (context, outlet) => _openTableAdmin(context, outlet, repository),
                  },
                  onManagePins: (context, outlet) => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => BlocProvider(
                      create: (_) => StaffPinCubit(repository: area.staff, outlet: outlet)..load(),
                      child: const StaffPinPage(),
                    ),
                  )),
                  onSignOut: (context) => Navigator.of(context).pop(),
                  footer: Builder(
                    builder: (context) => ListTile(
                      key: const Key('this-device'),
                      leading: const Icon(Icons.tablet_android),
                      title: Text('Perangkat ini: ${reg.deviceName}'),
                      subtitle: Text(reg.outlet.name),
                      trailing: TextButton(
                        key: const Key('detach-device'),
                        onPressed: () => detach(context),
                        child: const Text('Lepas'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )),
        ),
      ),
    ));
  }

  Widget _registeredHome(DeviceRegistration reg, ServerServices s) {
    final open = s.openSync;
    final session = open?.call(reg);
    final onOwnerArea = switch (s.ownerArea) {
      null => null,
      final area => (BuildContext context) => _openOwnerArea(context, area, s, reg, session),
    };
    return switch (reg.mode) {
      DeviceMode.pos => _cashierFlow(
          reg.outlet.name,
          reg.outlet.pricing,
          menu: session == null ? null : LazyMenuRepository(session.then((x) => x.menu)),
          cashiers: session == null ? null : LazyCashierDirectory(session.then((x) => x.cashiers)),
          pins: session == null ? null : LazyPinVerifier(session.then((x) => x.pins)),
          sales: session == null ? null : LazySalesRepository(session.then((x) => x.sales)),
          pricingUpdates: session == null ? null : () => watchWhenReady(session, (x) => x.pricing),
          syncStatus: session == null ? null : () => watchWhenReady(session, (x) => x.status),
          onOwnerArea: onOwnerArea,
        ),
      DeviceMode.kds => KdsPlaceholderPage(
          outletName: reg.outlet.name,
          deviceName: reg.deviceName,
          onOwnerArea: onOwnerArea,
        ),
    };
  }

  /// Login PIN kasir lalu layar order untuk satu Cabang.
  /// Perangkat terdaftar + sinkron: staf, PIN, dan menu dari database lokal. Selain itu data contoh.
  Widget _cashierFlow(
    String name,
    OutletPricing pricing, {
    MenuRepository? menu,
    CashierDirectory? cashiers,
    PinVerifier? pins,
    SalesRepository? sales,
    Stream<SyncSnapshot> Function()? syncStatus,
    Stream<OutletPricing> Function()? pricingUpdates,
    void Function(BuildContext context)? onOwnerArea,
  }) {
    return BlocProvider(
      create: (_) => PinLoginCubit(directory: cashiers ?? cashierDirectory, verifier: pins ?? pinVerifier)..load(),
      child: PinLoginPage(
        openShift: sales?.watchOpenShift(),
        onOwnerArea: onOwnerArea,
        onLoggedIn: (context, cashier) {
          final navigator = Navigator.of(context);
          // Kembali ke layar PIN dan membuang semua layar kasir sebelumnya.
          void logout() => navigator.pushAndRemoveUntil(
                MaterialPageRoute<void>(
                  builder: (_) => _cashierFlow(name, pricing,
                      menu: menu,
                      cashiers: cashiers,
                      pins: pins,
                      sales: sales,
                      syncStatus: syncStatus,
                      pricingUpdates: pricingUpdates,
                      onOwnerArea: onOwnerArea),
                ),
                (_) => false,
              );
          navigator.pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) {
              final order = BlocProvider(
                create: (_) => CartCubit(pricing: pricing, pricingUpdates: pricingUpdates?.call()),
                child: OrderPage(
                  outletName: name,
                  cashierName: cashier.name,
                  menuRepository: menu ?? menuRepository,
                  syncStatus: syncStatus?.call(),
                  sales: sales,
                  staff: cashiers ?? cashierDirectory,
                  pins: pins ?? pinVerifier,
                  onLogout: sales == null ? null : logout,
                  onHistory: sales == null
                      ? null
                      : (context) => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => OrderHistoryPage(
                                sales: sales,
                                staff: cashiers ?? cashierDirectory,
                                pins: pins ?? pinVerifier,
                              ),
                            ),
                          ),
                ),
              );
              if (sales == null) return order;
              return ShiftGate(
                sales: sales,
                cashierId: cashier.userId,
                cashierName: cashier.name,
                outletName: name,
                onLogout: logout,
                child: order,
              );
            },
          ),
        );
        },
      ),
    );
  }
}
