import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/app_preferences.dart';
import 'package:aqari_app/app_theme.dart';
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferences.instance,
      builder: (context, _) {
        final preferences = AppPreferences.instance;
        // Cairo is intended for Arabic UI; use the platform's natural font
        // stack for English to avoid Arabic-first glyph metrics and spacing.
        final fontFamily =
            preferences.locale.languageCode == 'ar' ? 'Cairo' : null;

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: preferences.locale.languageCode == 'ar'
              ? 'زهرة العقاري'
              : 'Zahra Real Estate',
          locale: preferences.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light(fontFamily: fontFamily),
          darkTheme: AppTheme.dark(fontFamily: fontFamily),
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
