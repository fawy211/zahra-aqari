import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'home_screen.dart';
import 'login_screen.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final SupabaseClient _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isAuthenticated = false;
  String? _authCheckError;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _checkAuth();

    // تحديث الشاشة عند تسجيل الدخول أو الخروج.
    _authSubscription = _supabase.auth.onAuthStateChange.listen((data) {
      if (mounted) {
        _checkAuth();
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _checkAuth() {
    if (!mounted) return;

    try {
      setState(() {
        _isAuthenticated = _supabase.auth.currentSession != null;
        _authCheckError = null;
        _isLoading = false;
      });
    } catch (_) {
      setState(() {
        _authCheckError =
            'تعذر التحقق من الحساب. أغلق التطبيق وحاول مرة أخرى.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF003366),
          ),
        ),
      );
    }

    if (_authCheckError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.orange),
                const SizedBox(height: 16),
                Text(_authCheckError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _checkAuth,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // جميع الحسابات المسجلة، بما فيها المشرف، تبدأ من الصفحة الرئيسية.
    // لوحة الإدارة تظل متاحة للمشرف من صفحة «حسابي».
    // Public browsing is available to everyone; individual actions enforce auth.
    return const HomeScreen();
  }
}
