import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/subscription_plan.dart';

class SubscriptionService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // مصدر موحد لتعريفات الباقات حتى لا تختلف الأسماء والأسعار
  // والحدود بين شاشة الاشتراك والخدمات الأخرى.
  List<SubscriptionPlan> get availablePlans => SubscriptionPlan.availablePlans;

  /// جلب الباقات الفعالة من قاعدة البيانات فقط حتى لا تظهر أسعار أو باقات قديمة.
  Future<List<SubscriptionPlan>> fetchPlans() async {
    try {
      final response = await _supabase.from('subscription_plans').select().eq('is_active', true).order('price');

      if ((response as List).isEmpty) {
        return <SubscriptionPlan>[];
      }
      {
        return (response as List).map((data) {
          final features = Map<String, dynamic>.from(data['features'] as Map? ?? {});
          return SubscriptionPlan(
            id: data['id']?.toString() ?? '',
            name: data['name'] as String? ?? '',
            price: data['price'] is num
                ? (data['price'] as num).toDouble()
                : double.tryParse('${data['price']}') ?? 0,
            maxAdsPerMonth: features['max_ads_per_month'] is num ? (features['max_ads_per_month'] as num).toInt() : 0,
            maxVideoDuration: features['max_video_duration'] is num ? (features['max_video_duration'] as num).toInt() : 0,
            durationDays: data['duration_days'] is num ? (data['duration_days'] as num).toInt() : 30,
            description: features['description']?.toString() ?? '',
            extraDetails: features['details'] is List ? List<String>.from(features['details']) : const [],
          );
        }).toList();
      }
    } catch (e) {
      debugPrint("خطأ في جلب خطط الاشتراكات من الخادم: $e");
      rethrow;
    }
  }


  /// شراء/تفعيل الباقة عبر RPC؛ السعر والمدة يؤخذان من قاعدة البيانات حصراً.
  Future<Map<String, dynamic>> purchasePlan(SubscriptionPlan plan) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw StateError('يرجى تسجيل الدخول أولاً');
    }
    final key = 'sub_${user.id}_${DateTime.now().microsecondsSinceEpoch}';
    final response = await _supabase.rpc(
      'wallet_purchase_subscription',
      params: {
        'p_plan_id': plan.id,
        'p_idempotency_key': key,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  SubscriptionPlan getPlanByName(String planName) {
    return availablePlans.firstWhere(
      (plan) => plan.name == planName,
      orElse: () => availablePlans[0],
    );
  }

  DateTime getExpiryDate({int days = 90}) {
    return DateTime.now().add(Duration(days: days));
  }

  bool canPostNewAd(int currentAdsCount, SubscriptionPlan plan) {
    // The subscription screen treats zero or a negative limit as unlimited.
    // Keep the posting check consistent with the plan description.
    if (plan.maxAdsPerMonth <= 0) return true;
    return currentAdsCount < plan.maxAdsPerMonth;
  }

  bool isVideoValid(int durationSeconds, SubscriptionPlan plan) {
    return durationSeconds <= plan.maxVideoDuration;
  }

  double calculateDiscountedPrice(double originalPrice, int months) {
    double monthlyTotal = originalPrice * months;
    if (months >= 12) return monthlyTotal * 0.80; // خصم 20%
    if (months >= 6) return monthlyTotal * 0.85; // خصم 15%
    if (months >= 3) return monthlyTotal * 0.90; // خصم 10%
    return monthlyTotal;
  }
}
