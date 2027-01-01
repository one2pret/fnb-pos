import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../owner_login/owner_auth_repository.dart';
import 'sign_up_cubit.dart';

/// Teks pesan gagal daftar akun (bahasa Indonesia). Publik supaya tes memakai teks yang sama.
String signUpMessage(SignUpState state) {
  switch (state.inputError) {
    case SignUpInputError.emptyFields:
      return 'Email, password, dan ulangi password wajib diisi.';
    case SignUpInputError.invalidEmail:
      return 'Format email belum benar.';
    case SignUpInputError.passwordTooShort:
      return 'Password minimal ${SignUpCubit.minPasswordLength} karakter.';
    case SignUpInputError.passwordMismatch:
      return 'Ulangi password belum sama.';
    case null:
      break;
  }
  switch (state.failure) {
    case SignUpFailureReason.emailTaken:
      return 'Email ini sudah terdaftar. Kembali ke halaman masuk dan masuk dengan email ini.';
    case SignUpFailureReason.weakPassword:
      return 'Password ditolak server karena terlalu lemah. Pakai password yang lebih panjang.';
    case SignUpFailureReason.invalidEmail:
      return 'Alamat email ditolak server. Periksa lagi penulisannya.';
    case SignUpFailureReason.signupDisabled:
      return 'Pendaftaran akun baru sedang ditutup. Hubungi tim POS FnB.';
    case SignUpFailureReason.network:
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.';
    case SignUpFailureReason.tooManyRequests:
      return 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.';
    case SignUpFailureReason.unknown:
    case null:
      return 'Pendaftaran gagal. Coba lagi.';
  }
}

/// Langkah 1 pendaftaran usaha baru: membuat akun owner dengan email (butuh internet).
class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key, required this.onSignedIn, required this.onBackToLogin});

  /// Akun dibuat dan sudah masuk: lanjut isi data usaha.
  final void Function(BuildContext context) onSignedIn;

  final void Function(BuildContext context) onBackToLogin;

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    context.read<SignUpCubit>().submit(email: _email.text, password: _password.text, confirm: _confirm.text);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SignUpCubit, SignUpState>(
      listenWhen: (prev, next) => next.status == SignUpStatus.signedIn && prev.status != next.status,
      listener: (context, _) => widget.onSignedIn(context),
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Daftar usaha baru'),
            leading: BackButton(key: const Key('sign-up-back'), onPressed: () => widget.onBackToLogin(context)),
          ),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: state.status == SignUpStatus.confirmEmail ? _confirmEmail(context, state) : _form(context, state),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _confirmEmail(BuildContext context, SignUpState state) {
    return Column(
      key: const Key('sign-up-confirm-email'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.mark_email_read_outlined, size: 48),
        const SizedBox(height: 16),
        Text('Cek email Anda',
            style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          'Kami mengirim tautan konfirmasi ke ${state.email}. Buka tautan itu, lalu kembali ke sini dan '
          'masuk dengan email dan password tadi untuk mengisi data usaha.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('sign-up-to-login'),
          onPressed: () => widget.onBackToLogin(context),
          child: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Ke halaman masuk')),
        ),
      ],
    );
  }

  Widget _form(BuildContext context, SignUpState state) {
    final busy = state.isSubmitting;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Buat akun owner',
              style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('Akun ini dipakai untuk mengelola usaha: menu, staf, Cabang, dan perangkat.',
              style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          TextField(
            key: const Key('sign-up-email'),
            controller: _email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('sign-up-password'),
            controller: _password,
            enabled: !busy,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Password',
              helperText: 'Minimal ${SignUpCubit.minPasswordLength} karakter',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('sign-up-confirm'),
            controller: _confirm,
            enabled: !busy,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'Ulangi password', border: OutlineInputBorder()),
          ),
          if (state.status == SignUpStatus.failure) ...[
            const SizedBox(height: 12),
            Text(
              signUpMessage(state),
              key: const Key('sign-up-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('sign-up-submit'),
            onPressed: busy ? null : _submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Buat akun'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('sign-up-have-account'),
            onPressed: busy ? null : () => widget.onBackToLogin(context),
            child: const Text('Sudah punya akun? Masuk'),
          ),
        ],
      ),
    );
  }
}
