import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/models/user_model.dart';
import 'package:aqari_app/views/edit_profile_screen.dart';
import 'package:aqari_app/views/organization_verification_screen.dart';
import 'package:aqari_app/views/admin_panel_screen.dart';
import 'package:aqari_app/services/admin_service.dart';
import 'package:aqari_app/views/chat_list_screen.dart';
import 'package:aqari_app/views/workspace_invitations_screen.dart';
import 'package:aqari_app/views/offices_view.dart';
import 'package:aqari_app/views/favorites_view.dart';
import 'package:aqari_app/views/payment_history_screen.dart';
import 'package:aqari_app/views/wallet_screen.dart';
import 'package:aqari_app/views/login_screen.dart';
import 'package:aqari_app/views/settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final supabase = Supabase.instance.client;
  final AdminService _adminService = AdminService();
  late final StreamSubscription<AuthState> _authSubscription;
  bool _isAdmin = false;
  int _profileLoadRequestId = 0;

  User? _currentUser;
  bool _isLoadingData = false;
  UserModel? _userModel;
  Map<String, dynamic> _walletData = {'balance': 0, 'currency': 'ج.م'};
  bool _walletLoadFailed = false;
  String? _avatarUrl;

  @override
  void initState() {
    super.initState();
    _currentUser = supabase.auth.currentUser;
    if (_currentUser != null) {
      _loadUserData(_currentUser!.id, _currentUser!.email ?? '');
    }

    // مراقبة دقيقة لتغيرات تسجيل الدخول/الخروج
    _authSubscription = supabase.auth.onAuthStateChange.listen((data) {
      if (!mounted) return;

      final nextUser = data.session?.user ?? supabase.auth.currentUser;
      final userChanged = _currentUser?.id != nextUser?.id;

      setState(() {
        _currentUser = nextUser;

        // امسح بيانات الحساب السابق قبل عرض بيانات الحساب الجديد.
        if (nextUser == null || userChanged) {
          _userModel = null;
          _avatarUrl = null;
          _isAdmin = false;
          _walletData = {'balance': 0, 'currency': 'ج.م'};
          _walletLoadFailed = false;
          _isLoadingData = nextUser != null;
        }
      });

      if (nextUser != null) {
        _loadUserData(nextUser.id, nextUser.email ?? '');
      }
    });
  }

  Future<void> _loadUserData(String userId, String email) async {
    if (!mounted) return;
    // Ignore stale responses when multiple refreshes for the same account overlap.
    final requestId = ++_profileLoadRequestId;
    setState(() => _isLoadingData = true);

    try {
      // 1. جلب بيانات الـ Profile
      Map<String, dynamic>? profileRes;
      try {
        profileRes = await supabase
            .from('profiles')
            .select()
            .eq('id', userId)
            .maybeSingle();
      } catch (_) {
        profileRes = null;
      }

      if (!mounted ||
          _currentUser?.id != userId ||
          requestId != _profileLoadRequestId) {
        return;
      }

      if (profileRes != null) {
        _userModel = UserModel.fromMap(profileRes, userId);
        final avatarPath = profileRes['avatar_path']?.toString() ?? '';
        _avatarUrl = null;
        if (avatarPath.isNotEmpty) {
          try {
            _avatarUrl = avatarPath.startsWith('http')
                ? avatarPath
                : await supabase.storage
                    .from('profile_images')
                    .createSignedUrl(avatarPath, 3600);
          } catch (error) {
            debugPrint('تعذر إنشاء رابط صورة الحساب: $error');
          }
        }
      } else {
        _avatarUrl = null;
        _userModel = UserModel(
          uid: userId,
          email: email,
          name: email.split('@')[0],
        );
      }

      // قرار الإدارة يُقرأ من جدول admins المتحكم به من الخادم، وليس من
      // account_type القابل للكتابة من العميل.
      try {
        _isAdmin = await _adminService.isAdmin();
        if (!mounted ||
          _currentUser?.id != userId ||
          requestId != _profileLoadRequestId) {
        return;
      }
      } catch (_) {
        _isAdmin = false;
      }

      // 2. جلب بيانات المحفظة
      try {
        final walletRes = await supabase
            .from('wallets')
            .select()
            .eq('user_id', userId)
            .maybeSingle();
        if (!mounted ||
          _currentUser?.id != userId ||
          requestId != _profileLoadRequestId) {
        return;
      }
        if (walletRes != null) {
          _walletData = walletRes;
        } else {
          _walletData = {'balance': 0, 'currency': 'ج.م'};
        }
        _walletLoadFailed = false;
      } catch (error) {
        debugPrint('تعذر تحميل رصيد المحفظة: $error');
        _walletData = {'balance': 0, 'currency': 'ج.م'};
        _walletLoadFailed = true;
      }
    } catch (_) {
      // تجاهل أخطاء الطلبات القديمة إذا تغيّر الحساب أثناء التحميل.
      if (!mounted ||
          _currentUser?.id != userId ||
          requestId != _profileLoadRequestId) {
        return;
      }
      _userModel = UserModel(uid: userId, email: email, name: 'مستخدم');
      _walletData = {'balance': 0, 'currency': 'ج.م'};
      _walletLoadFailed = true;
    } finally {
      if (mounted &&
          _currentUser?.id == userId &&
          requestId == _profileLoadRequestId) {
        setState(() => _isLoadingData = false);
      }
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    // الطريقة الآمنة نهائياً: لو المستخدم غير مسجل دخول، اعرض شاشة تسجيل الدخول فوراً
    if (_currentUser == null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(isArabic ? 'حسابي' : 'My account',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFF003366),
          centerTitle: true,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.account_circle_outlined,
                    size: 80, color: Color(0xFF003366)),
                const SizedBox(height: 16),
                Text(
                  isArabic ? 'يرجى تسجيل الدخول لعرض حسابك والتحكم بإعداداتك' : 'Please sign in to view and manage your account',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF003366),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                  child: Text(isArabic ? 'تسجيل الدخول' : 'Sign in',
                      style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // لو جارٍ تحميل البيانات، اعرض مؤشر تحميل نظيف داخل Scaffold من غير شاشات سوداء
    if (_isLoadingData || _userModel == null) {
      return Scaffold(
        backgroundColor: Colors.grey[50],
        appBar: AppBar(
          title: const Text("حسابي",
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFF003366),
          centerTitle: true,
          elevation: 0,
        ),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF003366)),
        ),
      );
    }

    final bool isAdmin = _isAdmin;
    final balance = _walletData['balance'] ?? 0;
    final currency = _walletData['currency'] ?? 'ج.م';
    final email = _currentUser!.email ?? '';

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          isArabic ? 'حسابي' : 'My account',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          _buildProfileHeader(_userModel!, email),
          const SizedBox(height: 20),
          _buildWalletCard(balance, currency, unavailable: _walletLoadFailed),
          const SizedBox(height: 20),
          _SectionTitle(isArabic ? 'الإعدادات العامة' : 'General settings'),
          _ProfileTile(
            icon: Icons.settings_rounded,
            title: isArabic ? 'إعدادات التطبيق' : 'App settings',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          _ProfileTile(
            icon: Icons.chat_bubble_outline_rounded,
            title: isArabic ? 'رسائلي' : 'Messages',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChatListScreen()),
            ),
          ),
          _ProfileTile(
            icon: Icons.mail_outline_rounded,
            title: isArabic ? 'دعوات فرق العمل' : 'Workspace invitations',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const WorkspaceInvitationsScreen(),
              ),
            ),
          ),
          _ProfileTile(
            icon: Icons.apartment_rounded,
            title: isArabic ? 'دليل المكاتب العقارية' : 'Real estate offices',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OfficesView()),
            ),
          ),
          _ProfileTile(
            icon: Icons.favorite_border_rounded,
            title: isArabic ? 'عقاراتي المفضلة' : 'My favorites',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FavoritesView()),
            ),
          ),
          _ProfileTile(
            icon: Icons.receipt_long_rounded,
            title: isArabic ? 'سجل العمليات المالية' : 'Payment history',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PaymentHistoryScreen()),
            ),
          ),
          _ProfileTile(
            icon: Icons.edit_rounded,
            title: isArabic ? 'تعديل الملف الشخصي' : 'Edit profile',
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditProfileScreen(
                    userData: _userModel!.toMap(),
                  ),
                ),
              );
              if (_currentUser != null) {
                _loadUserData(_currentUser!.id, _currentUser!.email ?? '');
              }
            },
          ),
          if (isAdmin) ...[
            const SizedBox(height: 10),
            _SectionTitle(isArabic ? 'لوحة الإدارة' : 'Administration'),
            _ProfileTile(
              icon: Icons.admin_panel_settings_rounded,
              title: isArabic ? 'لوحة تحكم المسؤول' : 'Admin dashboard',
              color: Colors.red.shade700,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
              ),
            ),
          ],
          if (_userModel!.accountType == 'company' ||
              _userModel!.accountType == 'office') ...[
            const SizedBox(height: 10),
            _SectionTitle(isArabic ? 'توثيق الجهة' : 'Organization verification'),
            _ProfileTile(
              icon: Icons.verified_user_outlined,
              title: _userModel!.isVerifiedOffice ||
                      _userModel!.isVerifiedCompany
                  ? "جهتك موثقة من زهرة"
                  : "طلب توثيق ${_userModel!.accountType == 'office' ? 'المكتب' : 'الشركة'} (اختياري)",
              subtitle: _userModel!.isVerifiedOffice ||
                      _userModel!.isVerifiedCompany
                  ? "شارة التوثيق معتمدة من إدارة زهرة"
                  : "ارفع مستندات إثبات النشاط للحصول على شارة التوثيق",
              onTap: () {
                if (_userModel!.isVerifiedOffice ||
                    _userModel!.isVerifiedCompany) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('هذا الحساب حاصل بالفعل على شارة التوثيق من زهرة'),
                    ),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrganizationVerificationScreen(
                      organizationType: _userModel!.accountType,
                      organizationName: _userModel!.companyName.isNotEmpty
                          ? _userModel!.companyName
                          : _userModel!.name,
                      phone: _userModel!.phone,
                      email: email,
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 20),
          _ProfileTile(
            icon: Icons.logout_rounded,
            title: isArabic ? 'تسجيل الخروج' : 'Sign out',
            color: Colors.red.shade700,
            onTap: () => _confirmLogout(context),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildAvatarInitial(String initial) {
    return Center(
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.bold,
          color: Color(0xFF003366),
        ),
      ),
    );
  }

  Widget _buildProfileHeader(UserModel userModel, String email) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final String displayName =
        userModel.name.isNotEmpty ? userModel.name : email.split('@')[0];
    final String initial =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : "U";
    final avatarUrl = _avatarUrl;

    return Column(
      children: [
        CircleAvatar(
          radius: 45,
          backgroundColor: const Color(0xFF003366).withOpacity(0.1),
          child: ClipOval(
            child: avatarUrl == null
                ? _buildAvatarInitial(initial)
                : Image.network(
                    avatarUrl,
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildAvatarInitial(initial),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          displayName,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF003366),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          email,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        if (userModel.isVerifiedOffice || userModel.isVerifiedCompany) ...[
          const SizedBox(height: 8),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified, color: Color(0xFF16865B), size: 17),
              SizedBox(width: 5),
              Text(
                isArabic ? 'موثّق من زهرة' : 'Verified by Zahra',
                style: TextStyle(
                  color: Color(0xFF16865B),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildWalletCard(num balance, String currency, {required bool unavailable}) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
      child: Card(
      elevation: 0,
      color: const Color(0xFF003366),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.account_balance_wallet_rounded,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isArabic ? 'الرصيد المتاح' : 'Available balance',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    unavailable ? (isArabic ? 'الرصيد غير متاح حالياً' : 'Balance unavailable') : '$balance $currency',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          "تسجيل الخروج",
          style:
              TextStyle(color: Color(0xFF003366), fontWeight: FontWeight.bold),
        ),
        content: Text(
          isArabic ? 'هل أنت متأكد من رغبتك في تسجيل الخروج؟' : 'Are you sure you want to sign out?',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(isArabic ? 'إلغاء' : 'Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("تسجيل الخروج",
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (result != true || !mounted) return;

    try {
      await supabase.auth.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("تعذر تسجيل الخروج حالياً. تحقق من اتصالك وحاول مرة أخرى."),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }
}

class _ProfileTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? color;
  final String? subtitle;

  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final Color tileColor = color ?? const Color(0xFF003366);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tileColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: tileColor, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: tileColor == Colors.red.shade700
                ? Colors.red.shade700
                : const Color(0xFF003366),
          ),
        ),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: Icon(Icons.arrow_forward_ios_rounded,
            size: 14, color: Colors.grey.shade400),
        onTap: onTap,
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
          );
  }
}
