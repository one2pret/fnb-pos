import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'cart_cubit.dart';
import 'menu_repository.dart';
import 'modifier_dialog.dart';

import '../../app/layout.dart';
import '../payment/cash_payment_page.dart';

/// Layar 2 di mockup "Alur Kasir": kategori, grid menu, dan keranjang dengan total.
class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    required this.outletName,
    required this.cashierName,
    required this.menuRepository,
  });

  final String outletName;
  final String cashierName;
  final MenuRepository menuRepository;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  late final Future<Menu> _menu = widget.menuRepository.menuForThisOutlet();
  String? _categoryId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = isCompactWidth(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        title: Text(widget.outletName, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: compact ? 12 : 24),
            child: Center(
              child: Text(
                compact ? widget.cashierName : 'Kasir: ${widget.cashierName}',
                style: compact ? theme.textTheme.bodyMedium : theme.textTheme.titleMedium,
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<Menu>(
        future: _menu,
        builder: (context, snapshot) {
          final menu = snapshot.data;
          if (menu == null) return const Center(child: CircularProgressIndicator());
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
                const _CartBar(),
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
              const SizedBox(width: 400, child: _CartPanel()),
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
    return GridView.count(
      padding: EdgeInsets.all(compact ? 12 : 16),
      crossAxisCount: compact ? 2 : 3,
      mainAxisSpacing: compact ? 8 : 12,
      crossAxisSpacing: compact ? 8 : 12,
      childAspectRatio: compact ? 1.4 : 2,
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
                      item.soldOut ? 'Habis' : formatRupiah(item.price),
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
  if (!item.hasModifiers) {
    cart.add(item);
    return;
  }
  final chosen = await showModifierDialog(context, item);
  if (chosen != null) cart.add(item, modifiers: chosen);
}

class _CartPanel extends StatelessWidget {
  const _CartPanel({this.beforePay});

  /// HP: menutup panel keranjang sebelum pindah ke layar bayar.
  final VoidCallback? beforePay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: BlocBuilder<CartCubit, CartState>(
        builder: (context, state) {
          final cubit = context.read<CartCubit>();
          final t = state.totals;
          return Column(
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
              const Divider(height: 1),
              Expanded(
                child: state.isEmpty
                    ? const Center(child: Text('Ketuk menu untuk menambahkan'))
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          for (var i = 0; i < state.lines.length; i++)
                            _CartLineRow(line: state.lines[i], gross: t.lines[i].gross),
                        ],
                      ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TotalRow(label: 'Subtotal', amount: t.subtotal),
                    if (t.serviceCharge > 0) _TotalRow(label: 'Service', amount: t.serviceCharge),
                    _TotalRow(label: 'PB1', amount: t.tax),
                    if (t.rounding != 0) _TotalRow(label: 'Pembulatan', amount: t.rounding),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('pay-button'),
                        onPressed: state.isEmpty
                            ? null
                            : () {
                                final navigator = Navigator.of(context);
                                beforePay?.call();
                                _bayar(navigator, cubit, t.grandTotal);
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
        },
      ),
    );
  }
}

Future<void> _bayar(NavigatorState navigator, CartCubit cubit, int grandTotal) {
  return navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => CashPaymentPage(
        amountDue: grandTotal,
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
  const _CartBar();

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
          child: _CartPanel(beforePay: () => Navigator.of(sheetContext).pop()),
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
                Text(line.item.name, style: Theme.of(context).textTheme.titleSmall),
                if (line.modifiers.isNotEmpty)
                  Text(
                    line.modifiers.map((m) => m.name).join(', '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                Text(formatRupiah(line.item.price)),
              ],
            ),
          ),
          IconButton.outlined(
            key: Key('cart-dec-$id'),
            tooltip: 'Kurangi ${line.item.name}',
            onPressed: () => cubit.decrement(id),
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 32,
            child: Text('${line.qty}', key: Key('cart-qty-$id'), textAlign: TextAlign.center),
          ),
          IconButton.outlined(
            key: Key('cart-inc-$id'),
            tooltip: 'Tambah ${line.item.name}',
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
