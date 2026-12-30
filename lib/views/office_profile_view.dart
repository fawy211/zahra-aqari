import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:aqari_app/widgets/login_required_view.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/Office_Model.dart';
import '../services/Office_Service.dart';

class OfficeProfileView extends StatefulWidget {
  final String officeId;

  const OfficeProfileView({super.key, required this.officeId});

  @override
  State<OfficeProfileView> createState() => _OfficeProfileViewState();
}

class _OfficeProfileViewState extends State<OfficeProfileView> {
  late Future<OfficeModel?> _officeFuture;

  @override
  void initState() {
    super.initState();
    _officeFuture = OfficeService().getOfficeById(widget.officeId);
  }

  Future<void> _callOffice(String phone) async {
    if (phone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رقم الهاتف غير متوفر لهذا المكتب')),
      );
      return;
    }

    try {
      final launched = await launchUrl(
        Uri(scheme: 'tel', path: phone.trim()),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح تطبيق الاتصال')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إجراء المكالمة على هذا الجهاز')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (Supabase.instance.client.auth.currentUser == null) {
      return const LoginRequiredView(
        message: 'سجّل الدخول لعرض ملف المكتب وبيانات التواصل.',
      );
    }
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('ملف المكتب',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: FutureBuilder<OfficeModel?>(
        future: _officeFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF003366)),
            );
          }
          if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.store_outlined, size: 56, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('تعذر تحميل بيانات المكتب حالياً',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => setState(() {
                        _officeFuture = OfficeService().getOfficeById(widget.officeId);
                      }),
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }

          final office = snapshot.data!;
          final rawLogo = office.logo?.trim() ?? '';
          final logoUrl = rawLogo.startsWith('https://') || rawLogo.startsWith('http://')
              ? rawLogo
              : '';

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: const Color(0xFF003366).withOpacity(0.08),
                        backgroundImage: logoUrl.isNotEmpty ? NetworkImage(logoUrl) : null,
                        child: logoUrl.isEmpty
                            ? const Icon(Icons.business_rounded,
                                size: 42, color: Color(0xFF003366))
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        office.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF003366),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('مكتب عقاري',
                          style: TextStyle(color: Colors.grey, fontSize: 14)),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => _callOffice(office.phone),
                          icon: const Icon(Icons.phone),
                          label: const Text('اتصل بالمكتب'),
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
              const SizedBox(height: 18),
              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    _InfoRow(
                      icon: Icons.location_on_outlined,
                      title: 'العنوان',
                      value: office.address?.trim().isNotEmpty == true
                          ? office.address!
                          : 'غير محدد',
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    _InfoRow(
                      icon: Icons.phone_outlined,
                      title: 'رقم الهاتف',
                      value: office.phone.trim().isNotEmpty ? office.phone : 'غير متوفر',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'تُعرض هنا بيانات المكتب المنشورة للعامة فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _InfoRow({required this.icon, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF003366)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
