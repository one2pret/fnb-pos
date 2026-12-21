import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'staff_pin_cubit.dart';
import 'staff_repository.dart';

String staffPinMessage(StaffPinFailureReason r) => switch (r) {
      StaffPinFailureReason.forbidden =>
        'Anda tidak berhak mengatur PIN staf ini. Manager hanya bisa mengatur PIN kasir di Cabangnya.',
      StaffPinFailureReason.weakPin => 'PIN terlalu mudah ditebak. Pilih 4 angka lain.',
      StaffPinFailureReason.invalidPin => 'PIN harus 4 angka.',
      StaffPinFailureReason.sessionExpired => 'Sesi login habis. Keluar lalu login ulang.',
      StaffPinFailureReason.network => 'Tidak bisa terhubung ke server. Periksa koneksi internet.',
      StaffPinFailureReason.unknown => 'PIN gagal disimpan. Coba lagi.',
    };

/// Owner/manager mengatur PIN staf Cabang. PIN dikirim ke server dan disimpan hanya sebagai hash.
class StaffPinPage extends StatelessWidget {
  const StaffPinPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StaffPinCubit>();
    return Scaffold(
      appBar: AppBar(title: Text('PIN staf · ${cubit.outlet.name}', overflow: TextOverflow.ellipsis)),
      body: BlocBuilder<StaffPinCubit, StaffPinState>(
        builder: (context, state) {
          switch (state.status) {
            case StaffPinStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case StaffPinStatus.error:
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Daftar staf gagal dimuat. Periksa koneksi internet.'),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: cubit.load, child: const Text('Coba lagi')),
                ]),
              );
            case StaffPinStatus.loaded:
              if (state.staff.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Belum ada kasir atau manager di Cabang ini.',
                      key: Key('staff-empty'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('PIN baru berlaku di tablet setelah tersinkron (biasanya beberapa detik).'),
                  ),
                  for (final m in state.staff)
                    Card(
                      child: ListTile(
                        key: Key('staff-${m.membershipId}'),
                        leading: CircleAvatar(child: Text(m.name.isEmpty ? '?' : m.name[0].toUpperCase())),
                        title: Text(m.name),
                        subtitle: Text('${m.roleLabel} · ${m.hasPin ? 'PIN sudah diatur' : 'Belum ada PIN'}'),
                        trailing: FilledButton.tonal(
                          key: Key('set-pin-${m.membershipId}'),
                          onPressed: () => _askPin(context, m),
                          child: Text(m.hasPin ? 'Ganti PIN' : 'Atur PIN'),
                        ),
                      ),
                    ),
                ],
              );
          }
        },
      ),
    );
  }

  Future<void> _askPin(BuildContext context, StaffMember member) async {
    final cubit = context.read<StaffPinCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PinDialog(member: member, cubit: cubit),
    );
    if (saved == true) {
      messenger.showSnackBar(SnackBar(content: Text('PIN ${member.name} tersimpan.')));
    }
  }
}

class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.member, required this.cubit});

  final StaffMember member;
  final StaffPinCubit cubit;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final invalid = validateNewPin(_pin.text, _confirm.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.cubit.setPin(widget.member, _pin.text);
      if (mounted) Navigator.of(context).pop(true);
    } on StaffPinFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = staffPinMessage(e.reason);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label) => InputDecoration(labelText: label, counterText: '');
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: Text('PIN untuk ${widget.member.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('new-pin'),
            controller: _pin,
            decoration: deco('PIN baru (4 angka)'),
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            inputFormatters: digits,
            autofocus: true,
          ),
          TextField(
            key: const Key('confirm-pin'),
            controller: _confirm,
            decoration: deco('Ulangi PIN'),
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            inputFormatters: digits,
            onSubmitted: (_) => _save(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, key: const Key('pin-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save-pin'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
