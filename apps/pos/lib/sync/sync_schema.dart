import 'package:powersync/powersync.dart';

/// Skema SQLite lokal = tabel yang dikirim Sync Streams (powersync/sync-config.yaml).
/// Tipe: uuid/timestamptz/jsonb → text; bigint/int/boolean → integer (boolean jadi 0/1).
/// Kolom `id` dibuat otomatis oleh PowerSync dan tidak ditulis di sini.
const syncSchema = Schema([
  Table('brands', [
    Column.text('tenant_id'),
    Column.text('name'),
    Column.text('updated_at'),
    Column.text('deleted_at'),
  ]),
  Table('categories', [
    Column.text('tenant_id'),
    Column.text('name'),
    Column.integer('sort_order'),
    Column.text('updated_at'),
    Column.text('deleted_at'),
  ]),
  Table('products', [
    Column.text('tenant_id'),
    Column.text('category_id'),
    Column.text('name'),
    Column.integer('base_price'),
    Column.integer('is_active'),
    Column.text('updated_at'),
    Column.text('deleted_at'),
  ]),
  Table('product_variants', [
    Column.text('tenant_id'),
    Column.text('product_id'),
    Column.text('name'),
    Column.integer('price'),
    Column.integer('sort_order'),
    Column.text('deleted_at'),
  ]),
  Table('modifier_groups', [
    Column.text('tenant_id'),
    Column.text('name'),
    Column.integer('min_select'),
    Column.integer('max_select'),
    Column.text('deleted_at'),
  ]),
  Table('modifiers', [
    Column.text('tenant_id'),
    Column.text('modifier_group_id'),
    Column.text('name'),
    Column.integer('price'),
    Column.integer('sort_order'),
    Column.text('deleted_at'),
  ]),
  Table('product_modifier_groups', [
    Column.text('tenant_id'),
    Column.text('product_id'),
    Column.text('modifier_group_id'),
    Column.integer('sort_order'),
  ]),
  Table('tenant_settings', [
    Column.text('tenant_id'),
    Column.text('features'),
    Column.text('updated_at'),
  ]),
  Table('outlets', [
    Column.text('tenant_id'),
    Column.text('name'),
    Column.integer('tax_bps'),
    Column.integer('prices_include_tax'),
    Column.integer('service_charge_bps'),
    Column.integer('tax_on_service'),
    Column.integer('rounding_unit'),
    Column.integer('is_active'),
    Column.text('deleted_at'),
  ]),
  Table('outlet_prices', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('product_id'),
    Column.text('variant_id'),
    Column.integer('price'),
    Column.text('updated_at'),
  ]),
  Table('memberships', [
    Column.text('tenant_id'),
    Column.text('user_id'),
    Column.text('outlet_id'),
    Column.text('role'),
    Column.integer('is_active'),
    Column.text('pin_hash'),
    Column.text('updated_at'),
  ]),
  Table('profiles', [
    Column.text('full_name'),
    Column.text('updated_at'),
  ]),
  // --- Ditulis perangkat -----------------------------------------------------
  // Shift terbuka + order dan pembayaran di Shift itu ikut disinkron balik supaya tetap ada setelah terkirim.
  Table('shifts', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('device_id'),
    Column.text('cashier_id'),
    Column.text('status'),
    Column.integer('opening_cash'),
    Column.text('opened_at'),
    Column.integer('expected_cash'),
    Column.integer('counted_cash'),
    Column.integer('cash_difference'),
    Column.text('close_note'),
    Column.text('closed_at'),
    Column.text('created_at'),
  ]),
  Table('orders', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('shift_id'),
    Column.text('device_id'),
    Column.text('receipt_no'),
    Column.text('order_type'),
    Column.text('status'),
    Column.integer('tax_bps'),
    Column.integer('prices_include_tax'),
    Column.integer('service_charge_bps'),
    Column.integer('tax_on_service'),
    Column.integer('rounding_unit'),
    Column.integer('subtotal'),
    Column.integer('order_discount'),
    Column.integer('discounted_subtotal'),
    Column.integer('service_charge'),
    Column.integer('tax_base'),
    Column.integer('tax'),
    Column.integer('total_before_rounding'),
    Column.integer('rounding'),
    Column.integer('grand_total'),
    Column.text('created_at'),
    Column.text('paid_at'),
  ]),
  // Dipakai menghitung kas saat tutup Shift.
  Table('payments', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('order_id'),
    Column.text('shift_id'),
    Column.text('method'),
    Column.text('status'),
    Column.integer('amount'),
    Column.integer('tendered'),
    Column.integer('change_due'),
    Column.text('created_at'),
  ]),
  // Hanya dikirim ke server (belum dibaca lagi di perangkat).
  Table.insertOnly('order_lines', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('order_id'),
    Column.text('product_id'),
    Column.text('name'),
    Column.integer('unit_price'),
    Column.integer('qty'),
    Column.integer('gross'),
    Column.integer('line_discount'),
    Column.integer('order_discount_share'),
    Column.text('created_at'),
  ]),
  Table.insertOnly('order_line_modifiers', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('order_line_id'),
    Column.text('modifier_id'),
    Column.text('name'),
    Column.integer('price'),
    Column.text('created_at'),
  ]),
  // Catatan kas milik perangkat (id = id pembayaran). Tidak pernah disentuh sinkron, supaya Selisih Kas
  // tetap benar walau baris `payments` hilang dari perangkat setelah terkirim.
  Table.localOnly('cash_entries', [
    Column.text('shift_id'),
    Column.text('order_id'),
    Column.integer('amount'),
  ]),
  Table.insertOnly('order_voids', [
    Column.text('tenant_id'),
    Column.text('outlet_id'),
    Column.text('order_id'),
    Column.text('reason'),
    Column.text('approved_by'),
    Column.text('created_at'),
  ]),
  // Riwayat order di perangkat (id = id order); sumber status void dan metode bayar. Tidak pernah dikirim.
  Table.localOnly('local_receipts', [
    Column.text('shift_id'),
    Column.text('receipt_no'),
    Column.text('method'),
    Column.integer('grand_total'),
    Column.text('items'),
    Column.text('created_at'),
    Column.text('void_reason'),
    // Isi struk (JSON) seperti saat dibayar, untuk cetak ulang.
    Column.text('content'),
  ]),
  // Hitungan salah PIN per staf (id = user id) supaya kunci tidak hilang saat aplikasi dibuka ulang.
  Table.localOnly('pin_locks', [
    Column.integer('failed'),
    Column.text('locked_until'),
  ]),
  // Urutan nomor struk per hari; tidak pernah dikirim.
  Table.localOnly('receipt_counters', [
    Column.integer('last'),
  ]),
]);

/// Tabel yang memengaruhi menu; perubahan di salah satunya memuat ulang menu.
const menuTables = [
  'categories',
  'products',
  'outlet_prices',
  'modifier_groups',
  'modifiers',
  'product_modifier_groups',
];
