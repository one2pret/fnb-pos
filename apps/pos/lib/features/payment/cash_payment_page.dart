import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../printer/receipt_printer.dart';
import '../sales/sales_repository.dart';
import 'cash_payment_cubit.dart';

/// Layar 3 di mockup "Alur Kasir": bayar tunai dan kembalian.
/// [onSelesai] dipanggil setelah kasir menekan "Selesai" pada layar kembalian —
/// pemanggil yang memutuskan langkah berikutnya (kembali ke order baru).
class CashPaymentPage extends StatelessWidget {
  const CashPaymentPage({
    super.key,
    required this.amountDue,
    required this.onSelesai,
    this.save,
    this.saveQris,
    this.onShowReceipt,
    this.printReceipt,
    this.autoPrint,
  });

  final int amountDue;

  /// Menyimpan Order lunas (uang diterima → nomor struk). null = mode demo.
  final Future<String> Function(int tendered)? save;

  /// Menyimpan Order yang dibayar QRIS statis. null = pilihan QRIS tidak tampil.
  final Future<String> Function()? saveQris;
  final VoidCallback onSelesai;

  /// Membuka struk (nomor struk). null = tombol struk tidak tampil.
  final void Function(BuildContext context, String receiptNo)? onShowReceipt;

  /// Mencetak struk (nomor struk) ke printer Bluetooth. null = tombol cetak tidak tampil.
  final Future<PrintOutcome> Function(String receiptNo)? printReceipt;

  /// Cetak langsung saat pembayaran berhasil? (pengaturan "Cetak otomatis setelah bayar").
  final Future<bool> Function()? autoPrint;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CashPaymentCubit(amountDue: amountDue, save: save, saveQris: saveQris),
      child: Scaffold(
        appBar: AppBar(title: Text(saveQris == null ? 'Bayar Tunai' : 'Pembayaran')),
        body: BlocBuilder<CashPaymentCubit, CashPaymentState>(
          builder: (context, state) {
            return state.paid
                ? _ReceiptView(
                    state: state,
                    onSelesai: onSelesai,
                    onShowReceipt: onShowReceipt,
                    printReceipt: printReceipt,
                    autoPrint: autoPrint,
                  )
                : const _InputView();
          },
        ),
      ),
    );
  }
}

class _InputView extends StatefulWidget {
  const _InputView();

  @override
  State<_InputView> createState() => _InputViewState();
}

