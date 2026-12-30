import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/views/home_screen.dart';
import 'package:aqari_app/views/login_screen.dart';

/// Public browsing stays available; this screen is shown only for account-only actions.
class LoginRequiredView extends StatelessWidget {
  final String message;

  const LoginRequiredView({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final signedIn = Supabase.instance.client.auth.currentUser != null;
        return Scaffold(
          appBar: AppBar(
            title: const Text('تسجيل الدخول مطلوب'),
            backgroundColor: const Color(0xFF003366),
            foregroundColor: Colors.white,
            centerTitle: true,
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(signedIn ? Icons.check_circle_outline : Icons.lock_outline,
                      size: 56, color: const Color(0xFF003366)),
                  const SizedBox(height: 16),
                  Text(
                    signedIn ? 'تم تسجيل الدخول بنجاح. يمكنك متابعة استخدام زهرة.' : message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: signedIn
                          ? () => Navigator.of(context).pushAndRemoveUntil(
                                MaterialPageRoute(builder: (_) => const HomeScreen()),
                                (route) => false,
                              )
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const LoginScreen()),
                              ),
                      icon: Icon(signedIn ? Icons.arrow_forward : Icons.login),
                      label: Text(signedIn ? 'متابعة إلى التطبيق' : 'تسجيل الدخول'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF003366),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
