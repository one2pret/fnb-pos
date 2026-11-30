import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/sample_data.dart';
import 'features/order/menu_repository.dart';
import 'features/pin_login/pin_login_repository.dart';

/// Sementara memakai data contoh (lib/app/sample_data.dart).
void main() {
  runApp(
    const PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      cashierDirectory: InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: InMemoryPinVerifier(samplePins),
      menuRepository: InMemoryMenuRepository(sampleMenu),
    ),
  );
}
