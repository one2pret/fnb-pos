import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'cash_payment_cubit.dart';

/// Layar 3 di mockup "Alur Kasir": bayar tunai dan kembalian.
/// [onSelesai] dipanggil setelah kasir menekan "Selesai" pada layar kembalian —
/// pemanggil yang memutuskan langkah berikutnya (kembali ke order baru).
class CashPaymentPage extends StatelessWidget {
  const CashPaymentPage({super.key, required this.amountDue, required this.onSelesai, this.save});

  final int amountDue;

  /// Menyimpan Order lunas (uang diterima → nomor struk). null = mode demo.
  final Future<String> Function(int tendered)? save;
  final VoidCallback onSelesai;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CashPaymentCubit(amountDue: amountDue, save: save),
      child: Scaffold(
        appBar: AppBar(title: const Text('Bayar Tunai')),
        body: BlocBuilder<CashPaymentCubit, CashPaymentState>(
          builder: (context, state) {
            return state.paid ? _ReceiptView(state: state, onSelesai: onSelesai) : const _InputView();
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
        final sufficient = state.change.isSufficient;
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
                if (state.saveFailed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Transaksi BELUM tersimpan. Jangan serahkan kembalian dulu; tekan Konfirmasi Bayar lagi.',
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
                    child: Text(state.saving ? 'Menyimpan…' : 'Konfirmasi Bayar', style: const TextStyle(fontSize: 18)),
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
  const _ReceiptView({required this.state, required this.onSelesai});

  final CashPaymentState state;
  final VoidCallback onSelesai;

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
            _ReceiptRow(label: 'Uang diterima', amount: state.amountReceived),
            const Divider(height: 32),
            _ReceiptRow(label: 'Kembalian', amount: state.change.change, emphasize: true),
            const SizedBox(height: 24),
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
