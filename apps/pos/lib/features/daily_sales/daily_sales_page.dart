import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'daily_sales_repository.dart';

const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

String formatDay(DateTime d) => '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

/// Laporan penjualan harian satu Cabang untuk owner/manager.
class DailySalesPage extends StatefulWidget {
  const DailySalesPage({
    super.key,
    required this.outletId,
    required this.outletName,
    required this.repository,
    this.clock = DateTime.now,
  });

  final String outletId;
  final String outletName;
  final DailySalesRepository repository;
  final DateTime Function() clock;

  @override
  State<DailySalesPage> createState() => _DailySalesPageState();
}

class _DailySalesPageState extends State<DailySalesPage> {
  late DateTime _day = _today;
  late Future<DailySales> _sales = widget.repository.salesOn(widget.outletId, _day);

  DateTime get _today {
    final now = widget.clock();
    return DateTime(now.year, now.month, now.day);
  }

  void _show(DateTime day) {
    // Kegagalan ditampilkan FutureBuilder; bisa terjadi sebelum layar sempat digambar ulang.
    final next = widget.repository.salesOn(widget.outletId, day)..ignore();
    setState(() {
      _day = day;
      _sales = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Laporan · ${widget.outletName}', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('reload-sales'),
            tooltip: 'Muat ulang',
            onPressed: () => _show(_day),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  key: const Key('previous-day'),
                  tooltip: 'Hari sebelumnya',
                  onPressed: () => _show(DateTime(_day.year, _day.month, _day.day - 1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    _day == _today ? 'Hari ini, ${_day.day} ${_months[_day.month - 1]} ${_day.year}' : formatDay(_day),
                    key: const Key('report-day'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const Key('next-day'),
                  tooltip: 'Hari berikutnya',
                  onPressed:
                      _day.isBefore(_today) ? () => _show(DateTime(_day.year, _day.month, _day.day + 1)) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<DailySales>(
              future: _sales,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Laporan gagal dimuat. Periksa koneksi internet.', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () => _show(_day), child: const Text('Coba lagi')),
                    ]),
                  );
                }
                return _Report(sales: snapshot.data!);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.sales});

  final DailySales sales;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = sales;
    String rp(int v) => formatRupiah(v, symbol: true);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Text('Total penjualan', style: theme.textTheme.titleMedium),
        Text(rp(s.grandTotal), key: const Key('sales-total'), style: theme.textTheme.displaySmall),
        Text('${s.orderCount} order lunas'),
        const SizedBox(height: 16),
        _Section(title: 'Uang masuk', rows: [
          ('Tunai', rp(s.cash)),
          ('QRIS', rp(s.qris)),
          if (s.qrisPending > 0) ('Dari QRIS, belum dicek', rp(s.qrisPending)),
        ]),
        _Section(title: 'Rincian', rows: [
          ('Produk', rp(s.subtotal)),
          if (s.serviceCharge > 0) ('Service', rp(s.serviceCharge)),
          ('PB1', rp(s.tax)),
          if (s.rounding != 0) ('Pembulatan', rp(s.rounding)),
          if (s.voidCount > 0) ('Di-void (${s.voidCount} order)', rp(s.voidTotal)),
        ]),
        _Section(title: 'Produk terjual', rows: [
          for (final p in s.products) ('${p.qty}× ${p.name}', rp(p.amount)),
          if (s.products.isEmpty) ('Belum ada penjualan di tanggal ini.', ''),
        ]),
        const SizedBox(height: 8),
        Text(
          'Order yang di-void tidak masuk total. Transaksi yang dibuat saat offline baru terhitung setelah '
          'tablet tersambung internet.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(label)),
                  const SizedBox(width: 8),
                  Text(value),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}