class _InputViewState extends State<_InputView> {
  late final _controller = TextEditingController(text: '${context.read<CashPaymentCubit>().state.amountDue}');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setAmount(int amount) {
    _controller.text = '$amount';
    context.read<CashPaymentCubit>().setAmountReceived(amount);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<CashPaymentCubit, CashPaymentState>(
      builder: (context, state) {
        final qris = state.method == PaymentMethod.qrisStatic;
        final sufficient = qris || state.change.isSufficient;
        return _Centered(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Total Tagihan', style: theme.textTheme.titleMedium),
                Text(
                  formatRupiah(state.amountDue, symbol: true),
                  key: const Key('amount-due'),
                  style: theme.textTheme.displaySmall,
                ),
                const SizedBox(height: 24),
                if (context.read<CashPaymentCubit>().saveQris != null) ...[
                  Text('Pilih cara bayar', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<PaymentMethod>(
                    style: SegmentedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      textStyle: theme.textTheme.titleMedium,
                    ),
                    key: const Key('payment-method'),
                    segments: [
                      for (final m in PaymentMethod.values) ButtonSegment(value: m, label: Text(m.label)),
                    ],
                    selected: {state.method},
                    onSelectionChanged: (s) => context.read<CashPaymentCubit>().selectMethod(s.single),
                  ),
                  const SizedBox(height: 24),
                ],
                if (qris)
                  Text(
                    'Minta pelanggan memindai stiker QRIS dan mengisi nominal di atas. Lihat bukti bayar di HP '
                    'pelanggan sebelum menekan tombol di bawah. Manager akan mencocokkan dananya nanti.',
                    key: const Key('qris-instructions'),
                    style: theme.textTheme.bodyLarge,
                  )
                else ...[
                TextField(
                  key: const Key('amount-received-field'),
                  controller: _controller,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                  decoration: const InputDecoration(labelText: 'Uang diterima', prefixText: 'Rp '),
                  onChanged: (text) {
                    final amount = int.tryParse(text.trim()) ?? 0;
                    context.read<CashPaymentCubit>().setAmountReceived(amount);
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in state.suggestions)
                      OutlinedButton(
                        key: Key('suggestion-$s'),
                        onPressed: () => _setAmount(s),
                        child: Text(s == state.amountDue ? 'Uang pas' : formatRupiah(s, symbol: true)),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(sufficient ? 'Kembalian' : 'Kurang', style: theme.textTheme.titleMedium),
                    ),
                    Text(
                      formatRupiah(state.change.change.abs(), symbol: true),
                      key: const Key('change-amount'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: sufficient ? null : theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
                ],
                if (state.saveFailed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Transaksi BELUM tersimpan. Jangan serahkan kembalian atau pesanan dulu; tekan tombol di bawah lagi.',
                    key: const Key('save-failed'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    key: const Key('confirm-payment-button'),
                    onPressed: sufficient && !state.saving ? () => context.read<CashPaymentCubit>().pay() : null,
                    child: Text(state.saving ? 'Menyimpan…' : (qris ? 'Sudah dibayar' : 'Konfirmasi Bayar'), style: const TextStyle(fontSize: 18)),
                  ),
                ),
              ],
            ),
        );
      },
    );
  }
}

class _ReceiptView extends StatelessWidget {
  const _ReceiptView({
    required this.state,
    required this.onSelesai,
    this.onShowReceipt,
    this.printReceipt,
    this.autoPrint,
  });

  final CashPaymentState state;
  final VoidCallback onSelesai;
  final void Function(BuildContext context, String receiptNo)? onShowReceipt;
  final Future<PrintOutcome> Function(String receiptNo)? printReceipt;
  final Future<bool> Function()? autoPrint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Centered(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.check_circle, color: theme.colorScheme.primary, size: 64),
            const SizedBox(height: 16),
            Text('Pembayaran Berhasil', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            if (state.receiptNo case final no?) ...[
              const SizedBox(height: 8),
              Text('No. $no', key: const Key('receipt-no'), textAlign: TextAlign.center),
            ],
            const SizedBox(height: 24),
            _ReceiptRow(label: 'Total', amount: state.amountDue),
            if (state.method == PaymentMethod.qrisStatic)
              const Text('Dibayar dengan QRIS · menunggu dicek manager', key: Key('qris-pending-note'))
            else ...[
              _ReceiptRow(label: 'Uang diterima', amount: state.amountReceived),
              const Divider(height: 32),
              _ReceiptRow(label: 'Kembalian', amount: state.change.change, emphasize: true),
            ],
            const SizedBox(height: 24),
            if ((printReceipt, state.receiptNo) case (final doPrint?, final no?)) ...[
              PrintReceiptButton(onPrint: () => doPrint(no), autoStart: autoPrint),
              const SizedBox(height: 12),
            ],
            if ((onShowReceipt, state.receiptNo) case (final show?, final no?)) ...[
              SizedBox(
                height: 56,
                child: OutlinedButton(
                  key: const Key('show-receipt'),
                  onPressed: () => show(context, no),
                  child: const Text('Lihat struk', style: TextStyle(fontSize: 18)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              height: 56,
              child: FilledButton(
                key: const Key('done-button'),
                onPressed: onSelesai,
                child: const Text('Selesai', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.amount, this.emphasize = false});

  final String label;
  final int amount;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = emphasize
        ? Theme.of(context).textTheme.titleLarge
        : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: style, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(formatRupiah(amount, symbol: true), key: Key('receipt-$label'), style: style),
        ],
      ),
    );
  }
}

/// Isi layar bayar: maksimal 420 dp di tengah, diberi jarak tepi di HP, dan bisa
/// digulir supaya tidak terpotong saat keyboard angka muncul.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: child,
        ),
      ),
    );
  }
}
