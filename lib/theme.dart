import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

/// Take every colour from here or from `Theme.of(context).colorScheme`. A fixed white or grey can't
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

/// The colour that stands for a status, and the one to write on it.
({Color back, Color text}) statusColors(ReportStatus status, Brightness brightness) {
  final seed = switch (status) {
    ReportStatus.pending => Colors.orange,
    ReportStatus.inProgress => Colors.blue,
    ReportStatus.resolved => Colors.green,
    ReportStatus.rejected => Colors.red,
  };
  final colors = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  return (back: colors.primary, text: colors.onPrimary);
}
