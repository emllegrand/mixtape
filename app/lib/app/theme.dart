import 'package:material_ui/material_ui.dart';

/// The amber of the logo: play buttons, progress, main actions.
const amber = Color(0xFFFFB020);

/// What is written or drawn on top of the amber.
const onAmber = Color(0xFF17110F);

final mixtapeTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFFE8734A),
    brightness: Brightness.dark,
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: amber,
    foregroundColor: onAmber,
  ),
);
