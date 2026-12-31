import 'dart:async';

import 'package:flutter/services.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../open_bill/open_bill.dart';
import 'sales_repository.dart';

/// Kasir menghitung uang di laci, lalu melihat Selisih Kas dan menutup Shift.
/// Jumlah menurut sistem sengaja baru tampil SETELAH kasir mengisi hitungannya,
/// supaya hitungan tidak disesuaikan dengan angka sistem.
class CloseShiftPage extends StatefulWidget {
  const CloseShiftPage({super.key, required this.sales, required this.onClosed});

  final SalesRepository sales;

  /// Dipanggil setelah Shift ditutup dan kasir menekan "Selesai".
  final VoidCallback onClosed;

  @override
  State<CloseShiftPage> createState() => _CloseShiftPageState();
}

enum _Step { count, review, closed }

class _CloseShiftPageState extends State<CloseShiftPage> {
  final _counted = TextEditingController();
  final _note = TextEditingController();
  _Step _step = _Step.count;
  bool _busy = false;
  String? _error;
  ShiftSummary? _summary;
  ShiftCash? _cash;

  /// Bill yang belum dibayar; selama ada, Shift tidak bisa ditutup.
  List<String> _openBills = const [];
  StreamSubscription<List<OpenBill>>? _bills;

  @override
  void initState() {
    super.initState();
    _bills = widget.sales.watchOpenBills().listen(
      (bills) {
        if (mounted) setState(() => _openBills = [for (final b in bills) b.label]);
      },
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    _bills?.cancel();
    _counted.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ShiftHasOpenBillsException catch (e) {
      _openBills = e.labels;
      _step = _Step.count;
      _error = _openBillsMessage(e.labels);
    } catch (_) {
      _error = failure;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _review() => _run(() async {
        final summary = await widget.sales.currentShiftSummary();
        _summary = summary;
        _cash = calculateShiftCash(
          openingCash: summary.openingCash,
          cashSales: summary.cashSales,
          countedCash: int.parse(_counted.text),
        );
        _step = _Step.review;
      }, 'Data shift tidak bisa dibaca. Coba lagi.');

  Future<void> _close() => _run(() async {
        _cash = await widget.sales.closeShift(countedCash: int.parse(_counted.text), note: _note.text.trim());
        _step = _Step.closed;
      }, 'Shift BELUM ditutup. Coba lagi.');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: _step != _Step.closed,
      child: Scaffold(
        appBar: AppBar(title: const Text('Tutup Shift'), automaticallyImplyLeading: _step != _Step.closed),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...switch (_step) {
                    _Step.count => _countStep(),
                    _Step.review => _reviewStep(theme),
                    _Step.closed => _closedStep(theme),
                  },
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!,
                          key: const Key('close-shift-error'), style: TextStyle(color: theme.colorScheme.error)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _openBillsMessage(List<String> labels) =>
      'Masih ada ${labels.length} bill belum dibayar: ${labels.join(', ')}. '
      'Bayar atau batalkan dulu lewat tombol Meja, lalu tutup shift.';

  List<Widget> _countStep() {
    final amount = int.tryParse(_counted.text);
    final blocked = _openBills.isNotEmpty;
    return [
      if (blocked && _error == null) ...[
        Text(
          _openBillsMessage(_openBills),
          key: const Key('close-shift-open-bills'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 16),
      ],
      const Text('Hitung semua uang tunai di laci, termasuk modal awal, lalu isi jumlahnya.'),
      const SizedBox(height: 16),
      TextField(
        key: const Key('counted-cash'),
        controller: _counted,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Uang di laci',
          prefixText: 'Rp ',
          helperText: amount == null ? null : formatRupiah(amount, symbol: true),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 24),
      _button('review-shift', 'Lanjut', amount == null || blocked ? null : _review),
    ];
  }

  List<Widget> _reviewStep(ThemeData theme) {
    final needsNote = _cash!.cashDifference != 0;
    return [
      ..._figures(theme),
      if (needsNote) ...[
        const SizedBox(height: 16),
        TextField(
          key: const Key('close-note'),
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Alasan selisih (wajib)'),
          onChanged: (_) => setState(() {}),
        ),
      ],
      const SizedBox(height: 24),
      _button('close-shift', 'Tutup Shift', needsNote && _note.text.trim().isEmpty ? null : _close),
      const SizedBox(height: 8),
      TextButton(
        key: const Key('recount'),
        onPressed: _busy ? null : () => setState(() => _step = _Step.count),
        child: const Text('Hitung ulang'),
      ),
    ];
  }

  List<Widget> _closedStep(ThemeData theme) => [
        Icon(Icons.check_circle, color: theme.colorScheme.primary, size: 64),
        const SizedBox(height: 16),
        Text('Shift ditutup', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        ..._figures(theme),
        const SizedBox(height: 24),
        _button('close-shift-done', 'Selesai', widget.onClosed),
      ];

  List<Widget> _figures(ThemeData theme) {
    final cash = _cash!;
    final summary = _summary!;
    final diff = cash.cashDifference;
    return [
      _row('Order lunas', '${summary.orderCount}'),
      if (summary.voidCount > 0) _row('Order di-void', '${summary.voidCount}'),
      if (summary.qrisSales > 0) _row('QRIS (tidak masuk laci)', formatRupiah(summary.qrisSales, symbol: true)),
      _row('Modal awal', formatRupiah(summary.openingCash, symbol: true)),
      _row('Penjualan tunai', formatRupiah(summary.cashSales, symbol: true)),
      const Divider(),
      _row('Seharusnya di laci', formatRupiah(cash.expectedCash, symbol: true)),
      _row('Hitungan Anda', formatRupiah(cash.countedCash, symbol: true)),
      _row(
        'Selisih Kas',
        diff == 0 ? 'Pas' : '${diff > 0 ? 'Lebih' : 'Kurang'} ${formatRupiah(diff.abs(), symbol: true)}',
        key: const Key('cash-difference'),
        style: theme.textTheme.titleMedium?.copyWith(color: diff == 0 ? null : theme.colorScheme.error),
      ),
    ];
  }

  Widget _row(String label, String value, {Key? key, TextStyle? style}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: 8),
            Text(value, key: key, style: style),
          ],
        ),
      );

  Widget _button(String key, String label, VoidCallback? onPressed) => SizedBox(
        height: 56,
        child: FilledButton(
          key: Key(key),
          onPressed: _busy ? null : onPressed,
          child: Text(label, style: const TextStyle(fontSize: 18)),
        ),
      );
}
