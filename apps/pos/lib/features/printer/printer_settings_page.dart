import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'printer_settings.dart';
import 'printer_settings_cubit.dart';

class PrinterSettingsPage extends StatelessWidget {
  const PrinterSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Printer struk')),
      body: BlocBuilder<PrinterSettingsCubit, PrinterSettingsState>(
        builder: (context, state) {
          final cubit = context.read<PrinterSettingsCubit>();
          return switch (state.status) {
            PrinterSettingsStatus.loading => const Center(child: CircularProgressIndicator()),
            PrinterSettingsStatus.unsupported => const _Message(
                key: Key('printer-unsupported'),
                text: 'Cetak struk Bluetooth hanya bisa dari aplikasi Android (APK). '
                    'Di browser, struk hanya bisa dilihat sebagai pratinjau.',
              ),
            PrinterSettingsStatus.permissionDenied => _Message(
                key: const Key('printer-permission'),
                text: 'Aplikasi belum diizinkan memakai Bluetooth. Izinkan "Perangkat di sekitar" '
                    'saat diminta, atau di Pengaturan HP > Aplikasi > POS FnB > Izin.',
                action: ('Coba lagi', cubit.load),
              ),
            PrinterSettingsStatus.bluetoothOff => _Message(
                key: const Key('printer-bt-off'),
                text: 'Bluetooth HP mati. Nyalakan Bluetooth, lalu ketuk Coba lagi.',
                action: ('Coba lagi', cubit.load),
              ),
            PrinterSettingsStatus.ready => _Ready(state: state),
          };
        },
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.state});

  final PrinterSettingsState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PrinterSettingsCubit>();
    final theme = Theme.of(context);
    final selected = state.selected;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text('Printer yang sudah dipasangkan di HP', style: theme.textTheme.titleSmall),
        ),
        if (state.paired.isEmpty)
          const Padding(
            key: Key('printer-none-paired'),
            padding: EdgeInsets.all(16),
            child: Text('Belum ada perangkat Bluetooth yang dipasangkan. Nyalakan printer, pasangkan dulu '
                'di Pengaturan HP > Bluetooth (PIN biasanya 0000 atau 1234), lalu ketuk Muat ulang.'),
          ),
        for (final p in state.paired)
          ListTile(
            key: Key('printer-${p.address}'),
            leading: Icon(
              p.address == selected?.address ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: p.address == selected?.address ? theme.colorScheme.primary : null,
            ),
            title: Text(p.name.isEmpty ? 'Tanpa nama' : p.name),
            subtitle: Text(p.address),
            selected: p.address == selected?.address,
            onTap: () => cubit.select(p),
          ),
        if (selected != null && !state.paired.any((p) => p.address == selected.address))
          ListTile(
            key: const Key('printer-saved-unpaired'),
            leading: const Icon(Icons.warning_amber),
            title: Text('Tersimpan: ${selected.name}'),
            subtitle: const Text('Tidak ada di daftar pasangan HP. Pasangkan lagi atau pilih printer lain.'),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('printer-reload'),
              onPressed: cubit.load,
              icon: const Icon(Icons.refresh),
              label: const Text('Muat ulang'),
            ),
          ),
        ),
        if (selected != null) ...[
          const Divider(height: 24),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Mode cetak', style: theme.textTheme.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<PrintMode>(
              key: const Key('printer-mode'),
              segments: const [
                ButtonSegment(value: PrintMode.text, label: Text('Teks'), icon: Icon(Icons.text_fields)),
                ButtonSegment(value: PrintMode.image, label: Text('Gambar'), icon: Icon(Icons.image_outlined)),
              ],
              selected: {selected.mode},
              onSelectionChanged: (v) => cubit.setMode(v.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              selected.mode == PrintMode.text
                  ? 'Teks: cepat dan tajam. Pilih Gambar bila huruf tercetak kacau.'
                  : 'Gambar: sama persis dengan pratinjau, sedikit lebih lambat.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          SwitchListTile(
            key: const Key('printer-auto'),
            value: selected.autoPrint,
            onChanged: cubit.setAutoPrint,
            title: const Text('Cetak otomatis setelah bayar'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              height: 56,
              child: FilledButton.icon(
                key: const Key('printer-test'),
                onPressed: state.testing ? null : cubit.testPrint,
                icon: const Icon(Icons.print),
                label: Text(state.testing ? 'Mencetak…' : 'Cetak tes', style: const TextStyle(fontSize: 18)),
              ),
            ),
          ),
          if (state.testOutcome case final o?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                o.message,
                key: const Key('printer-test-outcome'),
                textAlign: TextAlign.center,
                style: TextStyle(color: o.ok ? theme.colorScheme.primary : theme.colorScheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('printer-forget'),
                onPressed: cubit.forget,
                child: const Text('Lupakan printer'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text, this.action});

  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (action case (final label, final onPressed)) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onPressed, child: Text(label)),
            ],
          ],
        ),
      ),
    );
  }
}
