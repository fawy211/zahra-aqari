import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../services/subscription_service.dart';
import '../models/subscription_plan.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final SubscriptionService _subService = SubscriptionService();
  final SupabaseClient _supabase = Supabase.instance.client;
  late final Future<List<SubscriptionPlan>> _plansFuture;

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';
  String _text(String ar, String en) => _isEnglish ? en : ar;

  @override
  void initState() {
    super.initState();
    _plansFuture = _subService.fetchPlans();
  }

  // اعرض الحدود الفعلية المخزنة في تعريف الباقة حتى لا تختلف المميزات
  // الظاهرة للمستخدم عن الحدود التي يعتمد عليها التطبيق.
  List<String> _getFeaturesForPlan(SubscriptionPlan plan) {
    final adsLimit = plan.maxAdsPerMonth;
    final videoMinutes = (plan.maxVideoDuration / 60).floor();
    return [
      adsLimit <= 0
          ? _text('عدد الإعلانات غير محدود', 'Unlimited ads')
          : _text('إضافة حتى $adsLimit إعلانات شهرياً', 'Up to $adsLimit ads per month'),
      videoMinutes <= 0
          ? _text('لا يتوفر رفع فيديو لهذه الباقة', 'Video uploads are not included in this plan')
          : _text('فيديو لكل إعلان بمدة تصل إلى $videoMinutes دقيقة', 'One video per ad, up to $videoMinutes minutes'),
      if (plan.description.isNotEmpty) plan.description,
      ...plan.extraDetails,
    ];
  }

  Future<void> _handleSubscription(BuildContext context, SubscriptionPlan plan) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_text('يرجى تسجيل الدخول أولاً للاشتراك', 'Please sign in before subscribing'))),
      );
      return;
    }

    final currencyFormat = NumberFormat.currency(locale: 'ar_EG', symbol: 'ج.م');
    final priceText = plan.price == 0 ? "مجاناً" : currencyFormat.format(plan.price);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(_text('تأكيد الاشتراك', 'Confirm subscription')), 
        content: Text(
          "هل تريد الاشتراك في ${plan.name} بقيمة $priceText لمدة ${plan.durationDays} يوم؟\n"
          "سيتم خصم المبلغ من رصيد محفظتك داخل زهرة فقط. إذا كانت هذه باقة مختلفة فستبدأ فوراً، أما تجديد نفس الباقة السارية فيُضاف إلى تاريخ انتهائها.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('إلغاء', 'Cancel')), 
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('تأكيد الاشتراك', 'Confirm subscription')), 
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final result = await _subService.purchasePlan(plan);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final expires = DateTime.tryParse(result['expires_at']?.toString() ?? '');
      final expiryText = expires == null
          ? ''
          : DateFormat('yyyy/MM/dd').format(expires.toLocal());
      final balance = result['balance'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تفعيل باقة ${result['plan_name'] ?? plan.name}. '
            'تاريخ الانتهاء: $expiryText. الرصيد المتبقي: $balance ج.م',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_text('تعذر إتمام الاشتراك: $e', 'Could not complete subscription: $e'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormat =
        NumberFormat.currency(locale: 'ar_EG', symbol: 'ج.م');

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          _text('الاشتراك فى منصة زهره العقارية', 'Zahra subscription plans'),
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: FutureBuilder<List<SubscriptionPlan>>(
        future: _plansFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF003366)),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(_text('تعذر تحميل الباقات حالياً. حاول مرة أخرى لاحقاً.', 'Could not load plans. Please try again later.')), 
            );
          }

          final plans = snapshot.data ?? const <SubscriptionPlan>[];
          if (plans.isEmpty) {
            return Center(child: Text(_text('لا توجد باقات متاحة حالياً', 'No subscription plans are currently available')));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: plans.length,
            itemBuilder: (context, index) {
              final plan = plans[index];
              final bool isFree = plan.price == 0;
              final List<String> planFeatures = _getFeaturesForPlan(plan);

              return Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                )
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          plan.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF003366),
                          ),
                        ),
                      ),
                      // شارة مخصصة للباقات المدفوعة والمجانية
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color:
                              (isFree ? Colors.green : const Color(0xFFC5A059))
                                  .withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isFree ? "خدمة مجانية" : "باقة مميزة",
                          style: TextStyle(
                            color: isFree
                                ? Colors.green.shade700
                                : const Color(0xFFC5A059),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isFree
                        ? "مجاناً"
                        : '${currencyFormat.format(plan.price)} / ${plan.durationDays} يوم',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: isFree
                          ? Colors.green.shade700
                          : const Color(0xFF003366),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1),
                  ),
                  const Text(
                    "مميزات الباقة:",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF003366),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...planFeatures.map((feature) => Padding(
                        padding: const EdgeInsets.only(bottom: 6.0),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_rounded,
                                color: isFree
                                    ? Colors.green
                                    : const Color(0xFFC5A059),
                                size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                feature,
                                style: TextStyle(
                                    fontSize: 13, color: Colors.grey.shade700),
                              ),
                            ),
                          ],
                        ),
                      )),
                  ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFC5A059),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _handleSubscription(context, plan),
                        child: Text(
                          isFree ? 'تفعيل الباقة المجانية' : 'اشترك الآن',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
              );
            },
          );
        },
      ),
    );
  }
}
