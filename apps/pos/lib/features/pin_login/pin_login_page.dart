import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/layout.dart';

import 'pin_login_cubit.dart';
import '../sales/sales_repository.dart';
import 'pin_login_repository.dart';

/// Layar 1 di mockup "Alur Kasir": pilih kasir, lalu ketik PIN 4 digit.
class PinLoginPage extends StatelessWidget {
  const PinLoginPage({super.key, required this.onLoggedIn, this.openShift, this.onOwnerArea});

  /// Pantau shift dan kelola staf untuk owner/manager. null = tombol tidak tampil.
  final void Function(BuildContext context)? onOwnerArea;

  /// Shift yang masih terbuka di perangkat ini. null = mode demo (penanda tidak tampil).
  final Stream<OpenShift?>? openShift;

  /// Dipanggil setelah PIN benar; app memutuskan layar berikutnya.
  final void Function(BuildContext context, Cashier cashier) onLoggedIn;

  @override
  Widget build(BuildContext context) {
    return BlocListener<PinLoginCubit, PinLoginState>(
      listenWhen: (previous, current) => current.status == PinLoginStatus.success,
      listener: (context, state) => onLoggedIn(context, state.selected!),
      child: Scaffold(
        body: SafeArea(
          child: BlocBuilder<PinLoginCubit, PinLoginState>(
            builder: (context, state) {
              if (state.status == PinLoginStatus.loading) {
                return const Center(child: CircularProgressIndicator());
              }
              // HP: daftar kasir di atas, PIN pad di bawah, bisa digulir.
              if (isCompactWidth(context, breakpoint: 720)) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _CashierList(state: state, openShift: openShift, onOwnerArea: onOwnerArea, compact: true),
                          const SizedBox(height: 16),
                          _PinPad(state: state, compact: true),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 40),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _CashierList(state: state, openShift: openShift, onOwnerArea: onOwnerArea)),
                    const SizedBox(width: 48),
                    SizedBox(width: 400, child: _PinPad(state: state)),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CashierList extends StatelessWidget {
  const _CashierList({required this.state, this.openShift, this.onOwnerArea, this.compact = false});

  final void Function(BuildContext context)? onOwnerArea;

  final Stream<OpenShift?>? openShift;

  final PinLoginState state;
  final bool compact;

  String _nameOf(String userId) {
    for (final c in state.cashiers) {
      if (c.userId == userId) return c.name;
    }
    return 'kasir lain';
  }

  static String _clock(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}.${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Siapa yang bertugas?', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text('Pilih nama Anda, lalu masukkan PIN 4 digit.', style: theme.textTheme.bodyLarge),
        if (openShift != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: StreamBuilder<OpenShift?>(
              stream: openShift,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const SizedBox.shrink();
                final shift = snapshot.data;
                return Text(
                  shift == null
                      ? 'Tidak ada shift terbuka di perangkat ini.'
                      : 'Shift terbuka: ${_nameOf(shift.cashierId)}, sejak ${_clock(shift.openedAt)}',
                  key: const Key('open-shift-banner'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: shift == null ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary,
                  ),
                );
              },
            ),
          ),
        SizedBox(height: compact ? 16 : 24),
        if (state.cashiers.isEmpty && state.status != PinLoginStatus.loading)
          Column(
            key: const Key('no-staff'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Belum ada staf ber-PIN di perangkat ini. Bila perangkat baru didaftarkan, tunggu sebentar '
                'dengan internet menyala: nama staf muncul sendiri. Bila tetap kosong, minta owner menambah '
                'staf dan PIN lewat tombol "Staf" di layar Pilih Cabang.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('reload-staff'),
                onPressed: () => context.read<PinLoginCubit>().load(),
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang'),
              ),
            ],
          ),
        Wrap(
          spacing: compact ? 8 : 16,
          runSpacing: compact ? 8 : 16,
          children: [
            for (final cashier in state.cashiers)
              _CashierTile(
                cashier: cashier,
                selected: state.selected?.userId == cashier.userId,
                compact: compact,
              ),
          ],
        ),
        if (onOwnerArea case final open?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextButton.icon(
              key: const Key('owner-area'),
              onPressed: () => open(context),
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: const Text('Owner / Manager: pantau shift'),
            ),
          ),
      ],
    );
  }
}

class _CashierTile extends StatelessWidget {
  const _CashierTile({required this.cashier, required this.selected, this.compact = false});

  final Cashier cashier;
  final bool selected;

  /// HP: tombol selebar layar dan lebih pendek.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: compact ? double.infinity : 300,
      height: compact ? 64 : 88,
      child: OutlinedButton(
        key: Key('cashier-${cashier.userId}'),
        style: OutlinedButton.styleFrom(
          backgroundColor: selected ? scheme.primaryContainer : null,
          side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        onPressed: () => context.read<PinLoginCubit>().selectCashier(cashier),
        child: Row(
          children: [
            CircleAvatar(child: Text(cashier.name.characters.first)),
            const SizedBox(width: 16),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cashier.name, style: Theme.of(context).textTheme.titleMedium),
                Text(cashier.roleLabel),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({required this.state, this.compact = false});

  final PinLoginState state;
  final bool compact;

  String? _message(PinLoginCubit cubit) {
    return switch (state.status) {
      PinLoginStatus.wrongPin => 'PIN salah. Sisa percobaan: ${cubit.remainingAttempts}',
      PinLoginStatus.locked => 'Terlalu banyak percobaan. Coba lagi dalam 5 menit.',
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PinLoginCubit>();
    final theme = Theme.of(context);
    final selected = state.selected;
    final message = _message(cubit);

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 16 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              selected == null ? 'Pilih kasir dulu' : 'PIN ${selected.name}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            Semantics(
              label: '${state.digits.length} dari ${cubit.pinLength} digit terisi',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < cubit.pinLength; i++)
                    Container(
                      key: Key(i < state.digits.length ? 'pin-dot-$i-on' : 'pin-dot-$i-off'),
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < state.digits.length ? theme.colorScheme.primary : null,
                        border: Border.all(color: theme.colorScheme.outline, width: 2),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  message ?? '',
                  key: const Key('pin-message'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: compact ? 1.9 : 1.7,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final digit in const ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                  _KeyButton(label: digit, onPressed: () => cubit.addDigit(digit)),
                _KeyButton(label: 'Hapus', keyName: 'hapus', onPressed: cubit.removeDigit),
                _KeyButton(label: '0', onPressed: () => cubit.addDigit('0')),
                const SizedBox.shrink(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onPressed, this.keyName});

  final String label;
  final String? keyName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(
      key: Key('pin-key-${keyName ?? label}'),
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      // FittedBox: label panjang ("Hapus") mengecil, tidak terpotong jadi dua baris di HP.
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );
  }
}
