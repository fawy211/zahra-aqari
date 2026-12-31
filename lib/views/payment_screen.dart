import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentScreen extends StatefulWidget {
  final String propertyId;
  const PaymentScreen({super.key, required this.propertyId});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool processing = false;
  Future<void> purchase() async {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    if (widget.propertyId.trim().isEmpty) return;
    setState(() => processing = true);
    try {
      final result = await Supabase.instance.client.rpc(
        'wallet_purchase_featured_ad',
        params: {
          'p_property_id': widget.propertyId,
          'p_idempotency_key': 'featured-\${DateTime.now().microsecondsSinceEpoch}',
        },
      );
      if (!mounted) return;
      final data = Map<String, dynamic>.from(result as Map);
      final expiry = DateTime.tryParse(data['expires_at']?.toString() ?? '')?.toLocal();
      final expiryText = expiry == null ? '' : '\${expiry.day}/\${expiry.month}/\${expiry.year}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(isEnglish
            ? 'Listing featured for 10 days. Ends: $expiryText'
            : 'تم تمييز الإعلان لمدة 10 أيام. ينتهي في: $expiryText'),
        backgroundColor: Colors.green,
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text((isEnglish ? 'Could not feature listing: ' : 'تعذر تمييز الإعلان: ') + e.toString()),
        backgroundColor: Colors.red,
      ));
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(isEnglish ? 'Promote listing' : 'تمييز الإعلان')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.workspace_premium_rounded, size: 76, color: Color(0xFFC5A059)),
            const SizedBox(height: 18),
            Text(isEnglish ? 'Featured listing' : 'تمييز الإعلان', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 10),
            Text(
              isEnglish
                ? 'Your listing will receive featured status for 10 days.'
                : 'سيحصل إعلانك على حالة مميز لمدة 10 أيام.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Text(isEnglish ? 'EGP 100' : '100 جنيه مصري',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF003366))),
            const SizedBox(height: 8),
            Text(isEnglish
              ? 'The amount will be deducted from your Zahra wallet after the server confirms the purchase.'
              : 'سيتم خصم المبلغ من محفظة زهرة بعد تأكيد العملية على الخادم.',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: processing ? null : purchase,
              icon: processing ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.workspace_premium),
              label: Text(isEnglish ? 'Pay EGP 100 and feature for 10 days' : 'ادفع 100 جنيه وميّز الإعلان لمدة 10 أيام'),
            )),
          ]),
        ),
      ),
    );
  }
}
