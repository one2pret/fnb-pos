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
