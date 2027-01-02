import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/uuid.dart';
import '../features/device/device_auth.dart';
import '../features/device/device_registration.dart';
import '../features/order/menu_repository.dart';
import 'crud_uploader.dart';
import 'menu_assembler.dart';
import 'powersync_sales.dart';
import 'relistenable.dart';
import 'sync_session.dart';
import 'synced_staff.dart';
import 'sync_schema.dart';
import 'sync_state.dart';

/// Kredensial PowerSync = token sesi Supabase milik AKUN PERANGKAT (ADR-0006).
/// Sync Streams menyaring data berdasarkan akun ini. Tidak ada kunci rahasia di aplikasi.
class SupabasePowerSyncConnector extends PowerSyncBackendConnector {
  SupabasePowerSyncConnector(this._client, this._endpoint, this._credentials);

  final SupabaseClient _client;
  final String _endpoint;
  final DeviceCredentials? _credentials;

  /// Sesi bisa hilang atau tertimpa akun lain (web: tab lain login owner). Pastikan kembali ke
  /// akun perangkat sebelum sinkron, supaya Order tidak pernah terkirim atas nama owner.
  Future<void> _ensureDeviceSession() async {
    final credentials = _credentials;
    if (credentials != null) await SupabaseDeviceAuth(_client).ensureSignedIn(credentials);
  }

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    await _ensureDeviceSession();
    var session = _client.auth.currentSession;
    if (session == null) return null;
    if (session.isExpired) {
      session = (await _client.auth.refreshSession()).session;
      if (session == null) return null;
    }
    return PowerSyncCredentials(
      endpoint: _endpoint,
      token: session.accessToken,
      userId: session.user.id,
      expiresAt: session.expiresAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000),
    );
  }

  @override
  void invalidateCredentials() {
    unawaited(_client.auth.refreshSession().then((_) {}, onError: (_) {}));
  }

  /// Mengirim Shift, Order, dan bill terbuka dari antrean lokal. Bila melempar, PowerSync mencoba lagi nanti
  /// dan antrean tetap utuh.
  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final remote = SupabaseRemoteTables(_client);
    while (true) {
      final tx = await database.getNextCrudTransaction();
      if (tx == null) return;
      await _ensureDeviceSession();
      await uploadOps([
        for (final e in tx.crud)
          if (e.op == UpdateType.delete)
            throw StateError('Perangkat tidak pernah menghapus data ${e.table}')
          else
            (isUpdate: e.op == UpdateType.patch, table: e.table, id: e.id, data: {...?e.opData}),
      ], remote);
      await tx.complete();
    }
  }
}

/// [RemoteTables] lewat API Supabase dengan sesi akun perangkat; RLS dan trigger server berlaku.
class SupabaseRemoteTables implements RemoteTables {
  SupabaseRemoteTables(this._client);

  final SupabaseClient _client;

  @override
  Future<void> insertIfAbsent(String table, Map<String, Object?> row) =>
      _client.from(table).upsert(row, onConflict: 'id', ignoreDuplicates: true);

  @override
  Future<void> update(String table, String id, Map<String, Object?> changes) async {
    // 0 baris = ditolak RLS atau baris belum ada; tanpa pemeriksaan ini gagalnya tidak terlihat.
    final rows = await _client.from(table).update(changes).eq('id', id).select('id');
    if (rows.isEmpty) throw StateError('Perubahan $table/$id tidak diterima server');
  }

  @override
  Future<String?> statusOf(String table, String id) async {
    final hasStatus = tablesWithStatus.contains(table);
    final row = await _client.from(table).select(hasStatus ? 'id, status' : 'id').eq('id', id).maybeSingle();
    if (row == null) return null;
    return hasStatus ? row['status'] as String : '';
  }
}

/// Database lokal terenkripsi + sambungan sinkron untuk perangkat terdaftar.
class PowerSyncSync {
  PowerSyncSync._(this.db, this.device);

  /// Tanpa sambungan ke server.
  @visibleForTesting
  PowerSyncSync.forTest(this.db, this.device);

  final PowerSyncDatabase db;
  final DeviceRegistration device;

  static const _keyName = 'fnb_pos.local_db_key.v1';

  /// Satu database per jalannya aplikasi; dipakai lagi bila perangkat dilepas lalu didaftarkan ulang.
  static PowerSyncDatabase? _shared;

