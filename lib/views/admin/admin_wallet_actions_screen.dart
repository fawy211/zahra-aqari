import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminWalletActionsScreen extends StatefulWidget {
  const AdminWalletActionsScreen({super.key});
  @override
  State<AdminWalletActionsScreen> createState() => _AdminWalletActionsScreenState();
}

class _AdminWalletActionsScreenState extends State<AdminWalletActionsScreen> {
  final db = Supabase.instance.client;
  final email = TextEditingController();
  final amount = TextEditingController();
  final reason = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    email.dispose();
    amount.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> sendBonus() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final value = num.tryParse(amount.text.trim());
    if (!email.text.contains('@') || value == null || value <= 0 || value > 50000 || reason.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'راجع البريد والمبلغ وسبب المكافأة' : 'Check the email, amount and bonus reason')));
      return;
    }
    setState(() => saving = true);
    try {
      await db.rpc('wallet_admin_credit_user', params: {
        'p_user_email': email.text.trim(),
        'p_amount': value,
        'p_reason': reason.text.trim(),
        'p_idempotency_key': 'bonus-\${DateTime.now().microsecondsSinceEpoch}',
      });
      email.clear(); amount.clear(); reason.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'تمت إضافة المكافأة إلى المحفظة' : 'Bonus credited successfully')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((isArabic ? 'تعذرت إضافة المكافأة: ' : 'Could not add bonus: ') + e.toString())));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'مكافآت أرصدة المستخدمين' : 'User wallet bonuses')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const Icon(Icons.card_giftcard, size: 48, color: Color(0xFFC5A059)),
        const SizedBox(height: 12),
        Text(isArabic ? 'إضافة رصيد تشجيعي' : 'Add a promotional bonus', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(isArabic ? 'يُسجل الرصيد كمكافأة إدارية مع حفظ المشرف والسبب في سجل المحفظة.' : 'The credit is recorded as an admin bonus with the administrator and reason in the wallet ledger.'),
        const SizedBox(height: 18),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: isArabic ? 'البريد الإلكتروني للمستخدم' : 'User email')),
        const SizedBox(height: 12),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: isArabic ? 'قيمة المكافأة بالجنيه' : 'Bonus amount (EGP)')),
        const SizedBox(height: 12),
        TextField(controller: reason, maxLength: 250, decoration: InputDecoration(labelText: isArabic ? 'سبب المكافأة' : 'Bonus reason')),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: saving ? null : sendBonus, icon: saving ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.card_giftcard), label: Text(isArabic ? 'إضافة المكافأة' : 'Add bonus')),
      ]),
    );
  }
}
