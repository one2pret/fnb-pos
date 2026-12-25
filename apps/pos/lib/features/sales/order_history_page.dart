import 'package:flutter/services.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../pin_login/pin_login_repository.dart';
import '../receipt/receipt_page.dart';
import 'sales_repository.dart';

String _clock(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}.${l.minute.toString().padLeft(2, '0')}';
}

/// Order lunas di Shift yang sedang berjalan; dari sini Order bisa di-void.
class OrderHistoryPage extends StatefulWidget {
  const OrderHistoryPage({super.key, required this.sales, required this.staff, required this.pins});

  final SalesRepository sales;
  final CashierDirectory staff;
  final PinVerifier pins;

  @override
  State<OrderHistoryPage> createState() => _OrderHistoryPageState();
}

class _OrderHistoryPageState extends State<OrderHistoryPage> {
  late final Stream<List<SoldOrder>> _orders = widget.sales.watchOrders();

  Future<void> _void(SoldOrder order) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => VoidOrderPage(order: order, sales: widget.sales, staff: widget.staff, pins: widget.pins),
    ));
    if (done != true) return;
    messenger.showSnackBar(SnackBar(
      content: Text(order.method == PaymentMethod.cash
          ? 'Order di-void. Kembalikan ${formatRupiah(order.grandTotal, symbol: true)} tunai ke pelanggan.'
          : 'Order di-void. Kembalikan dana QRIS ke pelanggan di luar aplikasi.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat order shift ini')),
      body: StreamBuilder<List<SoldOrder>>(
        stream: _orders,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Riwayat order tidak bisa dibuka. Coba lagi.'));
          final orders = snapshot.data;
          if (orders == null) return const Center(child: CircularProgressIndicator());
          if (orders.isEmpty) return const Center(child: Text('Belum ada order di shift ini.'));
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final o = orders[i];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${_clock(o.at)} · ${o.receiptNo}',
                                overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                          ),
                          const SizedBox(width: 8),
                          Text(o.method.label, style: theme.textTheme.bodySmall),
                        ],
                      ),
                      if (o.items.isNotEmpty) ...[const SizedBox(height: 4), Text(o.items)],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              formatRupiah(o.grandTotal, symbol: true),
                              style: theme.textTheme.titleMedium?.copyWith(
                                decoration: o.isVoided ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          TextButton(
                            key: Key('receipt-${o.id}'),
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => ReceiptPage(
                                sales: widget.sales,
                                receiptNo: o.receiptNo,
                                copy: true,
                                voidReason: o.voidReason,
                              ),
                            )),
                            child: const Text('Struk'),
                          ),
                          const SizedBox(width: 8),
                          if (!o.isVoided)
                            OutlinedButton(
                              key: Key('void-${o.id}'),
                              onPressed: () => _void(o),
                              child: const Text('Void'),
                            ),
                        ],
                      ),
                      if (o.voidReason case final reason?)
                        Text('Di-void: $reason', style: TextStyle(color: theme.colorScheme.error)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Membatalkan Order lunas dengan alasan dan persetujuan PIN manager. Bekerja offline.
class VoidOrderPage extends StatefulWidget {
  const VoidOrderPage({super.key, required this.order, required this.sales, required this.staff, required this.pins});

  final SoldOrder order;
  final SalesRepository sales;
  final CashierDirectory staff;
  final PinVerifier pins;

  @override
  State<VoidOrderPage> createState() => _VoidOrderPageState();
}

class _VoidOrderPageState extends State<VoidOrderPage> {
  late final Stream<List<Cashier>> _managers =
      widget.staff.watchCashiers().map((s) => [for (final c in s) if (c.canApprove) c]);
  final _reason = TextEditingController();
  final _pin = TextEditingController();
  String? _managerId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit(String managerId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (await widget.pins.verify(managerId, _pin.text)) {
        await widget.sales.voidOrder(orderId: widget.order.id, reason: _reason.text.trim(), approvedBy: managerId);
      } else {
        error = 'PIN manager salah.';
      }
    } on PinLockedException {
      error = 'Terlalu banyak PIN salah. Coba lagi beberapa menit lagi.';
    } on OrderNotVoidableException {
      error = 'Order ini sudah di-void atau shift-nya sudah ditutup.';
    } catch (_) {
      error = 'Void BELUM tersimpan. Coba lagi.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    _pin.clear();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(title: const Text('Void order')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: StreamBuilder<List<Cashier>>(
              stream: _managers,
              builder: (context, snapshot) {
                final managers = snapshot.data ?? const <Cashier>[];
                final managerId = managers.any((m) => m.userId == _managerId)
                    ? _managerId
                    : (managers.length == 1 ? managers.single.userId : null);
                final ready = managerId != null && _reason.text.trim().isNotEmpty && _pin.text.length == 4;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(formatRupiah(o.grandTotal, symbol: true), style: theme.textTheme.headlineSmall),
                    Text('${o.receiptNo} · ${o.method.label}'),
                    if (o.items.isNotEmpty) Text(o.items),
                    const SizedBox(height: 16),
                    const Text('Void membatalkan seluruh order ini. Order asal tetap tercatat beserta alasannya, '
                        'dan tidak bisa dikembalikan lagi.'),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('void-reason'),
                      controller: _reason,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'Alasan', hintText: 'Mis. salah input'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    if (snapshot.hasData && managers.isEmpty)
                      Text('Belum ada manager ber-PIN di Cabang ini. Owner bisa mengaturnya lewat tombol "Staf".',
                          key: const Key('no-manager'), style: TextStyle(color: theme.colorScheme.error))
                    else ...[
                      const Text('Disetujui oleh manager'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final m in managers)
                            ChoiceChip(
                              key: Key('approver-${m.userId}'),
                              label: Text(m.name),
                              selected: m.userId == managerId,
                              onSelected: (_) => setState(() => _managerId = m.userId),
                            ),
                        ],
                      ),
                      TextField(
                        key: const Key('void-pin'),
                        controller: _pin,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'PIN manager', counterText: ''),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!,
                            key: const Key('void-error'), style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('confirm-void'),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: theme.colorScheme.onError,
                        ),
                        onPressed: ready && !_busy ? () => _submit(managerId) : null,
                        child: const Text('Void order ini', style: TextStyle(fontSize: 18)),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