  /// Membuka database lokal (kunci enkripsi acak, disimpan di secure storage) dan mulai sinkron.
  /// Membuka database tidak butuh internet; sinkron berjalan sendiri saat sinyal ada.
  static Future<PowerSyncSync> open({
    required SupabaseClient client,
    required String endpoint,
    required DeviceRegistration device,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    final db = _shared ??= await _openDatabase(storage);
    unawaited(db.connect(connector: SupabasePowerSyncConnector(client, endpoint, device.credentials)));
    return PowerSyncSync._(db, device);
  }

  static Future<PowerSyncDatabase> _openDatabase(FlutterSecureStorage storage) async {
    var key = await storage.read(key: _keyName);
    if (key == null || key.isEmpty) {
      key = '${newUuidV4()}${newUuidV4()}';
      await storage.write(key: _keyName, value: key);
    }
    // Web: nama database di penyimpanan browser; Android: file di folder privat aplikasi.
    final path = kIsWeb ? 'fnb_pos.db' : '${(await getApplicationSupportDirectory()).path}/fnb_pos.db';
    final db = PowerSyncDatabase(
      schema: syncSchema,
      path: path,
      encryption: EncryptionOptions(key: key),
    );
    await db.initialize();
    return db;
  }

  MenuRepository get menu => PowerSyncMenuRepository(db);

  SyncSession get session => SyncSession(
        menu: menu,
        status: status,
        cashiers: SyncedCashierDirectory(db),
        pins: SyncedPinVerifier(db),
        sales: PowerSyncSalesRepository(db, device),
        pricing: relistenable(() => watchOutletPricing(db, device.outlet.id)),
        hasPendingUploads: () => hasPendingUploads(db),
        wipe: db.disconnectAndClear,
      );

  /// Status baru dikirim saat koneksi berubah atau ada Shift/Order yang disimpan.
  Stream<SyncSnapshot> get status => relistenable(_watchStatus);

  Stream<SyncSnapshot> _watchStatus() {
    late final StreamController<SyncSnapshot> out;
    final subs = <StreamSubscription<void>>[];
    Future<void> push() async {
      final stats = await db.getUploadQueueStats();
      if (out.isClosed) return;
      final s = db.currentStatus;
      out.add(SyncSnapshot(
        connected: s.connected,
        lastSyncedAt: s.lastSyncedAt,
        hasPendingUploads: stats.count > 0,
      ));
    }

    out = StreamController<SyncSnapshot>(
      onListen: () {
        subs
          ..add(db.statusStream.listen((_) => push()))
          ..add(db.onChange(const ['shifts', 'orders', 'local_receipts', 'open_bills'], triggerImmediately: true)
              .listen((_) => push()));
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }
}

/// Antrean kirim masih berisi Shift/Order.
Future<bool> hasPendingUploads(PowerSyncDatabase db) async => (await db.getUploadQueueStats()).count > 0;

/// Pengaturan hitung Cabang dari SQLite lokal. Tidak mengirim apa pun selama baris Cabang belum
/// tersinkron, sehingga nilai saat pendaftaran perangkat tetap dipakai.
Stream<OutletPricing> watchOutletPricing(PowerSyncDatabase db, String outletId) => db
    .onChange(const ['outlets'], triggerImmediately: true)
    .asyncMap((_) => db.getOptional('SELECT * FROM outlets WHERE id = ?', [outletId]))
    .where((row) => row != null && row['tax_bps'] != null)
    .map((row) => OutletPricing(
          taxBps: row!['tax_bps'] as int,
          pricesIncludeTax: row['prices_include_tax'] == 1,
          serviceChargeBps: (row['service_charge_bps'] as int?) ?? 0,
          taxOnService: row['tax_on_service'] != 0,
          roundingUnit: (row['rounding_unit'] as int?) ?? 0,
        ));

/// Menu dari SQLite lokal; ikut berubah setiap ada data baru masuk dari sinkron.
class PowerSyncMenuRepository implements MenuRepository {
  PowerSyncMenuRepository(this._db);

  final PowerSyncDatabase _db;

  Future<Menu> _load() async {
    Future<List<Map<String, Object?>>> all(String table) async =>
        [for (final row in await _db.getAll('SELECT * FROM $table')) Map<String, Object?>.from(row)];
    return assembleMenu(MenuRows(
      categories: await all('categories'),
      products: await all('products'),
      outletPrices: await all('outlet_prices'),
      modifierGroups: await all('modifier_groups'),
      modifiers: await all('modifiers'),
      productModifierGroups: await all('product_modifier_groups'),
      variants: await all('product_variants'),
    ));
  }

  @override
  Future<Menu> menuForThisOutlet() => _load();

  @override
  Stream<Menu> watchMenu() =>
      _db.onChange(menuTables, triggerImmediately: true).asyncMap((_) => _load());
}
