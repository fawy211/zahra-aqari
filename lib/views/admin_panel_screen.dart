import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/services/admin_service.dart';
import 'admin/reports_review_screen.dart';
import 'admin/admin_management_screen.dart';
import 'admin/wallet_topup_review_screen.dart';
import 'admin/wallet_payment_methods_screen.dart';
import 'admin/subscription_plans_admin_screen.dart';
import 'admin/organization_verification_admin_screen.dart';
import 'admin/admin_wallet_actions_screen.dart';
import 'admin/admin_business_reports_screen.dart';

class AdminPanelScreen extends StatelessWidget {
  const AdminPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SupabaseClient supabase = Supabase.instance.client;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          "لوحة تحكم المسؤول",
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: const Color(0xFF003366),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            tooltip: 'التقارير الإدارية',
            icon: const Icon(Icons.analytics_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminBusinessReportsScreen())),
          ),
          IconButton(
            tooltip: 'إضافة مكافأة رصيد',
            icon: const Icon(Icons.card_giftcard_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminWalletActionsScreen())),
          ),
          IconButton(
            tooltip: 'طلبات شحن المحافظ',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletTopupReviewScreen())),
          ),
          IconButton(
            tooltip: 'إدارة بيانات الدفع',
            icon: const Icon(Icons.payment_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletPaymentMethodsScreen())),
          ),
          IconButton(
            tooltip: 'توثيق المكاتب والشركات',
            icon: const Icon(Icons.verified_user_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const OrganizationVerificationAdminScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'مراجعة البلاغات',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ReportsReviewScreen(),
                ),
              );
            },
          ),
          FutureBuilder<bool>(
            future: AdminService().isSuperAdmin(),
            builder: (context, snapshot) {
              if (snapshot.data != true) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'إدارة الباقات والأسعار',
                icon: const Icon(Icons.sell_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionPlansAdminScreen())),
              );
            },
          ),
          FutureBuilder<bool>(
            future: AdminService().isSuperAdmin(),
            builder: (context, snapshot) {
              if (snapshot.data != true) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'إدارة المشرفين',
                icon: const Icon(Icons.manage_accounts_outlined),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AdminManagementScreen(),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: supabase
            .from('properties')
            .stream(primaryKey: ['id'])
            .eq('status', 'pending'),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF003366)),
            );
          }
          if (snapshot.hasError) {
            debugPrint('تعذر تحميل طلبات التوثيق في لوحة المسؤول: ${snapshot.error}');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "تعذر تحميل طلبات التوثيق حالياً. حاول مرة أخرى لاحقاً.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_outlined,
                      size: 64, color: Colors.green.shade400),
                  const SizedBox(height: 12),
                  const Text(
                    "لا توجد طلبات توثيق معلقة حالياً",
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          final docs = snapshot.data!;

          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final String docId = doc['id']?.toString() ?? '';
              return PropertyApprovalTile(docId: docId, data: doc);
            },
          );
        },
      ),
    );
  }
}

// تصميم كارت مراجعة العقار بشكل احترافي ومرتب
class PropertyApprovalTile extends StatelessWidget {
  final String docId;
  final Map<String, dynamic> data;

  const PropertyApprovalTile({
    super.key,
    required this.docId,
    required this.data,
  });

  Future<void> _updateStatus(
      BuildContext context, String status, String statusName) async {
    try {
      final adminService = AdminService();
      if (!await adminService.isSuperAdmin()) {
        throw Exception('غير مصرح لك بمراجعة الإعلانات.');
      }

      final SupabaseClient supabase = Supabase.instance.client;
      final updateData = <String, dynamic>{'status': status};
      if (status == 'verified') {
        updateData['expires_at'] = DateTime.now()
            .toUtc()
            .add(const Duration(days: 90))
            .toIso8601String();
      }

      final updated = await supabase
          .from('properties')
          .update(updateData)
          .eq('id', docId)
          .eq('status', 'pending')
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw Exception('لم يتم تحديث الإعلان؛ ربما تمت مراجعته بالفعل.');
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم $statusName العقار بنجاح'),
            backgroundColor: status == 'verified' ? Colors.green : Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e, stackTrace) {
      debugPrint('تعذر تحديث حالة الإعلان من لوحة المسؤول: $e');
      debugPrintStack(stackTrace: stackTrace);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تحديث حالة الإعلان حالياً. حاول مرة أخرى.'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final String title = data['title'] ?? "بدون عنوان";
    final String price = data['price']?.toString() ?? '0';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            // أيقونة تعبيرية للعقار المعلق
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                color: const Color(0xFF003366).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.home_work_outlined,
                  color: Color(0xFF003366), size: 22),
            ),
            const SizedBox(width: 12),
            // تفاصيل العقار
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Color(0xFF003366),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "السعر: $price ج.م",
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // أزرار اتخاذ القرار (قبول / رفض)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    icon:
                        const Icon(Icons.check, color: Colors.green, size: 20),
                    tooltip: "قبول وتوثيق",
                    onPressed: () =>
                        _updateStatus(context, 'verified', 'توثيق وقبول'),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    icon: const Icon(Icons.close, color: Colors.red, size: 20),
                    tooltip: "رفض الإعلان",
                    onPressed: () => _updateStatus(context, 'rejected', 'رفض'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
