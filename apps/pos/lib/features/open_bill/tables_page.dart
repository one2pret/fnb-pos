import 'dart:async';

import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../order/cart_cubit.dart';
import '../sales/sales_repository.dart';
import 'open_bill.dart';

/// Hasil layar Meja.
sealed class TableChoice {
  const TableChoice();
}

/// Keranjang diikat ke meja kosong atau nama bebas.
final class PickTarget extends TableChoice {
  const PickTarget(this.target);

  final BillTarget target;
}

/// Bill terbuka dibuka di keranjang untuk ditambah atau dibayar.
final class OpenExistingBill extends TableChoice {
  const OpenExistingBill(this.bill);

  final OpenBill bill;
}

/// Denah meja Cabang dengan bill terbuka di atasnya. Meja kosong dipilih untuk order baru; meja terisi
/// membuka bill-nya. Bill bisa juga diberi nama bebas (mis. bila meja belum diatur owner).
class TablesPage extends StatefulWidget {
  const TablesPage({super.key, required this.sales, this.currentBillId, this.canOpenBills = true});

  final SalesRepository sales;

  /// Bill yang sedang dibuka di keranjang; mejanya boleh dipilih lagi (dianggap milik sendiri).
  final String? currentBillId;

  /// false = keranjang berisi order lain, jadi bill di meja terisi tidak bisa dibuka dulu.
  final bool canOpenBills;

  @override
  State<TablesPage> createState() => _TablesPageState();
}

class _TablesPageState extends State<TablesPage> {
  StreamSubscription<List<DiningTable>>? _tablesSub;
  StreamSubscription<List<OpenBill>>? _billsSub;
  List<DiningTable>? _tables;
  List<OpenBill>? _bills;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _tablesSub = widget.sales.watchDiningTables().listen(
          (t) => setState(() => _tables = t),
          onError: (Object e) => setState(() => _error = e),
        );
    _billsSub = widget.sales.watchOpenBills().listen(
          (b) => setState(() => _bills = b),
          onError: (Object e) => setState(() => _error = e),
        );
  }

  @override
  void dispose() {
    _tablesSub?.cancel();
    _billsSub?.cancel();
    super.dispose();
  }

  void _tapBill(OpenBill bill) {
    if (bill.id == widget.currentBillId) {
      Navigator.of(context).pop(PickTarget(BillTarget(label: bill.label, diningTableId: bill.diningTableId)));
      return;
    }
    if (!widget.canOpenBills) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${bill.label} sudah punya bill. Simpan atau bayar keranjang ini dulu, lalu buka bill itu.'),
      ));
      return;
    }
    Navigator.of(context).pop(OpenExistingBill(bill));
  }

  Future<void> _namedBill() async {
    final name = await showDialog<String>(context: context, builder: (_) => const _BillNameDialog());
    if (name == null || !mounted) return;
    final taken = (_bills ?? const <OpenBill>[])
        .where((b) => b.diningTableId == null && b.label.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (taken != null) {
      _tapBill(taken);
      return;
    }
    Navigator.of(context).pop(PickTarget(BillTarget(label: name)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tables = _tables;
    final bills = _bills;
    Widget body;
    if (_error != null && (tables == null || bills == null)) {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Daftar meja tidak bisa dibaca dari perangkat. Tutup lalu buka lagi layar ini.',
              textAlign: TextAlign.center),
        ),
      );
    } else if (tables == null || bills == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final byTable = {for (final b in bills) if (b.diningTableId != null) b.diningTableId!: b};
      final known = {for (final t in tables) t.id};
      // Bill di meja yang sudah dihapus owner tetap harus bisa dibuka.
      final named = [for (final b in bills) if (b.diningTableId == null || !known.contains(b.diningTableId)) b];
      final areas = <String?, List<DiningTable>>{};
      for (final t in tables) {
        areas.putIfAbsent(t.areaName, () => []).add(t);
      }
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (tables.isEmpty)
            Card(
              key: const Key('no-tables'),
              color: theme.colorScheme.surfaceContainerHighest,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Belum ada meja di perangkat ini. Owner atau manager bisa menambahkannya lewat '
                    '"Owner / Manager" > Meja. Sementara itu, bill bisa disimpan dengan nama pelanggan.'),
              ),
            ),
          for (final area in areas.entries) ...[
            if (areas.length > 1 || area.key != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Text(area.key ?? 'Tanpa area', style: theme.textTheme.titleMedium),
              ),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final t in area.value)
                  _TableCard(
                    table: t,
                    bill: byTable[t.id],
                    isCurrent: byTable[t.id]?.id == widget.currentBillId && widget.currentBillId != null,
                    locked: byTable[t.id] != null &&
                        byTable[t.id]!.id != widget.currentBillId &&
                        !widget.canOpenBills,
                    onTap: () {
                      final bill = byTable[t.id];
                      if (bill == null) {
                        Navigator.of(context).pop(PickTarget(BillTarget.table(t)));
                      } else {
                        _tapBill(bill);
                      }
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          Text('Bill dengan nama', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final b in named)
            Card.outlined(
              child: ListTile(
                key: Key('bill-${b.id}'),
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(b.label),
                subtitle: Text(_billSummary(b)),
                trailing: b.id == widget.currentBillId ? const Text('Sedang dibuka') : const Icon(Icons.chevron_right),
                onTap: () => _tapBill(b),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('named-bill-button'),
              onPressed: _namedBill,
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Bill baru dengan nama'),
            ),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.canOpenBills ? 'Meja & bill' : 'Pilih meja')),
      body: body,
    );
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

String _billSummary(OpenBill b) =>
    '${formatRupiah(b.grandTotal, symbol: true)} · ${b.itemCount} item · sejak ${_two(b.openedAt.hour)}:${_two(b.openedAt.minute)}';

class _TableCard extends StatelessWidget {
  const _TableCard({
    required this.table,
    required this.bill,
    required this.isCurrent,
    required this.locked,
    required this.onTap,
  });

  final DiningTable table;
  final OpenBill? bill;
  final bool isCurrent;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final b = bill;
    final taken = b != null;
    // Tinggi mengikuti isi (meja terisi punya tiga baris), minimal sama untuk meja kosong.
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 156, maxWidth: 156, minHeight: 112),
      child: Card(
        key: Key('table-${table.id}'),
        clipBehavior: Clip.antiAlias,
        color: isCurrent
            ? scheme.primaryContainer
            : taken
                ? scheme.tertiaryContainer
                : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: taken ? scheme.tertiary : scheme.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: locked ? 0.55 : 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(table.name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  if (b == null)
                    Text('Kosong · ${table.seats} kursi', style: theme.textTheme.bodySmall)
                  else ...[
                    Text(formatRupiah(b.grandTotal, symbol: true), key: Key('table-total-${table.id}')),
                    Text(
                      isCurrent
                          ? 'Sedang dibuka'
                          : '${b.itemCount} item · sejak ${_two(b.openedAt.hour)}:${_two(b.openedAt.minute)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BillNameDialog extends StatefulWidget {
  const _BillNameDialog();

  @override
  State<_BillNameDialog> createState() => _BillNameDialogState();
}

class _BillNameDialogState extends State<_BillNameDialog> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final error = validateBillName(_name.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nama bill'),
      content: TextField(
        key: const Key('named-bill-field'),
        controller: _name,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: 'Nama pelanggan', hintText: 'Mis. Pak Budi', errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(key: const Key('named-bill-ok'), onPressed: _submit, child: const Text('Pakai nama ini')),
      ],
    );
  }
}
