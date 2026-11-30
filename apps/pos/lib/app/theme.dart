import 'package:material_ui/material_ui.dart';

/// Warna aksen dari mockup "Alur Kasir" (hijau tua). Belum ada design system merek.
const posAccent = Color(0xFF0F766E);

ThemeData buildPosTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: posAccent),
    scaffoldBackgroundColor: const Color(0xFFF4F5F7),
    visualDensity: VisualDensity.standard,
  );
}
