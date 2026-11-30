import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/pin_login/pin_login_cubit.dart';
import '../features/pin_login/pin_login_page.dart';
import '../features/pin_login/pin_login_repository.dart';
import 'theme.dart';

/// Akar aplikasi. Sumber data disuntikkan supaya tes dan produksi memakai jalur yang sama.
class PosApp extends StatelessWidget {
  const PosApp({super.key, required this.cashierDirectory, required this.pinVerifier});

  final CashierDirectory cashierDirectory;
  final PinVerifier pinVerifier;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS F&B',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      home: BlocProvider(
        create: (_) => PinLoginCubit(directory: cashierDirectory, verifier: pinVerifier)..load(),
        child: PinLoginPage(
          onLoggedIn: (context, cashier) => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => _OrderPlaceholder(cashier: cashier)),
          ),
        ),
      ),
    );
  }
}

/// Pengganti sementara layar order (tiket berikutnya).
class _OrderPlaceholder extends StatelessWidget {
  const _OrderPlaceholder({required this.cashier});

  final Cashier cashier;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text('Halo, ${cashier.name}', style: Theme.of(context).textTheme.headlineMedium),
      ),
    );
  }
}
