import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

/// Take every color from here or from `Theme.of(context).colorScheme`. A fixed white or grey can't
/// be read in one of the two modes.
ThemeData cityFixTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(seedColor: Colors.teal, brightness: brightness);
  return ThemeData(
    colorScheme: colors,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      centerTitle: true,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
  );
}

/// The color that stands for a status, and the one to write on it. On the map, the color is all
/// there is, so these differ in how light they are too: also who can't tell red from green knows
/// them apart.
({Color back, Color text}) statusColors(ReportStatus status, Brightness brightness) {
  final isLight = brightness == Brightness.light;
  return switch (status) {
    ReportStatus.pending => (back: Color(isLight ? 0xFFB48502 : 0xFFF0A030), text: Colors.black),
    ReportStatus.inProgress =>
      isLight
          ? (back: const Color(0xFF1557B0), text: Colors.white)
          : (back: const Color(0xFF4A8DEB), text: Colors.black),
    ReportStatus.resolved =>
      isLight
          ? (back: const Color(0xFF1F7D58), text: Colors.white)
          : (back: const Color(0xFF7EE6B4), text: Colors.black),
    ReportStatus.rejected => (back: Color(isLight ? 0xFF8E1616 : 0xFFB83A40), text: Colors.white),
    ReportStatus.other =>
      isLight
          ? (back: const Color(0xFF5F5F5F), text: Colors.white)
          : (back: const Color(0xFFA8A8A8), text: Colors.black),
  };
}
