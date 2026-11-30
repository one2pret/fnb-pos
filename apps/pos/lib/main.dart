import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'features/pin_login/pin_login_repository.dart';

/// Sementara memakai data contoh. Diganti data PowerSync di tiket #8.
void main() {
  runApp(
    const PosApp(
      cashierDirectory: InMemoryCashierDirectory([
        Cashier(userId: 'demo-rina', name: 'Rina', roleLabel: 'Kasir'),
        Cashier(userId: 'demo-dimas', name: 'Dimas', roleLabel: 'Kasir'),
        Cashier(userId: 'demo-sari', name: 'Sari', roleLabel: 'Manager'),
      ]),
      pinVerifier: InMemoryPinVerifier({'demo-rina': '1234', 'demo-dimas': '5678', 'demo-sari': '0000'}),
    ),
  );
}
