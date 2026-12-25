import 'package:flutter/services.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import '../pin_login/pin_login_repository.dart';
import 'cart_cubit.dart';

enum DiscountKind { percent, amount }

/// Mengubah isian kasir menjadi [Discount]. null bila kosong atau di luar batas:
/// persen 1–100 (bilangan bulat), nominal minimal Rp1.
Discount? parseDiscountInput(DiscountKind kind, String text) {
  final value = int.tryParse(text.trim());
  if (value == null || value <= 0) return null;
  return switch (kind) {
    DiscountKind.percent => value > 100 ? null : PercentDiscount(value * 100),
    DiscountKind.amount => AmountDiscount(value),
  };
}

/// Diskon Order manual: kasir memilih persen atau nominal, mengisi alasan, lalu manager
/// menyetujui dengan PIN. Bekerja offline (PIN diperiksa dari hash yang tersinkron).
/// Hasilnya [ApprovedDiscount] lewat `Navigator.pop`; besarnya dihitung ulang packages/core di keranjang.
class DiscountPage extends StatefulWidget {
  const DiscountPage({super.key, required this.subtotal, required this.staff, required this.pins});

  /// Subtotal keranjang saat layar dibuka, untuk pratinjau potongan.
  final int subtotal;
  final CashierDirectory staff;
  final PinVerifier pins;

  @override
  State<DiscountPage> createState() => _DiscountPageState();
}

class _DiscountPageState extends State<DiscountPage> {
  late final Stream<List<Cashier>> _managers =
      widget.staff.watchCashiers().map((s) => [for (final c in s) if (c.canApprove) c]);
  final _value = TextEditingController();
  final _reason = TextEditingController();
  final _pin = TextEditingController();
  DiscountKind _kind = DiscountKind.percent;
  String? _managerId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit(Discount discount, Cashier manager) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (await widget.pins.verify(manager.userId, _pin.text)) {
        if (!mounted) return;
        Navigator.of(context).pop(ApprovedDiscount(
          discount: discount,
          reason: _reason.text.trim(),
          approvedBy: manager.userId,
          approverName: manager.name,
        ));
        return;
      }
      error = 'PIN manager salah.';
    } on PinLockedException {
      error = 'Terlalu banyak PIN salah. Coba lagi beberapa menit lagi.';
    } catch (_) {
      error = 'PIN tidak bisa diperiksa. Coba lagi.';
    }
    if (!mounted) return;
    _pin.clear();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final discount = parseDiscountInput(_kind, _value.text);
    final invalid = _value.text.isNotEmpty && discount == null;
    // Pratinjau memakai aturan packages/core yang sama dengan keranjang (ADR-0003).
    final preview = discount?.amountOf(widget.subtotal);
    final capped = discount is AmountDiscount && discount.amount > widget.subtotal;
    return Scaffold(
      appBar: AppBar(title: const Text('Diskon order')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: StreamBuilder<List<Cashier>>(
              stream: _managers,
              builder: (context, snapshot) {
                final managers = snapshot.data ?? const <Cashier>[];
                final manager = managers.where((m) => m.userId == _managerId).firstOrNull ??
                    (managers.length == 1 ? managers.single : null);
                VoidCallback? onConfirm;
                if (discount != null &&
                    manager != null &&
                    _reason.text.trim().isNotEmpty &&
                    _pin.text.length == 4 &&
                    !_busy) {
                  onConfirm = () => _submit(discount, manager);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Subtotal ${formatRupiah(widget.subtotal, symbol: true)}',
                        style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    const Text('Diskon berlaku untuk seluruh order. Service dan PB1 dihitung dari harga '
                        'setelah diskon.'),
                    const SizedBox(height: 16),
                    SegmentedButton<DiscountKind>(
                      key: const Key('discount-kind'),
                      segments: const [
                        ButtonSegment(value: DiscountKind.percent, label: Text('Persen')),
                        ButtonSegment(value: DiscountKind.amount, label: Text('Nominal')),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (s) => setState(() {
                        _kind = s.first;
                        _value.clear();
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('discount-value'),
                      controller: _value,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: _kind == DiscountKind.percent ? 3 : 9,
                      decoration: InputDecoration(
                        labelText: _kind == DiscountKind.percent ? 'Persen' : 'Nominal',
                        prefixText: _kind == DiscountKind.amount ? 'Rp ' : null,
                        suffixText: _kind == DiscountKind.percent ? '%' : null,
                        counterText: '',
                        errorText: invalid
                            ? (_kind == DiscountKind.percent ? 'Isi 1 sampai 100.' : 'Isi minimal Rp1.')
                            : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (preview != null)
                      Text(
                        capped
                            ? 'Potongan ${formatRupiah(preview, symbol: true)} (dibatasi sebesar subtotal)'
                            : 'Potongan ${formatRupiah(preview, symbol: true)}',
                        key: const Key('discount-preview'),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('discount-reason'),
                      controller: _reason,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'Alasan', hintText: 'Mis. promo member'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    if (snapshot.hasData && managers.isEmpty)
                      Text('Belum ada manager ber-PIN di Cabang ini. Owner bisa mengaturnya lewat menu staf.',
                          key: const Key('discount-no-manager'), style: TextStyle(color: theme.colorScheme.error))
                    else ...[
                      const Text('Disetujui oleh manager'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final m in managers)
                            ChoiceChip(
                              key: Key('discount-approver-${m.userId}'),
                              label: Text(m.name),
                              selected: m.userId == manager?.userId,
                              onSelected: (_) => setState(() => _managerId = m.userId),
                            ),
                        ],
                      ),
                      TextField(
                        key: const Key('discount-pin'),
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
                            key: const Key('discount-error'), style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('confirm-discount'),
                        onPressed: onConfirm,
                        child: const Text('Pasang diskon', style: TextStyle(fontSize: 18)),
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
