import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'shift_monitor_repository.dart';

String _when(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final l = t.toLocal();
  return '${two(l.day)}/${two(l.month)} ${two(l.hour)}.${two(l.minute)}';
}

/// Owner/manager memantau semua Shift di satu Cabang: siapa yang masih buka, siapa yang sudah tutup.
class ShiftMonitorPage extends StatefulWidget {
  const ShiftMonitorPage({super.key, required this.outletId, required this.outletName, required this.repository});

  final String outletId;
  final String outletName;
  final ShiftMonitorRepository repository;

  @override
  State<ShiftMonitorPage> createState() => _ShiftMonitorPageState();
}

class _ShiftMonitorPageState extends State<ShiftMonitorPage> {
  late Future<List<ShiftOverview>> _shifts = widget.repository.shiftsOf(widget.outletId);

  void _reload() {
    final next = widget.repository.shiftsOf(widget.outletId);
    setState(() {
      _shifts = next;
    });
  }

  Future<void> _openQris(ShiftOverview shift) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PendingQrisPage(shiftId: shift.id, repository: widget.repository),
    ));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Shift · ${widget.outletName}', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('reload-shifts'),
            tooltip: 'Muat ulang',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<ShiftOverview>>(
        future: _shifts,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Daftar shift gagal dimuat. Periksa koneksi internet.', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _reload, child: const Text('Coba lagi')),
              ]),
            );
          }
          final open = [for (final s in snapshot.data!) if (s.isOpen) s];
          final closed = [for (final s in snapshot.data!) if (!s.isOpen) s];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Masih terbuka (${open.length})', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (open.isEmpty) const Text('Tidak ada shift yang terbuka.'),
              for (final s in open) _ShiftCard(shift: s, onOpenQris: () => _openQris(s)),
              const SizedBox(height: 24),
              Text('Sudah ditutup (${closed.length})', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (closed.isEmpty) const Text('Belum ada shift yang ditutup.'),
              for (final s in closed) _ShiftCard(shift: s, onOpenQris: () => _openQris(s)),
              const SizedBox(height: 16),
              Text('Transaksi yang dibuat saat offline baru terlihat di sini setelah tablet tersambung internet.',
                  style: theme.textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.shift, required this.onOpenQris});

  final ShiftOverview shift;
  final VoidCallback onOpenQris;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = shift;
    final diff = s.cashDifference;
    return Card(
      key: Key('shift-${s.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('${s.cashierName} · ${s.deviceName}', style: theme.textTheme.titleMedium)),
              const SizedBox(width: 8),
              Text(s.isOpen ? 'TERBUKA' : 'DITUTUP',
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: s.isOpen ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant)),
            ]),
            Text(s.closedAt == null ? 'Sejak ${_when(s.openedAt)}' : '${_when(s.openedAt)} – ${_when(s.closedAt!)}',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            _row('Order lunas', '${s.orderCount}${s.voidCount > 0 ? ' (+${s.voidCount} void)' : ''}'),
            _row('Modal awal', formatRupiah(s.openingCash, symbol: true)),
            _row('Penjualan tunai', formatRupiah(s.cashSales, symbol: true)),
            if (s.qrisSales > 0) _row('QRIS', formatRupiah(s.qrisSales, symbol: true)),
            _row('Kas seharusnya', formatRupiah(s.expectedCash, symbol: true)),
            if (s.countedCash case final counted?) _row('Dihitung kasir', formatRupiah(counted, symbol: true)),
            if (diff != null)
              _row(
                'Selisih Kas',
                diff == 0 ? 'Pas' : '${diff > 0 ? 'Lebih' : 'Kurang'} ${formatRupiah(diff.abs(), symbol: true)}',
                color: diff == 0 ? null : theme.colorScheme.error,
              ),
            if (s.closeNote case final note? when note.isNotEmpty) Text('Alasan: $note'),
            if (s.hasMismatch)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Perlu diperiksa: tablet mencatat kas seharusnya '
                  '${formatRupiah(s.recordedExpectedCash!, symbol: true)}, berbeda dari transaksi di server.',
                  key: Key('mismatch-${s.id}'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (s.qrisPendingCount > 0)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: Key('pending-qris-${s.id}'),
                  onPressed: onOpenQris,
                  child: Text('Cek ${s.qrisPendingCount} QRIS '
                      '(${formatRupiah(s.qrisPendingAmount, symbol: true)})'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Text(value, style: TextStyle(color: color, fontWeight: color == null ? null : FontWeight.w600)),
        ]),
      );
}

/// Mencocokkan pembayaran QRIS statis dengan mutasi rekening.
class PendingQrisPage extends StatefulWidget {
  const PendingQrisPage({super.key, required this.shiftId, required this.repository});

  final String shiftId;
  final ShiftMonitorRepository repository;

  @override
  State<PendingQrisPage> createState() => _PendingQrisPageState();
}

class _PendingQrisPageState extends State<PendingQrisPage> {
  late Future<List<PendingQris>> _pending = widget.repository.pendingQris(widget.shiftId);
  final _busy = <String>{};

  Future<void> _confirm(PendingQris p) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(p.paymentId));
    try {
      await widget.repository.confirmQris(p.paymentId);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Gagal menyimpan. Periksa koneksi lalu coba lagi.')));
    }
    if (!mounted) return;
    final next = widget.repository.pendingQris(widget.shiftId);
    setState(() {
      _busy.remove(p.paymentId);
      _pending = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cek QRIS')),
      body: FutureBuilder<List<PendingQris>>(
        future: _pending,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return const Center(child: Text('Gagal dimuat. Periksa koneksi internet.'));
          final items = snapshot.data!;
          if (items.isEmpty) return const Center(child: Text('Semua QRIS sudah dicek.'));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Cocokkan dengan mutasi rekening atau aplikasi QRIS Anda. Tekan "Dana masuk" hanya bila '
                  'uangnya benar-benar sudah diterima.'),
              const SizedBox(height: 16),
              for (final p in items)
                Card(
                  child: ListTile(
                    title: Text(formatRupiah(p.amount, symbol: true)),
                    subtitle: Text('${_when(p.at)} · ${p.receiptNo}'),
                    trailing: FilledButton.tonal(
                      key: Key('confirm-qris-${p.paymentId}'),
                      onPressed: _busy.contains(p.paymentId) ? null : () => _confirm(p),
                      child: const Text('Dana masuk'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
