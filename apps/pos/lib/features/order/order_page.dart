import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'cart_cubit.dart';
import 'discount_page.dart';
import 'menu_repository.dart';
import 'modifier_dialog.dart';

import '../../app/layout.dart';
import '../../sync/sync_state.dart';
import '../open_bill/open_bill.dart';
import '../open_bill/tables_page.dart';
import '../pin_login/pin_login_repository.dart';
import '../sales/close_shift_page.dart';
import '../sales/sales_repository.dart';
import '../payment/cash_payment_page.dart';
import '../printer/printer_settings_cubit.dart';
import '../printer/printer_settings_page.dart';
import '../printer/receipt_printer.dart';
import '../receipt/receipt_page.dart';

/// Layar 2 di mockup "Alur Kasir": kategori, grid menu, dan keranjang dengan total.
class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    required this.outletName,
    required this.cashierName,
    required this.menuRepository,
    this.syncStatus,
    this.sales,
    this.onLogout,
    this.onHistory,
    this.staff,
    this.pins,
  });

  final String outletName;
  final String cashierName;
  final MenuRepository menuRepository;

  /// Penanda "terakhir sinkron". null = mode demo (tanpa sinkron), penanda tidak tampil.
  final Stream<SyncSnapshot>? syncStatus;

  /// Tempat Order lunas disimpan. null = mode demo (tidak disimpan).
  final SalesRepository? sales;

  /// Kembali ke layar PIN. null = menu shift tidak tampil (mode demo).
  final VoidCallback? onLogout;

  /// Membuka riwayat order Shift ini.
  final void Function(BuildContext context)? onHistory;

  /// Daftar manager dan pemeriksa PIN untuk menyetujui diskon. null = tombol Diskon tidak tampil.
  final CashierDirectory? staff;
  final PinVerifier? pins;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  late final Stream<Menu> _menu = widget.menuRepository.watchMenu();

  /// Jumlah bill terbuka untuk tombol Meja; null = tanpa penyimpanan (mode demo).
  late final Stream<int>? _openBillCount = widget.sales?.watchOpenBills().map((b) => b.length);

  _Approvers? get _approvers => switch ((widget.staff, widget.pins)) {
        (final staff?, final pins?) => (staff: staff, pins: pins),
        _ => null,
      };
  String? _categoryId;

  /// Penanda sinkron berpindah tempat saat HP diputar; kunci ini menjaga langganan stream-nya tetap satu.
  final _syncKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = isCompactWidth(context);
    final syncStatus = widget.syncStatus;
    final indicator = syncStatus == null ? null : SyncIndicator(key: _syncKey, status: syncStatus);
    // HP: nama kasir dan penanda sinkron mendapat baris sendiri selebar layar. Di samping tombol
    // keduanya terpotong, termasuk peringatan "ada transaksi belum terkirim".
    final ownRow = compact && syncStatus != null;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.outletName, overflow: TextOverflow.ellipsis),
            if (indicator != null && !ownRow) indicator,
          ],
        ),
        bottom: switch (indicator) {
          final sync? when ownRow => PreferredSize(
              preferredSize: const Size.fromHeight(28),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.cashierName,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(' · ', style: theme.textTheme.bodySmall),
                    Expanded(flex: 4, child: sync),
                  ],
                ),
              ),
            ),
          _ => null,
        },
        actions: [
          if ((widget.sales, _openBillCount) case (final sales?, final count?))
            StreamBuilder<int>(
              stream: count,
              builder: (context, snapshot) {
                final n = snapshot.data ?? 0;
                return TextButton.icon(
                  key: const Key('tables-button'),
                  onPressed: () => _chooseTable(context, context.read<CartCubit>(), sales),
                  icon: const Icon(Icons.table_restaurant_outlined),
                  label: Text(n == 0 ? 'Meja' : 'Meja ($n)', key: const Key('tables-button-label')),
                );
              },
            ),
          if (!ownRow)
            Padding(
              padding: EdgeInsets.only(right: widget.onLogout != null ? 0 : (compact ? 12 : 24)),
              child: Center(
                child: Text(
                  compact ? widget.cashierName : 'Kasir: ${widget.cashierName}',
                  style: compact ? theme.textTheme.bodyMedium : theme.textTheme.titleMedium,
                ),
              ),
            ),
          if ((widget.sales, widget.onLogout) case (final sales?, final onLogout?))
            PopupMenuButton<void Function()>(
              key: const Key('shift-menu'),
              tooltip: 'Riwayat, void, tutup shift',
              // Bertulisan: ikon titik tiga saja tidak ditemukan saat UAT.
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [Text('Menu'), Icon(Icons.arrow_drop_down)],
                ),
              ),
              onSelected: (action) {
                // Keranjang berisi akan hilang bila pindah layar.
                if (!context.read<CartCubit>().state.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Bayar, simpan bill, atau kosongkan keranjang dulu.')),
                  );
                  return;
                }
                action();
              },
              itemBuilder: (_) => [
                if (widget.onHistory case final onHistory?)
                  PopupMenuItem(onTap: () => onHistory(context), child: const Text('Riwayat & void')),
                // Lewat onTap: membuka pengaturan printer tidak mengosongkan keranjang.
                if (ReceiptPrinterScope.maybeOf(context) case final printer?)
                  PopupMenuItem(
                    key: const Key('menu-printer'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => BlocProvider(
                        create: (_) => PrinterSettingsCubit(printer: printer)..load(),
                        child: const PrinterSettingsPage(),
                      ),
                    )),
                    child: const Text('Printer struk'),
                  ),
                PopupMenuItem(value: onLogout, child: const Text('Kunci layar')),
                PopupMenuItem(
                  value: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CloseShiftPage(sales: sales, onClosed: onLogout),
                  )),
                  child: const Text('Tutup Shift'),
                ),
              ],
            ),
        ],
      ),
      body: StreamBuilder<Menu>(
        stream: _menu,
        builder: (context, snapshot) {
          final menu = snapshot.data;
          if (menu == null && snapshot.hasError) {
            return Center(
              key: const Key('menu-error'),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Menu tidak bisa dibuka dari penyimpanan perangkat. Tutup lalu buka lagi aplikasi; '
                      'bila tetap gagal, hubungi admin.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    // Detail teknis untuk admin/developer (bisa disalin dari layar).
                    SelectableText(
                      'Detail: ${snapshot.error}',
                      key: const Key('menu-error-detail'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }
          if (menu == null) return const Center(child: CircularProgressIndicator());
          if (menu.items.isEmpty) {
            return const Center(
              key: Key('menu-empty'),
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Menu belum ada di perangkat ini. Pastikan internet menyala sekali '
                  'supaya menu tersinkron, atau minta owner menambah produk.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final categoryId = _categoryId ?? (menu.categories.isEmpty ? null : menu.categories.first.id);
          final items = menu.items.where((i) => i.categoryId == categoryId).toList();
          void selectCategory(String id) => setState(() => _categoryId = id);
          if (compact) {
            // HP: kategori digeser di atas, menu 2 kolom, keranjang dibuka dari bar bawah.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 60,
                  child: _CategoryChips(
                    categories: menu.categories,
                    selectedId: categoryId,
                    onSelected: selectCategory,
                  ),
                ),
                Expanded(child: _MenuGrid(items: items, compact: true)),
                _CartBar(sales: widget.sales, cashierName: widget.cashierName, approvers: _approvers),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 168,
                child: _CategoryRail(
                  categories: menu.categories,
                  selectedId: categoryId,
                  onSelected: selectCategory,
                ),
              ),
              Expanded(child: _MenuGrid(items: items)),
              SizedBox(
                width: 400,
                child: _CartPanel(sales: widget.sales, cashierName: widget.cashierName, approvers: _approvers),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({required this.categories, required this.selectedId, required this.onSelected});

  final List<MenuCategory> categories;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final c in categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                key: Key('category-${c.id}'),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  backgroundColor: c.id == selectedId ? scheme.primaryContainer : null,
                  side: BorderSide(
                    color: c.id == selectedId ? scheme.primary : scheme.outlineVariant,
                    width: c.id == selectedId ? 2 : 1,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => onSelected(c.id),
                child: Text(c.name),
              ),
            ),
          ),
      ],
    );
  }
}

/// Kategori sebagai baris chip yang bisa digeser (HP).
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.categories, required this.selectedId, required this.onSelected});

  final List<MenuCategory> categories;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      itemCount: categories.length,
      separatorBuilder: (context, index) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final c = categories[i];
        return ChoiceChip(
          key: Key('category-${c.id}'),
          label: Text(c.name),
          selected: c.id == selectedId,
          onSelected: (_) => onSelected(c.id),
        );
      },
    );
  }
}

