import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/app_preferences.dart';
import 'package:aqari_app/views/home_screen.dart';
import 'package:aqari_app/views/login_screen.dart';
import 'package:aqari_app/views/auth_wrapper.dart';
import 'package:aqari_app/supabase_options.dart';
import 'package:aqari_app/l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppPreferences.instance.load();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  runApp(const ProviderScope(child: ZaharApp()));
}

class ZaharApp extends StatelessWidget {
  const ZaharApp({super.key});

  static const _primaryColor = Color(0xFF003366);
  static const _accentColor = Color(0xFFC5A059);

  ThemeData _lightTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily: 'Cairo',
        colorScheme: ColorScheme.fromSeed(
          seedColor: _primaryColor,
          primary: _primaryColor,
          secondary: _accentColor,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      );

  ThemeData _darkTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Cairo',
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accentColor,
          primary: const Color(0xFF8DB8E8),
          secondary: _accentColor,
          brightness: Brightness.dark,
          surface: const Color(0xFF182231),
        ),
        scaffoldBackgroundColor: const Color(0xFF101722),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF182231),
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF182231),
          surfaceTintColor: Colors.transparent,
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        dividerColor: Colors.white12,
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferences.instance,
      builder: (context, _) {
        final preferences = AppPreferences.instance;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'زهرة العقاري',
          locale: preferences.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: _lightTheme(),
          darkTheme: _darkTheme(),
          themeMode: preferences.themeMode,
          home: const AuthWrapper(),
          routes: {
            '/home': (context) => const HomeScreen(),
            '/login': (context) => const LoginScreen(),
          },
        );
      },
    );
  }
}
