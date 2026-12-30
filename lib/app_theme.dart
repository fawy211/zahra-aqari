import 'package:flutter/material.dart';

/// Shared light and dark themes for the whole application.
class AppTheme {
  AppTheme._();

  static const Color primaryColor = Color(0xFF003366);
  static const Color accentColor = Color(0xFFC5A059);

  static ThemeData light({String? fontFamily}) => _build(
        brightness: Brightness.light,
        fontFamily: fontFamily,
        seedColor: primaryColor,
        primaryColor: primaryColor,
        scaffoldBackground: const Color(0xFFF7F8FA),
        surface: Colors.white,
        appBarBackground: primaryColor,
        appBarForeground: Colors.white,
      );

  static ThemeData dark({String? fontFamily}) => _build(
        brightness: Brightness.dark,
        fontFamily: fontFamily,
        seedColor: accentColor,
        primaryColor: const Color(0xFF8DB8E8),
        scaffoldBackground: const Color(0xFF101722),
        surface: const Color(0xFF182231),
        appBarBackground: const Color(0xFF182231),
        appBarForeground: Colors.white,
      );

  static ThemeData _build({
    required Brightness brightness,
    required String? fontFamily,
    required Color seedColor,
    required Color primaryColor,
    required Color scaffoldBackground,
    required Color surface,
    required Color appBarBackground,
    required Color appBarForeground,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: primaryColor,
      secondary: accentColor,
      brightness: brightness,
      surface: surface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: scheme,
      primaryColor: primaryColor,
      scaffoldBackgroundColor: scaffoldBackground,
      dividerColor: brightness == Brightness.dark
          ? Colors.white12
          : const Color(0xFFE5E8ED),
      appBarTheme: AppBarTheme(
        backgroundColor: appBarBackground,
        foregroundColor: appBarForeground,
        centerTitle: true,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: brightness == Brightness.dark ? 0 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: brightness == Brightness.dark
                ? Colors.white10
                : const Color(0xFFE9ECF1),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.dark
            ? const Color(0xFF202C3B)
            : const Color(0xFFF7F8FA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            brightness == Brightness.dark ? const Color(0xFF29384A) : null,
        contentTextStyle: TextStyle(
          color: brightness == Brightness.dark ? Colors.white : null,
        ),
      ),
    );
  }
}
