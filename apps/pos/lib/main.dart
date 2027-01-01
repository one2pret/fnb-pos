import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/isolated_client.dart';
import 'app/sample_data.dart';
import 'app/supabase_config.dart';
import 'features/business_signup/supabase_business_registration_repository.dart';
import 'features/daily_sales/daily_sales_repository.dart';
import 'features/device/device_auth.dart';
import 'features/device/device_registration.dart';
import 'features/device/device_registry.dart';
import 'features/device/device_store.dart';
import 'features/menu_admin/menu_admin_repository.dart';
import 'features/order/menu_repository.dart';
import 'features/outlets/supabase_outlet_repository.dart';
import 'features/owner_login/supabase_owner_auth_repository.dart';
import 'features/pin_login/pin_login_repository.dart';
import 'features/printer/printer_settings.dart';
import 'features/printer/printer_transport_platform.dart';
import 'features/printer/receipt_printer.dart';
import 'features/shift_monitor/shift_monitor_repository.dart';
import 'features/staff_pin/staff_repository.dart';
import 'features/table_admin/table_admin_repository.dart';
import 'sync/powersync_sync.dart';
import 'sync/sync_session.dart';

/// Dengan --dart-define Supabase: perangkat terdaftar → langsung login PIN Cabangnya;
/// belum terdaftar → login owner → pilih Cabang → daftarkan perangkat.
/// Tanpa itu: mode demo langsung ke login PIN dengan data contoh (lib/app/sample_data.dart).
/// Dengan --dart-define POWERSYNC_URL: menu perangkat terdaftar dibaca dari database lokal tersinkron.
/// Staf dan PIN juga dari database lokal (#8).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = SupabaseConfig.fromEnvironment();

  ServerServices? server;
  DeviceRegistration? registration;
  if (config != null) {
    await Supabase.initialize(url: config.url, publishableKey: config.publishableKey);
    final client = Supabase.instance.client;
    final store = SecureDeviceRegistrationStore();
    const powerSyncUrl = String.fromEnvironment('POWERSYNC_URL');
    final opened = <String, Future<SyncSession>>{};
    // Klien kedua khusus owner di perangkat terdaftar: sesi hanya di memori, tidak menimpa sesi perangkat.
    final ownerClient = isolatedSupabaseClient(url: config.url, publishableKey: config.publishableKey);
    server = ServerServices(
      ownerAuth: SupabaseOwnerAuthRepository(client),
      outlets: SupabaseOutletRepository(client),
      devices: SupabaseDeviceRegistry(client),
      deviceStore: store,
      deviceAuth: SupabaseDeviceAuth(client),
      staff: SupabaseStaffRepository(client),
      shifts: SupabaseShiftMonitorRepository(client),
      dailySales: SupabaseDailySalesRepository(client),
      tableAdmin: SupabaseTableAdminRepository(client),
      menuAdmin: SupabaseMenuAdminRepository(client),
      businessRegistration: SupabaseBusinessRegistrationRepository(client),
      ownerArea: OwnerArea(
        auth: SupabaseOwnerAuthRepository(ownerClient),
        outlets: SupabaseOutletRepository(ownerClient),
        staff: SupabaseStaffRepository(ownerClient),
        shifts: SupabaseShiftMonitorRepository(ownerClient),
        dailySales: SupabaseDailySalesRepository(ownerClient),
        devices: SupabaseDeviceRevoker(ownerClient),
        menuAdmin: SupabaseMenuAdminRepository(ownerClient),
        tableAdmin: SupabaseTableAdminRepository(ownerClient),
      ),
      // Dibuka sekali per perangkat terdaftar; tanpa POWERSYNC_URL → menu contoh.
      openSync: powerSyncUrl.isEmpty
          ? null
          : (device) => opened.putIfAbsent(
              device.deviceId,
              () => PowerSyncSync.open(client: client, endpoint: powerSyncUrl, device: device)
                  .then((sync) => sync.session),
            ),
    );
    registration = await store.load();
    final credentials = registration?.credentials;
    if (credentials != null) {
      // Sesi perangkat biasanya masih ada (diperpanjang otomatis). Bila hilang, login ulang
      // dengan akun perangkat tersimpan — tanpa owner. Offline: lanjut, dicoba lagi nanti.
      try {
        await server.deviceAuth.ensureSignedIn(credentials);
      } catch (_) {}
    }
  }

  runApp(
    PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: const InMemoryPinVerifier(samplePins),
      menuRepository: const InMemoryMenuRepository(sampleMenu),
      server: server,
      registration: registration,
      // Printer milik perangkat ini; di browser (preview) hanya pratinjau.
      receiptPrinter: ReceiptPrinter(
        store: SecurePrinterSettingsStore(),
        transport: createPlatformPrinterTransport(),
      ),
    ),
  );
}
