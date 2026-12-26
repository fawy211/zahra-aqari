import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/app_preferences.dart';
import 'package:aqari_app/views/login_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _primary = Color(0xFF003366);
  static const _gold = Color(0xFFC5A059);

  Future<void> _logout(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signOut();
      if (!context.mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('حدث خطأ أثناء تسجيل الخروج: $error'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _chooseLanguage(BuildContext context) async {
    final preferences = AppPreferences.instance;
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Text('🇪🇬', style: TextStyle(fontSize: 24)),
              title: const Text('العربية'),
              trailing: preferences.locale.languageCode == 'ar'
                  ? const Icon(Icons.check_circle, color: _gold)
                  : null,
              onTap: () => Navigator.pop(sheetContext, 'ar'),
            ),
            ListTile(
              leading: const Text('🇺🇸', style: TextStyle(fontSize: 24)),
              title: const Text('English'),
              trailing: preferences.locale.languageCode == 'en'
                  ? const Icon(Icons.check_circle, color: _gold)
                  : null,
              onTap: () => Navigator.pop(sheetContext, 'en'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (selected != null) await preferences.setLanguage(selected);
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10, top: 8),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
      );

  Widget _iconBox(IconData icon, {Color color = _primary}) => Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: color.withOpacity(0.09),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, color: color),
      );

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final preferences = AppPreferences.instance;

    return AnimatedBuilder(
      animation: preferences,
      builder: (context, _) {
        final isArabic = preferences.locale.languageCode == 'ar';
        final isDark = preferences.isDarkMode;
        final cardColor = Theme.of(context).cardTheme.color ??
            Theme.of(context).colorScheme.surface;
        final borderColor = Theme.of(context).dividerColor.withOpacity(0.25);

        return Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'الإعدادات' : 'Settings',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            children: [
              if (user != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      _iconBox(Icons.person_rounded),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(isArabic ? 'حساب المستخدم' : 'Account',
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 3),
                            Text(
                              user.email ?? (isArabic ? 'حساب معتمد' : 'Verified account'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              _sectionTitle(isArabic ? 'التفضيلات العامة' : 'General preferences'),
              Container(
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBox(Icons.language_rounded),
                      title: Text(isArabic ? 'لغة التطبيق' : 'App language',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(isArabic ? 'العربية' : 'English'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _chooseLanguage(context),
                    ),
                    Divider(height: 1, indent: 16, endIndent: 16, color: borderColor),
                    SwitchListTile(
                      secondary: _iconBox(Icons.dark_mode_rounded),
                      title: Text(isArabic ? 'الوضع الليلي' : 'Dark mode',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(isDark
                          ? (isArabic ? 'مفعّل' : 'On')
                          : (isArabic ? 'غير مفعّل' : 'Off')),
                      value: isDark,
                      activeThumbColor: _gold,
                      onChanged: preferences.setDarkMode,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _sectionTitle(isArabic ? 'الدعم والحساب' : 'Support & account'),
              Container(
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBox(Icons.privacy_tip_rounded),
                      title: Text(isArabic ? 'سياسة الخصوصية' : 'Privacy policy'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(isArabic
                            ? 'صفحة سياسة الخصوصية غير مربوطة حاليًا'
                            : 'Privacy policy page is not connected yet')),
                      ),
                    ),
                    Divider(height: 1, indent: 16, endIndent: 16, color: borderColor),
                    ListTile(
                      leading: _iconBox(Icons.logout_rounded, color: Colors.red),
                      title: Text(
                        isArabic ? 'تسجيل الخروج' : 'Sign out',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.redAccent,
                        ),
                      ),
                      onTap: () => _logout(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
