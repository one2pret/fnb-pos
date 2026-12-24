import 'package:material_ui/material_ui.dart';

/// Sementara: perangkat mode Dapur (KDS) sudah terdaftar, layar KDS-nya menyusul.
class KdsPlaceholderPage extends StatelessWidget {
  const KdsPlaceholderPage({super.key, required this.outletName, required this.deviceName, this.onOwnerArea});

  final String outletName;
  final String deviceName;

  /// Masuk owner/manager, mis. untuk melepas perangkat yang salah didaftarkan. null = tidak tampil.
  final void Function(BuildContext context)? onOwnerArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(outletName, overflow: TextOverflow.ellipsis)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.soup_kitchen, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('Layar Dapur (KDS)', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                '$deviceName sudah terdaftar sebagai layar dapur.\nTampilan pesanan dapur menyusul.',
                textAlign: TextAlign.center,
              ),
              if (onOwnerArea case final open?) ...[
                const SizedBox(height: 24),
                TextButton(
                  key: const Key('owner-area'),
                  onPressed: () => open(context),
                  child: const Text('Owner / Manager'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