class _MenuGrid extends StatelessWidget {
  const _MenuGrid({required this.items, this.compact = false});

  final List<MenuItem> items;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GridView(
      padding: EdgeInsets.all(compact ? 12 : 16),
      // HP: 2 kolom saat tegak, 4 saat dimiringkan. Dengan 2 kolom, kartu di HP miring lebih tinggi dari
      // ruang yang tersisa dan tertutup bar keranjang.
      gridDelegate: compact
          ? const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.4,
            )
          : const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 2,
            ),
      children: [
        for (final item in items)
          Card.outlined(
            key: Key('menu-${item.id}'),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: item.soldOut ? null : () => _addItem(context, item),
              child: Padding(
                padding: EdgeInsets.all(compact ? 10 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        style: compact ? theme.textTheme.titleSmall : theme.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      item.soldOut
                          ? 'Habis'
                          : item.hasVariants
                              ? 'dari ${formatRupiah(item.lowestPrice)}'
                              : formatRupiah(item.price),
                      style: TextStyle(color: item.soldOut ? theme.colorScheme.error : null),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> _addItem(BuildContext context, MenuItem item) async {
  final cart = context.read<CartCubit>();
  if (!item.needsChoice) {
    cart.add(item);
    return;
  }
  final chosen = await showModifierDialog(context, item);
  if (chosen != null) cart.add(item, modifiers: chosen.modifiers, variant: chosen.variant);
}

/// Manager yang boleh menyetujui diskon dan pemeriksa PIN-nya.
typedef _Approvers = ({CashierDirectory staff, PinVerifier pins});

Future<void> _openDiscount(BuildContext context, CartCubit cubit, _Approvers approvers) async {
  final approved = await Navigator.of(context).push<ApprovedDiscount>(MaterialPageRoute(
    builder: (_) => DiscountPage(
      subtotal: cubit.state.totals.subtotal,
      staff: approvers.staff,
      pins: approvers.pins,
    ),
  ));
  if (approved != null) cubit.applyDiscount(approved);
}

/// Membuka layar Meja. Keranjang kosong: meja terisi membuka bill-nya. Keranjang berisi: hanya memilih
/// meja kosong (atau meja bill yang sedang dibuka) untuk order di keranjang.
Future<void> _chooseTable(BuildContext context, CartCubit cubit, SalesRepository sales) async {
  final state = cubit.state;
  final choice = await Navigator.of(context).push<TableChoice>(MaterialPageRoute(
    builder: (_) => TablesPage(
      sales: sales,
      currentBillId: state.openBillId,
      canOpenBills: state.isEmpty && state.openBillId == null,
    ),
  ));
  switch (choice) {
    case PickTarget(:final target):
      cubit.setTarget(target);
      // Meja berarti makan di tempat.
      if (target.diningTableId != null) cubit.setOrderType(OrderType.dineIn);
    case OpenExistingBill(:final bill):
      cubit.loadOpenBill(bill);
    case null:
      break;
  }
}

void _snack(ScaffoldMessengerState messenger, String text) =>
    messenger.showSnackBar(SnackBar(content: Text(text)));

/// Cara memberi tahu bahwa bill gagal diubah; dibuat sebelum menunggu penyimpanan.
/// Di HP ([inSheet]) panel keranjang menutupi SnackBar, jadi pesannya berupa dialog. Tanpa itu kasir
/// tidak melihat pesan apa pun dan mengira bill sudah tersimpan.
void Function(String text) _billErrorReporter(BuildContext context, {required bool inSheet}) {
  final messenger = ScaffoldMessenger.of(context);
  return (text) {
    if (!inSheet || !context.mounted) {
      _snack(messenger, text);
      return;
    }
    unawaited(showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('bill-error'),
        content: Text(text),
        actions: [
          FilledButton(
            key: const Key('bill-error-ok'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    ));
  };
}

/// Menyimpan keranjang sebagai bill terbuka (baru atau perubahan), lalu mengosongkan keranjang.
/// [onSaved] hanya diisi di HP: menutup panel keranjang.
Future<void> _saveBill(BuildContext context, CartCubit cubit, SalesRepository sales, VoidCallback? onSaved) async {
  final messenger = ScaffoldMessenger.of(context);
  final fail = _billErrorReporter(context, inSheet: onSaved != null);
  if (cubit.state.target == null) {
    await _chooseTable(context, cubit, sales);
    if (cubit.state.target == null) return;
  }
  final state = cubit.state;
  final target = state.target!;
  try {
    await sales.saveOpenBill(OpenBillDraft(
      id: state.openBillId,
      label: target.label,
      diningTableId: target.diningTableId,
      orderType: state.orderType,
      lines: state.lines,
      discount: state.discount,
      grandTotal: state.totals.grandTotal,
    ));
  } on TableTakenException catch (e) {
    fail('${target.label} sudah dipakai bill ${e.label}. Pilih meja lain.');
    return;
  } on OpenBillNotFoundException {
    fail('Bill ini sudah dibayar atau dibatalkan.');
    cubit.clear();
    return;
  } on NoOpenShiftException {
    fail('Shift belum dibuka. Bill BELUM tersimpan.');
    return;
  } catch (_) {
    fail('Bill BELUM tersimpan. Coba lagi.');
    return;
  }
  cubit.clear();
  onSaved?.call();
  _snack(messenger, 'Bill ${target.label} disimpan.');
}

/// Baris meja di keranjang: pilih/ganti meja, dan tutup atau batalkan bill yang sedang dibuka.
class _BillTargetRow extends StatelessWidget {
  const _BillTargetRow({required this.state, required this.sales, this.onClosed});

  final CartState state;
  final SalesRepository sales;

  /// HP: menutup panel keranjang setelah bill dibatalkan.
  final VoidCallback? onClosed;

  Future<void> _close(BuildContext context) async {
    final cubit = context.read<CartCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final fail = _billErrorReporter(context, inSheet: onClosed != null);
    final label = state.target?.label ?? 'bill';
    final billId = state.openBillId;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Tutup $label?'),
        content: const Text('Item yang belum disimpan tidak ikut tersimpan. Bill tetap ada di daftar Meja.'),
        actions: [
          TextButton(
            key: const Key('cancel-bill'),
            style: TextButton.styleFrom(foregroundColor: Theme.of(dialogContext).colorScheme.error),
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: const Text('Batalkan bill'),
          ),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Kembali')),
          FilledButton(
            key: const Key('confirm-close-bill'),
            onPressed: () => Navigator.of(dialogContext).pop('close'),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    if (action == 'close') {
      cubit.clear();
      return;
    }
    if (action != 'cancel' || billId == null || !context.mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Batalkan bill $label?'),
        content: const Text('Semua item di bill ini dihapus dan tidak bisa dikembalikan. '
            'Lakukan hanya bila pelanggan batal memesan.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Kembali')),
          FilledButton(
            key: const Key('confirm-cancel-bill'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Batalkan bill'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await sales.cancelOpenBill(billId);
    } on OpenBillNotFoundException {
      // Sudah tidak ada: hasilnya sama.
    } catch (_) {
      fail('Bill BELUM dibatalkan. Coba lagi.');
      return;
    }
    cubit.clear();
    onClosed?.call();
    _snack(messenger, 'Bill $label dibatalkan.');
  }

  /// Memilih meja belum menyimpan apa pun. Tanpa keterangan, "Meja 1" saja terasa seperti sudah
  /// tersimpan (temuan UAT 2 Jan 2027).
  String _targetLabel() {
    final target = state.target;
    if (target == null) return 'Pilih meja';
    if (state.openBillId != null) return '${target.label} · bill tersimpan';
    return state.isEmpty ? target.label : '${target.label} · belum disimpan';
  }

  @override
  Widget build(BuildContext context) {
    final target = state.target;
    final open = state.openBillId != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('bill-target'),
              style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
              onPressed: () => _chooseTable(context, context.read<CartCubit>(), sales),
              icon: Icon(target?.diningTableId != null ? Icons.table_restaurant : Icons.person_outline),
              label: Text(
                _targetLabel(),
                key: const Key('bill-target-label'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (open)
            IconButton(
              key: const Key('close-bill'),
              tooltip: 'Tutup bill',
              onPressed: () => _close(context),
              icon: const Icon(Icons.close),
            )
          else if (target != null)
            IconButton(
              key: const Key('clear-target'),
              tooltip: 'Lepas meja',
              onPressed: context.read<CartCubit>().clearTarget,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

class _CartPanel extends StatelessWidget {
  const _CartPanel({required this.cashierName, this.beforePay, this.sales, this.approvers});

  final SalesRepository? sales;
  final String cashierName;

  /// null = tombol Diskon tidak tampil.
  final _Approvers? approvers;

  /// HP: menutup panel keranjang sebelum pindah ke layar bayar.
  final VoidCallback? beforePay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      return _panel(theme, short: constraints.maxHeight < _minPanelHeight);
    });
  }

  /// Di bawah tinggi ini (HP dimiringkan) seluruh panel digeser; tanpa itu tombol Simpan bill dan
  /// Bayar berada di luar layar.
  static const double _minPanelHeight = 480;

  Widget _panel(ThemeData theme, {required bool short}) {
    return Material(
      color: theme.colorScheme.surface,
      child: BlocBuilder<CartCubit, CartState>(
        builder: (context, state) {
          final cubit = context.read<CartCubit>();
          final t = state.totals;
          final items = ListView(
            shrinkWrap: short,
            physics: short ? const NeverScrollableScrollPhysics() : null,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (var i = 0; i < state.lines.length; i++) _CartLineRow(line: state.lines[i], gross: t.lines[i].gross),
            ],
          );
          const hint = Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: Text('Ketuk menu untuk menambahkan')),
          );
          final content = state.isEmpty ? hint : items;
          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: SegmentedButton<OrderType>(
                  segments: const [
                    ButtonSegment(value: OrderType.dineIn, label: Text('Dine-in')),
                    ButtonSegment(value: OrderType.takeaway, label: Text('Takeaway')),
                  ],
                  selected: {state.orderType},
                  onSelectionChanged: (s) => cubit.setOrderType(s.first),
                ),
              ),
              if (sales case final sales?) _BillTargetRow(state: state, sales: sales, onClosed: beforePay),
              const Divider(height: 1),
              if (short) content else Expanded(child: content),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TotalRow(label: 'Subtotal', amount: t.subtotal),
                    if (state.discount case final d?)
                      _DiscountRow(
                        label: d.label,
                        approverName: d.approverName,
                        amount: t.orderDiscount,
                        onRemove: cubit.removeDiscount,
                      ),
                    if (t.serviceCharge > 0) _TotalRow(label: 'Service', amount: t.serviceCharge),
                    _TotalRow(label: 'PB1', amount: t.tax),
                    if (t.rounding != 0) _TotalRow(label: 'Pembulatan', amount: t.rounding),
                    if (approvers case final a?)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('discount-button'),
                          onPressed: state.isEmpty ? null : () => _openDiscount(context, cubit, a),
                          icon: const Icon(Icons.sell_outlined),
                          label: Text(state.discount == null ? 'Diskon' : 'Ubah diskon'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (sales case final sales?) ...[
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          key: const Key('save-bill'),
                          onPressed: state.isEmpty ? null : () => _saveBill(context, cubit, sales, beforePay),
                          icon: const Icon(Icons.save_outlined),
                          label: Text(state.openBillId == null ? 'Simpan bill' : 'Simpan perubahan bill'),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('pay-button'),
                        onPressed: state.isEmpty
                            ? null
                            : () {
                                final navigator = Navigator.of(context);
                                beforePay?.call();
                                _bayar(navigator, cubit, sales, cashierName, ReceiptPrinterScope.maybeOf(context));
                              },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Bayar', style: TextStyle(fontSize: 18)),
                            Text(formatRupiah(t.grandTotal, symbol: true), style: const TextStyle(fontSize: 18)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          return short ? SingleChildScrollView(child: column) : column;
        },
      ),
    );
  }
}

Future<String> _simpan(
  SalesRepository sales,
  CartCubit cubit,
  CartState cart,
  PaymentMethod method,
  int? tendered,
  String cashierName,
) async {
  final receiptNo = await sales.savePaidOrder(PaidOrder(
    lines: cart.lines,
    orderType: cart.orderType,
    pricing: cart.pricing,
    totals: cart.totals,
    method: method,
    tendered: tendered,
    cashierName: cashierName,
    discount: cart.discount,
    target: cart.target,
    openBillId: cart.openBillId,
  ));
  // Langsung dikosongkan: menekan "kembali" tidak boleh menagih order yang sama lagi.
  cubit.clear();
  return receiptNo;
}

Future<void> _bayar(
  NavigatorState navigator,
  CartCubit cubit,
  SalesRepository? sales,
  String cashierName,
  ReceiptPrinter? printer,
) {
  // Isi keranjang dibekukan saat layar bayar dibuka: yang disimpan = yang ditagihkan.
  final cart = cubit.state;
  return navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => CashPaymentPage(
        amountDue: cart.totals.grandTotal,
        save: sales == null
            ? null
            : (tendered) => _simpan(sales, cubit, cart, PaymentMethod.cash, tendered, cashierName),
        saveQris: sales == null
            ? null
            : () => _simpan(sales, cubit, cart, PaymentMethod.qrisStatic, null, cashierName),
        onShowReceipt: sales == null
            ? null
            : (context, receiptNo) => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ReceiptPage(sales: sales, receiptNo: receiptNo),
                )),
        printReceipt: (sales == null || printer == null || !printer.supported)
            ? null
            : (receiptNo) async {
                final receipt = await sales.receipt(receiptNo);
                if (receipt == null) return PrintOutcome.receiptMissing;
                return printer.printReceipt(receipt);
              },
        autoPrint: printer?.autoPrintEnabled,
        onSelesai: () {
          cubit.clear();
          navigator.pop();
        },
      ),
    ),
  );
}

/// HP: bar di bawah menu berisi jumlah item dan total; ketuk untuk membuka keranjang.
class _CartBar extends StatelessWidget {
  const _CartBar({required this.cashierName, this.sales, this.approvers});

  final SalesRepository? sales;
  final String cashierName;
  final _Approvers? approvers;

  Future<void> _openCart(BuildContext context) {
    final cubit = context.read<CartCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.85,
        child: BlocProvider.value(
          value: cubit,
          child: _CartPanel(
            sales: sales,
            cashierName: cashierName,
            approvers: approvers,
            beforePay: () => Navigator.of(sheetContext).pop(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartCubit, CartState>(
      builder: (context, state) {
        final count = state.lines.fold<int>(0, (sum, l) => sum + l.qty);
        return Material(
          elevation: 8,
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: SizedBox(
                height: 56,
                child: FilledButton(
                  key: const Key('cart-bar'),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: () => _openCart(context),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          state.isEmpty ? 'Keranjang kosong' : 'Keranjang ($count item)',
                          style: const TextStyle(fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatRupiah(state.totals.grandTotal, symbol: true),
                        key: const Key('cart-bar-total'),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CartLineRow extends StatelessWidget {
  const _CartLineRow({required this.line, required this.gross});

  final CartLine line;

  /// Nilai baris dari OrderCalculator (bukan dihitung di widget).
  final int gross;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CartCubit>();
    final id = line.key;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.name, style: Theme.of(context).textTheme.titleSmall),
                if (line.modifiers.isNotEmpty)
                  Text(
                    line.modifiers.map((m) => m.name).join(', '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                Text(formatRupiah(line.unitPrice)),
              ],
            ),
          ),
          IconButton.outlined(
            key: Key('cart-dec-$id'),
            tooltip: 'Kurangi ${line.name}',
            onPressed: () => cubit.decrement(id),
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 32,
            child: Text('${line.qty}', key: Key('cart-qty-$id'), textAlign: TextAlign.center),
          ),
          IconButton.outlined(
            key: Key('cart-inc-$id'),
            tooltip: 'Tambah ${line.name}',
            onPressed: () => cubit.increment(id),
            icon: const Icon(Icons.add),
          ),
          SizedBox(
            width: 80,
            child: Text(formatRupiah(gross), key: Key('cart-gross-$id'), textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text(formatRupiah(amount), key: Key('total-$label'))],
      ),
    );
  }
}

/// Baris diskon di keranjang: label, nama manager yang menyetujui, potongan, dan tombol hapus.
class _DiscountRow extends StatelessWidget {
  const _DiscountRow({required this.label, required this.approverName, required this.amount, required this.onRemove});

  final String label;
  final String approverName;

  /// Potongan dari OrderCalculator (bukan dihitung di widget).
  final int amount;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              Text('Disetujui $approverName', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        Text(formatRupiah(-amount), key: const Key('total-diskon')),
        IconButton(
          key: const Key('remove-discount'),
          tooltip: 'Hapus diskon',
          visualDensity: VisualDensity.compact,
          onPressed: onRemove,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }
}

/// Teks kecil penanda sinkron: "Tersinkron 2 menit lalu" / "Menyambung…" / "Offline · terakhir sinkron …".
class SyncIndicator extends StatefulWidget {
  const SyncIndicator({super.key, required this.status, this.clock = DateTime.now});

  final Stream<SyncSnapshot> status;
  final DateTime Function() clock;

  @override
  State<SyncIndicator> createState() => _SyncIndicatorState();
}

class _SyncIndicatorState extends State<SyncIndicator> {
  StreamSubscription<SyncSnapshot>? _sub;
  late final AppLifecycleListener _lifecycle;
  Timer? _tick;
  Timer? _grace;
  SyncSnapshot? _snapshot;

  bool get _reconnecting => _grace?.isActive ?? false;

  @override
  void initState() {
    super.initState();
    _sub = widget.status.listen(_onStatus, onError: (Object _) {});
    // Kembali dari belakang layar: sambungan hampir pasti sudah diputus Android, beri waktu menyambung.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (_snapshot?.connected == false) setState(_startGrace);
    });
    // Perbarui "x menit lalu" walau tidak ada kejadian sinkron baru.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onStatus(SyncSnapshot next) {
    setState(() {
      final wasOffline = _snapshot?.connected == false;
      _snapshot = next;
      if (next.connected) {
        _grace?.cancel();
      } else if (!wasOffline) {
        _startGrace();
      }
    });
  }

  void _startGrace() {
    _grace?.cancel();
    _grace = Timer(reconnectGrace, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _lifecycle.dispose();
    _tick?.cancel();
    _grace?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _snapshot;
    if (s == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Text(
      syncLabel(s, widget.clock(), reconnecting: _reconnecting),
      key: const Key('sync-indicator'),
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: s.connected || _reconnecting ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.error,
      ),
    );
  }
}
