import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/uuid.dart';
import 'staff_pin_cubit.dart';
import 'staff_repository.dart';

String staffMessage(StaffFailureReason r) => switch (r) {
      StaffFailureReason.forbidden =>
        'Anda tidak berhak mengelola staf ini. Manager hanya bisa mengelola kasir dan dapur di Cabangnya.',
      StaffFailureReason.weakPin => 'PIN terlalu mudah ditebak. Pilih 4 angka lain.',
      StaffFailureReason.invalidPin => 'PIN harus 4 angka.',
      StaffFailureReason.invalidName => 'Nama wajib diisi, paling banyak 60 huruf.',
      StaffFailureReason.quotaFull =>
        'Kuota user paket sudah penuh. Nonaktifkan staf yang sudah tidak bekerja, atau naikkan paket.',
      StaffFailureReason.subscriptionInactive =>
        'Langganan sedang tidak aktif, jadi staf belum bisa ditambah atau diaktifkan lagi.',
      StaffFailureReason.hasOpenShift => 'Staf ini masih memegang shift yang terbuka. Tutup shift-nya dulu.',
      StaffFailureReason.sessionExpired => 'Sesi login habis. Keluar lalu login ulang.',
      StaffFailureReason.network => 'Tidak bisa terhubung ke server. Periksa koneksi internet.',
      StaffFailureReason.unknown => 'Perubahan gagal disimpan. Coba lagi.',
    };

/// Owner/manager mengelola staf Cabang: tambah, ubah nama/peran, nonaktifkan, atur PIN.
/// PIN dikirim ke server dan disimpan hanya sebagai hash.
class StaffPinPage extends StatelessWidget {
  const StaffPinPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StaffPinCubit>();
    return Scaffold(
      appBar: AppBar(title: Text('Staf · ${cubit.outlet.name}', overflow: TextOverflow.ellipsis)),
      floatingActionButton: BlocBuilder<StaffPinCubit, StaffPinState>(
        builder: (context, state) => state.status != StaffPinStatus.loaded
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                key: const Key('add-staff'),
                onPressed: () => _openForm(context, null),
                icon: const Icon(Icons.person_add),
                label: const Text('Tambah staf'),
              ),
      ),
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
                      'Belum ada staf di Cabang ini. Tekan Tambah staf untuk mendaftarkan kasir pertama.',
                      key: Key('staff-empty'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              final inactive = state.inactive;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Perubahan berlaku di tablet setelah tersinkron (biasanya beberapa detik).'),
                  ),
                  for (final m in state.active) _StaffCard(member: m, canManage: state.canManage(m)),
                  if (inactive.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                      child: Text('Nonaktif', style: Theme.of(context).textTheme.titleSmall),
                    ),
                    for (final m in inactive) _StaffCard(member: m, canManage: state.canManage(m)),
                  ],
                ],
              );
          }
        },
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({required this.member, required this.canManage});

  final StaffMember member;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final status = !m.isActive ? 'Nonaktif' : (m.hasPin ? 'PIN sudah diatur' : 'Belum ada PIN');
    return Card(
      key: Key('staff-${m.membershipId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: CircleAvatar(child: Text(m.name.isEmpty ? '?' : m.name[0].toUpperCase())),
            title: Text(m.name),
            subtitle: Text('${m.roleLabel} · $status'),
          ),
          if (canManage)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: m.isActive
                    ? [
                        FilledButton.tonal(
                          key: Key('set-pin-${m.membershipId}'),
                          onPressed: () => _askPin(context, m),
                          child: Text(m.hasPin ? 'Ganti PIN' : 'Atur PIN'),
                        ),
                        OutlinedButton(
                          key: Key('edit-staff-${m.membershipId}'),
                          onPressed: () => _openForm(context, m),
                          child: const Text('Ubah'),
                        ),
                        TextButton(
                          key: Key('deactivate-${m.membershipId}'),
                          onPressed: () => _confirmDeactivate(context, m),
                          child: const Text('Nonaktifkan'),
                        ),
                      ]
                    : [
                        OutlinedButton(
                          key: Key('reactivate-${m.membershipId}'),
                          onPressed: () => _reactivate(context, m),
                          child: const Text('Aktifkan lagi'),
                        ),
                      ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _openForm(BuildContext context, StaffMember? member) async {
  final cubit = context.read<StaffPinCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showDialog<String>(
    context: context,
    builder: (_) => _StaffFormDialog(cubit: cubit, member: member),
  );
  if (saved != null) {
    messenger.showSnackBar(SnackBar(
      content: Text(member == null ? '$saved ditambahkan.' : 'Perubahan $saved tersimpan.'),
    ));
  }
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

Future<void> _confirmDeactivate(BuildContext context, StaffMember member) async {
  final cubit = context.read<StaffPinCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Nonaktifkan ${member.name}?'),
      content: Text(
        '${member.name} tidak bisa masuk dengan PIN di tablet Cabang ini lagi setelah tablet tersinkron. '
        'Riwayat transaksinya tetap tersimpan, dan staf ini bisa diaktifkan lagi kapan saja.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
        FilledButton(
          key: const Key('confirm-deactivate'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Nonaktifkan'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await cubit.setActive(member, false);
    messenger.showSnackBar(SnackBar(content: Text('${member.name} dinonaktifkan.')));
  } on StaffFailure catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(staffMessage(e.reason))));
  }
}

Future<void> _reactivate(BuildContext context, StaffMember member) async {
  final cubit = context.read<StaffPinCubit>();
  final messenger = ScaffoldMessenger.of(context);
  try {
    await cubit.setActive(member, true);
    messenger.showSnackBar(SnackBar(content: Text('${member.name} aktif lagi.')));
  } on StaffFailure catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(staffMessage(e.reason))));
  }
}

