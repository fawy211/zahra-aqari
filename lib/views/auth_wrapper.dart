import 'package:flutter/material.dart';
import 'home_screen.dart';

/// Public entry point: browsing does not require an account.
/// Account-only actions enforce authentication at their own entry points.
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) => const HomeScreen();
}
