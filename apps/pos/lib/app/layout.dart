import 'package:material_ui/material_ui.dart';

/// Batas lebar (dp) di bawahnya layar dianggap HP / tablet portrait sempit:
/// tata letak satu kolom. Di atasnya: tata letak tablet landscape (berdampingan).
const double compactBreakpoint = 900;

/// true bila layar lebih sempit dari [breakpoint] (default [compactBreakpoint]).
bool isCompactWidth(BuildContext context, {double breakpoint = compactBreakpoint}) =>
    MediaQuery.sizeOf(context).width < breakpoint;
