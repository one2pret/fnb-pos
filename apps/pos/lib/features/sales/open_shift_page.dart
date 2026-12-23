import 'package:flutter/services.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'close_shift_page.dart';
import 'sales_repository.dart';

/// Menampilkan [child] bila ada Shift terbuka; selain itu kasir membuka Shift dulu.
class ShiftGate extends StatefulWidget {
  const ShiftGate({
    super.key,
    required this.sales,
    required this.cashierId,
    required this.cashierName,
    required this.outletName,
    required this.onLogout,
    required this.child,
  });

  final SalesRepository sales;
  final String cashierId;
  final String cashierName;
  final String outletName;

  /// Kembali ke layar PIN.
  final VoidCallback onLogout;
  final Widget child;

  @override
  State<ShiftGate> createState() => _ShiftGateState();
}

class _ShiftGateState extends State<ShiftGate> {
  late final Stream<OpenShift?> _shift = widget.sales.watchOpenShift();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<OpenShift?>(
      stream: _shift,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Data shift tidak bisa dibuka. Tutup lalu buka lagi aplikasi.\n\n${snapshot.error}',
                    key: const Key('shift-error'), textAlign: TextAlign.center),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final shift = snapshot.data;
        if (shift != null && shift.cashierId == widget.cashierId) return widget.child;
        if (shift != null) return _otherCashier(context);
        return OpenShiftPage(
          outletName: widget.outletName,
          cashierName: widget.cashierName,
          onLogout: widget.onLogout,
          onOpen: (cash) => widget.sales.openShift(cashierId: widget.cashierId, openingCash: cash),
        );
      },
    );
  }

  /// Satu Shift = satu kasir (GLOSSARY). Berjualan di Shift orang lain mengaburkan Selisih Kas.
  Widget _otherCashier(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.outletName)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              key: const Key('other-cashier-shift'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Shift kasir lain masih terbuka di perangkat ini. Hitung uang di laci dan tutup shift itu '
                  'dulu, baru Anda bisa membuka shift sendiri.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CloseShiftPage(sales: widget.sales, onClosed: widget.onLogout),
                  )),
                  child: const Text('Tutup Shift itu'),
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: widget.onLogout, child: const Text('Ganti kasir')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kasir mengisi modal awal laci kas.
class OpenShiftPage extends StatefulWidget {
  const OpenShiftPage({
    super.key,
    required this.outletName,
    required this.cashierName,
    required this.onLogout,
    required this.onOpen,
  });

  final String outletName;
  final String cashierName;
  final VoidCallback onLogout;
  final Future<void> Function(int openingCash) onOpen;

  @override
  State<OpenShiftPage> createState() => _OpenShiftPageState();
}

class _OpenShiftPageState extends State<OpenShiftPage> {
  final _cash = TextEditingController();
  bool _saving = false;
  String? _error;

  int? get _amount => int.tryParse(_cash.text);

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final amount = _amount;
    if (amount == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onOpen(amount);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Shift gagal disimpan di perangkat. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = _amount;
    return Scaffold(
      appBar: AppBar(title: const Text('Buka Shift')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.outletName, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('Kasir: ${widget.cashierName}', style: theme.textTheme.bodyLarge),
                const SizedBox(height: 24),
                const Text('Hitung uang di laci sebelum mulai berjualan, lalu isi jumlahnya. Isi 0 bila laci kosong.'),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('opening-cash'),
                  controller: _cash,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Modal awal',
                    prefixText: 'Rp ',
                    helperText: amount == null ? null : formatRupiah(amount, symbol: true),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _saving ? null : _open(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    key: const Key('open-shift'),
                    onPressed: amount == null || _saving ? null : _open,
                    child: const Text('Buka Shift', style: TextStyle(fontSize: 18)),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: _saving ? null : widget.onLogout, child: const Text('Ganti kasir')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
