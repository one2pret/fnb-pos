import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'business_registration_repository.dart';
import 'register_business_cubit.dart';

/// Teks pesan gagal daftar usaha (bahasa Indonesia). Publik supaya tes memakai teks yang sama.
String registerBusinessMessage(RegisterBusinessState state) {
  switch (state.inputError) {
    case RegisterBusinessInputError.emptyFields:
      return 'Nama Anda, nama usaha, dan nama Cabang wajib diisi.';
    case RegisterBusinessInputError.tooLong:
      return 'Setiap nama maksimal ${RegisterBusinessCubit.maxNameLength} karakter.';
    case null:
      break;
  }
  switch (state.failure) {
    case BusinessRegistrationFailureReason.notSignedIn:
      return 'Sesi masuk sudah berakhir. Keluar, masuk lagi, lalu ulangi pendaftaran.';
    case BusinessRegistrationFailureReason.invalidInput:
      return 'Data usaha ditolak server. Periksa lagi nama yang diisi.';
    case BusinessRegistrationFailureReason.network:
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.';
    case BusinessRegistrationFailureReason.unknown:
    case null:
      return 'Pendaftaran usaha gagal. Coba lagi.';
  }
}

/// Langkah 2 pendaftaran usaha baru: nama owner, nama usaha, dan Cabang pertama.
/// Usaha baru mulai dengan paket trial (1 Cabang, 3 user, 1 perangkat).
class RegisterBusinessPage extends StatefulWidget {
  const RegisterBusinessPage({super.key, required this.onRegistered, required this.onSignOut});

  final void Function(BuildContext context) onRegistered;
  final void Function(BuildContext context) onSignOut;

  @override
  State<RegisterBusinessPage> createState() => _RegisterBusinessPageState();
}

class _RegisterBusinessPageState extends State<RegisterBusinessPage> {
  final _owner = TextEditingController();
  final _business = TextEditingController();
  final _outlet = TextEditingController();

  @override
  void dispose() {
    _owner.dispose();
    _business.dispose();
    _outlet.dispose();
    super.dispose();
  }

  void _submit() {
    context.read<RegisterBusinessCubit>().submit(
          ownerName: _owner.text,
          businessName: _business.text,
          outletName: _outlet.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RegisterBusinessCubit, RegisterBusinessState>(
      listenWhen: (prev, next) => next.status == RegisterBusinessStatus.success && prev.status != next.status,
      listener: (context, _) => widget.onRegistered(context),
      builder: (context, state) {
        final busy = state.isSubmitting;
        InputDecoration field(String label, {String? helper}) =>
            InputDecoration(labelText: label, helperText: helper, border: const OutlineInputBorder());
        return Scaffold(
          appBar: AppBar(
            title: const Text('Data usaha'),
            automaticallyImplyLeading: false,
            actions: [
              TextButton.icon(
                key: const Key('register-business-sign-out'),
                onPressed: busy ? null : () => widget.onSignOut(context),
                icon: const Icon(Icons.logout),
                label: const Text('Keluar'),
              ),
            ],
          ),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Daftarkan usaha Anda',
                        style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    Text(
                      'Usaha baru mulai dengan paket trial: 1 Cabang, 3 user, dan 1 perangkat. '
                      'PB1 Cabang awal 10%.',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      key: const Key('register-owner-name'),
                      controller: _owner,
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      decoration: field('Nama Anda', helper: 'Tampil di daftar staf dan laporan shift'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('register-business-name'),
                      controller: _business,
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: field('Nama usaha', helper: 'Contoh: Bakso Pak Kumis'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('register-outlet-name'),
                      controller: _outlet,
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: field('Nama Cabang pertama', helper: 'Contoh: Pusat, atau nama lokasinya'),
                    ),
                    if (state.status == RegisterBusinessStatus.failure) ...[
                      const SizedBox(height: 12),
                      Text(
                        registerBusinessMessage(state),
                        key: const Key('register-business-error'),
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      key: const Key('register-business-submit'),
                      onPressed: busy ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: busy
                            ? const SizedBox(
                                height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Daftarkan usaha'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
