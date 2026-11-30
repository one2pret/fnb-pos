import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'menu_repository.dart';

/// Menampilkan dialog pilihan modifier untuk [item]. Mengembalikan opsi terpilih
/// (urut sesuai grup), atau `null` bila kasir membatalkan.
Future<List<ModifierOption>?> showModifierDialog(BuildContext context, MenuItem item) {
  return showDialog<List<ModifierOption>>(
    context: context,
    builder: (_) => ModifierDialog(item: item),
  );
}

/// Dialog modifier. Hanya memilih opsi dan memeriksa aturan grup (wajib / maksimal);
/// harga tidak dihitung di sini — keranjang menghitungnya lewat OrderCalculator.
class ModifierDialog extends StatefulWidget {
  const ModifierDialog({super.key, required this.item});

  final MenuItem item;

  @override
  State<ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends State<ModifierDialog> {
  final Set<String> _selected = {};

  bool get _valid => widget.item.acceptsSelection(_selected);

  void _toggle(ModifierGroup group, ModifierOption option) {
    setState(() {
      if (_selected.contains(option.id)) {
        _selected.remove(option.id);
        return;
      }
      if (group.isSingleChoice) {
        _selected.removeAll(group.options.map((o) => o.id));
      }
      _selected.add(option.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.item.name),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final group in widget.item.modifierGroups) ...[
                Text(
                  group.isRequired ? '${group.name} (wajib)' : group.name,
                  style: theme.textTheme.titleSmall,
                ),
                if (!group.isSingleChoice)
                  Text('Pilih maksimal ${group.maxSelect}', style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in group.options)
                      ChoiceChip(
                        key: Key('modifier-option-${option.id}'),
                        label: Text(option.price == 0
                            ? option.name
                            : '${option.name}  +${formatRupiah(option.price, symbol: true)}'),
                        selected: _selected.contains(option.id),
                        onSelected: (_selected.contains(option.id) ||
                                group.isSingleChoice ||
                                _selectedIn(group) < group.maxSelect)
                            ? (_) => _toggle(group, option)
                            : null,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('modifier-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('modifier-confirm'),
          onPressed: _valid
              ? () => Navigator.of(context).pop([
                    for (final g in widget.item.modifierGroups)
                      for (final o in g.options)
                        if (_selected.contains(o.id)) o,
                  ])
              : null,
          child: const Text('Tambah'),
        ),
      ],
    );
  }

  int _selectedIn(ModifierGroup group) => group.options.where((o) => _selected.contains(o.id)).length;
}
