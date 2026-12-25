import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'menu_repository.dart';

/// Pilihan kasir untuk satu Produk: varian (bila Produk bervarian) dan modifier (urut sesuai grup).
typedef ItemChoice = ({MenuVariant? variant, List<ModifierOption> modifiers});

/// Menampilkan dialog pilihan varian dan modifier untuk [item]. Mengembalikan pilihan,
/// atau `null` bila kasir membatalkan.
Future<ItemChoice?> showModifierDialog(BuildContext context, MenuItem item) {
  return showDialog<ItemChoice>(
    context: context,
    builder: (_) => ModifierDialog(item: item),
  );
}

/// Dialog varian + modifier. Hanya memilih dan memeriksa aturan (varian wajib satu, grup wajib / maksimal);
/// harga tidak dihitung di sini — keranjang menghitungnya lewat OrderCalculator.
class ModifierDialog extends StatefulWidget {
  const ModifierDialog({super.key, required this.item});

  final MenuItem item;

  @override
  State<ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends State<ModifierDialog> {
  final Set<String> _selected = {};
  MenuVariant? _variant;

  bool get _valid => widget.item.acceptsVariant(_variant) && widget.item.acceptsSelection(_selected);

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
              if (widget.item.hasVariants) ...[
                Text('Varian (wajib)', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in widget.item.variants)
                      ChoiceChip(
                        key: Key('variant-option-${v.id}'),
                        label: Text('${v.name}  ${formatRupiah(v.price, symbol: true)}'),
                        selected: _variant?.id == v.id,
                        onSelected: (_) => setState(() => _variant = v),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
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
              ? () => Navigator.of(context).pop((
                    variant: _variant,
                    modifiers: [
                      for (final g in widget.item.modifierGroups)
                        for (final o in g.options)
                          if (_selected.contains(o.id)) o,
                    ],
                  ))
              : null,
          child: const Text('Tambah'),
        ),
      ],
    );
  }

  int _selectedIn(ModifierGroup group) => group.options.where((o) => _selected.contains(o.id)).length;
}