/// Tambah staf (member == null) atau ubah nama dan peran staf yang ada.
class _StaffFormDialog extends StatefulWidget {
  const _StaffFormDialog({required this.cubit, required this.member});

  final StaffPinCubit cubit;
  final StaffMember? member;

  @override
  State<_StaffFormDialog> createState() => _StaffFormDialogState();
}

class _StaffFormDialogState extends State<_StaffFormDialog> {
  late final _name = TextEditingController(text: widget.member?.name ?? '');
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  late StaffRole _role = widget.member?.role ?? StaffRole.cashier;

  /// Dibuat sekali per formulir: Simpan yang ditekan ulang setelah gagal jaringan tidak membuat staf dobel.
  final _membershipId = newUuidV4();
  String? _error;
  bool _saving = false;

  bool get _isNew => widget.member == null;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? invalid = validateStaffName(_name.text);
    final wantsPin = _isNew && (_pin.text.isNotEmpty || _confirm.text.isNotEmpty);
    if (invalid == null && wantsPin) invalid = validateNewPin(_pin.text, _confirm.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final member = widget.member;
      if (member == null) {
        await widget.cubit.add(
          membershipId: _membershipId,
          name: _name.text,
          role: _role,
          pin: wantsPin ? _pin.text : null,
        );
      } else {
        await widget.cubit.update(member, name: _name.text, role: _role);
      }
      if (mounted) Navigator.of(context).pop(tidyStaffName(_name.text));
    } on StaffFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = staffMessage(e.reason);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = widget.cubit.state.assignableRoles;
    InputDecoration deco(String label) => InputDecoration(labelText: label, counterText: '');
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: Text(_isNew ? 'Tambah staf' : 'Ubah ${widget.member!.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('staff-name'),
              controller: _name,
              decoration: deco('Nama'),
              textCapitalization: TextCapitalization.words,
              maxLength: 60,
              autofocus: _isNew,
            ),
            const SizedBox(height: 8),
            Text('Peran', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<StaffRole>(
              key: const Key('staff-role'),
              segments: [for (final r in roles) ButtonSegment(value: r, label: Text(r.label))],
              selected: {_role},
              onSelectionChanged: _saving ? null : (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 4),
            Text(
              switch (_role) {
                StaffRole.manager => 'Bisa menyetujui void dan mengatur kasir di Cabang ini.',
                StaffRole.cashier => 'Menerima order, pembayaran, dan memegang shift.',
                StaffRole.kitchen => 'Untuk layar dapur nanti. Belum bisa login di kasir.',
              },
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_isNew) ...[
              const SizedBox(height: 16),
              const Text('PIN boleh diisi sekarang atau nanti.'),
              TextField(
                key: const Key('new-pin'),
                controller: _pin,
                decoration: deco('PIN (4 angka)'),
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                inputFormatters: digits,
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
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  key: const Key('staff-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save-staff'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Simpan'),
        ),
      ],
    );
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
    } on StaffFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = staffMessage(e.reason);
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
