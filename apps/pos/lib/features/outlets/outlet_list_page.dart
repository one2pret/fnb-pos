import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'outlet_list_cubit.dart';
import 'outlet_repository.dart';

/// Daftar Cabang milik tenant owner yang login.
class OutletListPage extends StatelessWidget {
  const OutletListPage({super.key, required this.onSelected, required this.onSignOut, this.onManagePins, this.onMonitorShifts, this.onDailySales, this.onManageMenu, this.onManageTables, this.onRegisterBusiness, this.notice, this.footer, this.title = 'Pilih Cabang'});

  final String title;

  /// Selalu terlihat di bawah daftar, mis. pengaturan perangkat ini.
  final Widget? footer;

  final void Function(BuildContext context, Outlet outlet) onSelected;

  /// Buka layar kelola staf Cabang (tambah, peran, nonaktif, PIN). null = tombol tidak tampil.
  final void Function(BuildContext context, Outlet outlet)? onManagePins;
  /// Buka layar pantau Shift Cabang. null = tombol tidak tampil.
  final void Function(BuildContext context, Outlet outlet)? onMonitorShifts;
  /// Buka laporan penjualan harian Cabang. null = tombol tidak tampil.
  final void Function(BuildContext context, Outlet outlet)? onDailySales;
  /// Buka layar kelola menu (menu berlaku untuk seluruh tenant). null = tombol tidak tampil.
  final void Function(BuildContext context, Outlet outlet)? onManageMenu;

  /// Buka layar kelola meja Cabang. null = tombol tidak tampil.
  final void Function(BuildContext context, Outlet outlet)? onManageTables;
  final void Function(BuildContext context) onSignOut;

  /// Daftarkan usaha baru, ditawarkan saat akun belum punya Cabang. null = tombol tidak tampil.
  final void Function(BuildContext context)? onRegisterBusiness;

  /// Pesan di atas daftar, mis. setelah usaha baru terdaftar. null = tidak tampil.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          TextButton.icon(
            key: const Key('owner-sign-out'),
            onPressed: () => onSignOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
        ],
      ),
      bottomNavigationBar: footer == null ? null : SafeArea(child: footer!),
      body: BlocBuilder<OutletListCubit, OutletListState>(
        builder: (context, state) {
          switch (state.status) {
            case OutletListStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case OutletListStatus.error:
              return _Message(
                text: 'Daftar Cabang gagal dimuat. Periksa koneksi internet.',
                action: FilledButton(
                  key: const Key('outlet-retry'),
                  onPressed: () => context.read<OutletListCubit>().load(),
                  child: const Text('Coba lagi'),
                ),
              );
            case OutletListStatus.loaded:
              if (state.outlets.isEmpty) {
                return switch (onRegisterBusiness) {
                  null => const _Message(text: 'Belum ada Cabang untuk akun ini.'),
                  final register => _Message(
                      text: 'Akun ini belum punya usaha. Daftarkan usaha dan Cabang pertama untuk mulai.',
                      action: FilledButton(
                        key: const Key('outlet-register-business'),
                        onPressed: () => register(context),
                        child: const Text('Daftarkan usaha'),
                      ),
                    ),
                };
              }
              final note = notice;
              final offset = note == null ? 0 : 1;
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: state.outlets.length + offset,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  if (note != null && index == 0) {
                    return Card(
                      key: const Key('outlet-notice'),
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      child: ListTile(leading: const Icon(Icons.check_circle_outline), title: Text(note)),
                    );
                  }
                  final outlet = state.outlets[index - offset];
                  return Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          key: Key('outlet-${outlet.id}'),
                          leading: const Icon(Icons.storefront),
                          title: Text(outlet.name),
                          subtitle: Text(outletPricingSummary(outlet.pricing)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => onSelected(context, outlet),
                        ),
                        if (onManagePins != null ||
                            onMonitorShifts != null ||
                            onDailySales != null ||
                            onManageMenu != null ||
                            onManageTables != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (onMonitorShifts case final monitor?)
                                  OutlinedButton(
                                    key: Key('monitor-shifts-${outlet.id}'),
                                    onPressed: () => monitor(context, outlet),
                                    child: const Text('Pantau shift'),
                                  ),
                                if (onDailySales case final report?)
                                  OutlinedButton(
                                    key: Key('daily-sales-${outlet.id}'),
                                    onPressed: () => report(context, outlet),
                                    child: const Text('Laporan harian'),
                                  ),
                                if (onManageMenu case final menu?)
                                  OutlinedButton(
                                    key: Key('manage-menu-${outlet.id}'),
                                    onPressed: () => menu(context, outlet),
                                    child: const Text('Menu'),
                                  ),
                                if (onManageTables case final tables?)
                                  OutlinedButton(
                                    key: Key('manage-tables-${outlet.id}'),
                                    onPressed: () => tables(context, outlet),
                                    child: const Text('Meja'),
                                  ),
                                if (onManagePins case final manage?)
                                  OutlinedButton(
                                    key: Key('manage-pins-${outlet.id}'),
                                    onPressed: () => manage(context, outlet),
                                    child: const Text('Staf'),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
          }
        },
      ),
    );
  }
}

/// Ringkasan pengaturan hitung, mis. "PB1 10% · Service 5% · Bulat Rp100".
String outletPricingSummary(OutletPricing p) {
  String pct(int bps) {
    final whole = bps ~/ 100;
    final frac = bps % 100;
    return frac == 0 ? '$whole%' : '$whole,${frac.toString().padLeft(2, '0').replaceAll(RegExp(r'0$'), '')}%';
  }

  final parts = <String>[
    'PB1 ${pct(p.taxBps)}${p.pricesIncludeTax ? ' (termasuk harga)' : ''}',
    if (p.serviceChargeBps > 0) 'Service ${pct(p.serviceChargeBps)}',
    if (p.roundingUnit > 0) 'Bulat Rp${p.roundingUnit}',
  ];
  return parts.join(' · ');
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
