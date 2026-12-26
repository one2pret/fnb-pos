import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'owner_auth_repository.dart';
import 'owner_login_cubit.dart';

/// Teks pesan gagal login (bahasa Indonesia). Publik supaya tes memakai teks yang sama.
String ownerLoginMessage(OwnerLoginState state) {
  switch (state.inputError) {
    case OwnerLoginInputError.emptyFields:
      return 'Email dan password wajib diisi.';
    case OwnerLoginInputError.invalidEmail:
      return 'Format email belum benar.';
    case null:
      break;
  }
  switch (state.failure) {
    case LoginFailureReason.invalidCredentials:
      return 'Email atau password salah.';
    case LoginFailureReason.emailNotConfirmed:
      return 'Email belum dikonfirmasi. Buka tautan konfirmasi di email Anda.';
    case LoginFailureReason.network:
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.';
    case LoginFailureReason.tooManyRequests:
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
    case LoginFailureReason.unknown:
    case null:
      return 'Login gagal. Coba lagi.';
  }
}

/// Layar login owner/manager dengan email (butuh internet).
class OwnerLoginPage extends StatefulWidget {
  const OwnerLoginPage({super.key, required this.onLoggedIn, this.onCancel, this.onSignUp});

  /// Kembali ke layar kasir. null = tombol kembali tidak tampil.
  final void Function(BuildContext context)? onCancel;

  final void Function(BuildContext context) onLoggedIn;

  /// Buka pendaftaran usaha baru. null = tombol tidak tampil (mis. di perangkat yang sudah terdaftar).
  final void Function(BuildContext context)? onSignUp;

  @override
  State<OwnerLoginPage> createState() => _OwnerLoginPageState();
}

class _OwnerLoginPageState extends State<OwnerLoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    context.read<OwnerLoginCubit>().submit(email: _email.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OwnerLoginCubit, OwnerLoginState>(
      listenWhen: (prev, next) => next.status == OwnerLoginStatus.success && prev.status != next.status,
      listener: (context, _) => widget.onLoggedIn(context),
      builder: (context, state) {
        final busy = state.isSubmitting;
        return Scaffold(
          appBar: widget.onCancel == null
              ? null
              : AppBar(leading: BackButton(onPressed: () => widget.onCancel!(context))),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Masuk sebagai Owner',
                          style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Text('Gunakan email dan password akun usaha Anda.',
                          style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      TextField(
                        key: const Key('owner-email'),
                        controller: _email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('owner-password'),
                        controller: _password,
                        enabled: !busy,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
                            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                      if (state.status == OwnerLoginStatus.failure) ...[
                        const SizedBox(height: 12),
                        Text(
                          ownerLoginMessage(state),
                          key: const Key('owner-login-error'),
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        key: const Key('owner-login-submit'),
                        onPressed: busy ? null : _submit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: busy
                              ? const SizedBox(
                                  height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Masuk'),
                        ),
                      ),
                      if (widget.onSignUp case final signUp?) ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 8),
                        Text('Belum punya akun usaha?',
                            style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('owner-sign-up'),
                          onPressed: busy ? null : () => signUp(context),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Daftar usaha baru'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
