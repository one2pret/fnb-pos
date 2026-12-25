import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/menu_admin/menu_admin_cubit.dart';
import 'package:fnb_pos/features/menu_admin/menu_admin_repository.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:material_ui/material_ui.dart';

const _pusat = Outlet(id: 'o-1', tenantId: 't-a', name: 'Warung A - Pusat', pricing: OutletPricing(taxBps: 1000));

const _kopi = AdminCategory(id: 'c-kopi', name: 'Kopi', sortOrder: 1);
const _makanan = AdminCategory(id: 'c-makan', name: 'Makanan', sortOrder: 2);
const _kopiSusu = AdminProduct(
  id: 'p-kopi-susu',
  name: 'Es Kopi Susu',
  basePrice: 18000,
  categoryId: 'c-kopi',
  variants: [AdminVariant(id: 'v-reg', productId: 'p-kopi-susu', name: 'Regular', price: 18000, sortOrder: 1)],
);
const _nasgor = AdminProduct(id: 'p-nasgor', name: 'Nasi Goreng', basePrice: 25000, categoryId: 'c-makan');

Future<InMemoryMenuAdminRepository> openMenuAdmin(
  WidgetTester tester, {
  List<AdminCategory> categories = const [_kopi, _makanan],
  List<AdminProduct> products = const [_kopiSusu, _nasgor],
  MenuAdminFailureReason? failWith,
}) async {
  tester.view.physicalSize = const Size(1280, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryMenuAdminRepository(categories: categories, products: products, failWith: failWith);
  await tester.pumpWidget(PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: const InMemoryMenuRepository(sampleMenu),
    cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: const InMemoryPinVerifier(samplePins),
    server: ServerServices(
      ownerAuth: InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'}),
      outlets: InMemoryOutletRepository(const [_pusat]),
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      menuAdmin: repo,
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
  await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('manage-menu-o-1')));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  group('isian', () {
    test('harga rupiah utuh', () {
      expect(parseRupiahInput('25000'), 25000);
      expect(parseRupiahInput('25.000'), 25000);
      expect(parseRupiahInput('Rp 25.000'), 25000);
      expect(parseRupiahInput('0'), 0);
      expect(parseRupiahInput(''), isNull);
      expect(parseRupiahInput('25,5'), isNull);
      expect(parseRupiahInput('-1000'), isNull);
    });

    test('nama wajib, maksimal 60 huruf', () {
      expect(validateMenuName('  Es Teh '), isNull);
      expect(validateMenuName('   '), 'Nama wajib diisi.');
      expect(validateMenuName('a' * 61), 'Nama maksimal 60 huruf.');
    });

    test('kode galat server → alasan', () {
      expect(reasonForPostgrestCode('42501'), MenuAdminFailureReason.forbidden);
      expect(reasonForPostgrestCode('23505'), MenuAdminFailureReason.unknown);
    });
  });

  test('katalog dari baris: yang dihapus dibuang, urutan, kategori terhapus → Lainnya', () {
    final catalog = catalogFromRows(
      categories: [
        {'id': 'c2', 'name': 'Minuman', 'sort_order': 2, 'deleted_at': null},
        {'id': 'c1', 'name': 'Makanan', 'sort_order': 1, 'deleted_at': null},
        {'id': 'c3', 'name': 'Lama', 'sort_order': 0, 'deleted_at': '2026-12-01'},
      ],
      products: [
        {'id': 'p2', 'name': 'teh', 'base_price': 5000, 'category_id': 'c2', 'is_active': true, 'deleted_at': null},
        {'id': 'p1', 'name': 'Bakso', 'base_price': 20000, 'category_id': 'c3', 'is_active': false, 'deleted_at': null},
        {'id': 'p9', 'name': 'Hapus', 'base_price': 1, 'category_id': 'c1', 'is_active': true, 'deleted_at': 'x'},
      ],
      variants: [
        {'id': 'v2', 'product_id': 'p2', 'name': 'Besar', 'price': 8000, 'sort_order': 2, 'deleted_at': null},
        {'id': 'v1', 'product_id': 'p2', 'name': 'Kecil', 'price': 5000, 'sort_order': 1, 'deleted_at': null},
        {'id': 'v3', 'product_id': 'p2', 'name': 'Jumbo', 'price': 9000, 'sort_order': 3, 'deleted_at': 'x'},
      ],
    );
    expect(catalog.categories.map((c) => c.name), ['Makanan', 'Minuman']);
    expect(catalog.products.map((p) => p.name), ['Bakso', 'teh']);
    expect(catalog.products.first.isActive, isFalse);
    expect(catalog.products.last.variants.map((v) => v.name), ['Kecil', 'Besar']);
    final grouped = catalog.productsByCategory();
    expect(grouped[null]!.map((p) => p.id), ['p1']);
    expect(grouped['c2']!.map((p) => p.id), ['p2']);
  });

  test('kategori baru diletakkan paling akhir; varian baru setelah varian terakhir', () async {
    final repo = InMemoryMenuAdminRepository(categories: const [_kopi, _makanan], products: const [_kopiSusu]);
    final cubit = MenuAdminCubit(repository: repo, tenantId: 't-a');
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.saveCategory(name: 'Camilan');
    expect(cubit.state.catalog.categories.map((c) => '${c.name} ${c.sortOrder}'), ['Kopi 1', 'Makanan 2', 'Camilan 3']);

    await cubit.saveVariant(productId: 'p-kopi-susu', name: 'Large', price: 22000);
    expect(
      cubit.state.product('p-kopi-susu')!.variants.map((v) => '${v.name} ${v.sortOrder}'),
      ['Regular 1', 'Large 2'],
    );
  });

  testWidgets('owner membuka kelola menu dari daftar Cabang', (tester) async {
    await openMenuAdmin(tester);
    expect(find.text('Kelola menu'), findsOneWidget);
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('1 varian: Regular Rp18.000'), findsOneWidget);
    expect(find.text('Rp25.000'), findsOneWidget);
  });

  testWidgets('menu kosong → ajakan menambah kategori', (tester) async {
    await openMenuAdmin(tester, categories: const [], products: const []);
    expect(find.byKey(const Key('menu-empty')), findsOneWidget);
  });

  testWidgets('tambah kategori', (tester) async {
    await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('add-category')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('category-name')), 'Camilan');
    await tester.tap(find.byKey(const Key('dialog-save')));
    await tester.pumpAndSettle();

    expect(find.text('Kategori tersimpan.'), findsOneWidget);
    expect(find.text('Camilan'), findsOneWidget);
  });

  testWidgets('tambah produk lalu variannya', (tester) async {
    final repo = await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('add-product')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('variants-after-save')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('product-name')), 'Kopi Aren');
    await tester.enterText(find.byKey(const Key('product-price')), '20000');
    await tester.tap(find.byKey(const Key('save-product')));
    await tester.pumpAndSettle();

    final saved = (await repo.load('t-a')).products.firstWhere((p) => p.name == 'Kopi Aren');
    expect(saved.basePrice, 20000);
    expect(saved.categoryId, 'c-kopi', reason: 'kategori pertama terpilih otomatis');
    expect(find.byKey(const Key('add-variant')), findsOneWidget);

    await tapVisible(tester, const Key('add-variant'));
    await tester.enterText(find.byKey(const Key('variant-name')), 'Large');
    await tester.enterText(find.byKey(const Key('variant-price')), '24000');
    await tester.tap(find.byKey(const Key('dialog-save')));
    await tester.pumpAndSettle();

    expect(find.text('Varian tersimpan.'), findsOneWidget);
    final withVariant = (await repo.load('t-a')).products.firstWhere((p) => p.name == 'Kopi Aren');
    expect(withVariant.variants.map((v) => '${v.name} ${v.price}'), ['Large 24000']);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 varian: Large Rp24.000'), findsOneWidget);
  });

  testWidgets('nama atau harga kosong → tidak dikirim', (tester) async {
    final repo = await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('add-product')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('product-name')), 'Kopi Aren');
    await tester.tap(find.byKey(const Key('save-product')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product-error')), findsOneWidget);
    expect((await repo.load('t-a')).products.map((p) => p.name), isNot(contains('Kopi Aren')));
  });

  testWidgets('nonaktifkan produk: tetap terdaftar, ditandai Nonaktif', (tester) async {
    final repo = await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('product-p-nasgor')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-active')));
    await tester.pumpAndSettle();
    await tapVisible(tester, const Key('save-product'));

    expect((await repo.load('t-a')).products.firstWhere((p) => p.id == 'p-nasgor').isActive, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Nonaktif'), findsOneWidget);
  });

  testWidgets('hapus varian setelah konfirmasi', (tester) async {
    final repo = await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('product-p-kopi-susu')));
    await tester.pumpAndSettle();
    await tapVisible(tester, const Key('delete-variant-v-reg'));
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();

    expect(repo.deleted, contains('v-reg'));
    expect(find.byKey(const Key('variant-v-reg')), findsNothing);
  });

  testWidgets('hapus kategori: produknya pindah ke Lainnya', (tester) async {
    final repo = await openMenuAdmin(tester);
    await tester.tap(find.byKey(const Key('delete-category-c-makan')));
    await tester.pumpAndSettle();
    expect(find.textContaining('tampil di "Lainnya"'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();

    expect(repo.deleted, contains('c-makan'));
    expect(find.text('Lainnya (tanpa kategori)'), findsOneWidget);
    expect(find.text('Nasi Goreng'), findsOneWidget);
  });

  testWidgets('server menolak (bukan owner) → pesan jelas, dialog tetap terbuka', (tester) async {
    await openMenuAdmin(tester, failWith: MenuAdminFailureReason.forbidden);
    await tester.tap(find.byKey(const Key('add-category')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('category-name')), 'Camilan');
    await tester.tap(find.byKey(const Key('dialog-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dialog-error')), findsOneWidget);
    expect(find.textContaining('tidak berhak'), findsOneWidget);
    expect(find.byKey(const Key('dialog-save')), findsOneWidget);
  });
}
