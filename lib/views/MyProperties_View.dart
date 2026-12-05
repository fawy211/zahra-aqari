import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'Edit_Property_Screen.dart';
import '../services/property_service.dart';
import '../models/property_models.dart';

class MyPropertiesView extends StatefulWidget {
  const MyPropertiesView({super.key});

  @override
  State<MyPropertiesView> createState() => _MyPropertiesViewState();
}

class _MyPropertiesViewState extends State<MyPropertiesView> {
  final PropertyService _propertyService = PropertyService();
  final SupabaseClient _supabase = Supabase.instance.client;
  late String currentUserId;
  late final StreamSubscription<AuthState> _authSubscription;
  final Set<String> _deletingPropertyIds = <String>{};
  late Stream<List<Map<String, dynamic>>> _propertiesStream;

  Stream<List<Map<String, dynamic>>> _createPropertiesStream(String userId) {
    return _supabase
        .from('properties')
        .stream(primaryKey: ['id'])
        .eq('owner_id', userId);
  }

  void _reloadProperties() {
    if (currentUserId.isEmpty) return;
    setState(() => _propertiesStream = _createPropertiesStream(currentUserId));
  }

  @override
  void initState() {
    super.initState();
    currentUserId = _supabase.auth.currentUser?.id ?? '';
    _propertiesStream = _createPropertiesStream(currentUserId);
    _authSubscription = _supabase.auth.onAuthStateChange.listen((authState) {
      final nextUserId =
          authState.session?.user.id ?? _supabase.auth.currentUser?.id ?? '';
      if (!mounted || nextUserId == currentUserId) return;
      setState(() {
        currentUserId = nextUserId;
        _propertiesStream = _createPropertiesStream(nextUserId);
      });
    });
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (currentUserId.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("إعلاناتي", style: TextStyle(color: Colors.white)),
          backgroundColor: const Color(0xFF003366),
          centerTitle: true,
        ),
        body: const Center(
          child: Text("يرجى تسجيل الدخول لعرض إعلاناتك"),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          "إعلاناتي",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      // استخدام StreamBuilder للاستماع الفوري للتغيرات في جدول properties عبر Supabase
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _propertiesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF003366),
              ),
            );
          }

          if (snapshot.hasError) {
            debugPrint("تعذر تحميل إعلانات المستخدم: ${snapshot.error}");
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "تعذر تحميل إعلاناتك حالياً. تحقق من الاتصال وحاول مرة أخرى.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _reloadProperties,
                      icon: const Icon(Icons.refresh),
                      label: const Text("إعادة المحاولة"),
                    ),
                  ],
                ),
              ),
            );
          }

          final docs = snapshot.data ?? [];

          if (docs.isEmpty) {
            return const Center(
              child: Text(
                "ليس لديك أي إعلانات مضافة حتى الآن",
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index];

              final property = PropertyModel.fromMap(
                data,
                id: data['id']?.toString(),
              );
              final status = data['status']?.toString() ?? 'pending';
              final statusLabel = switch (status) {
                'verified' => 'منشور',
                'pending' => 'قيد المراجعة',
                'rejected' => 'مرفوض',
                'expired' => 'منتهي',
                _ => 'غير محدد',
              };
              final statusColor = switch (status) {
                'verified' => Colors.green,
                'pending' => Colors.orange,
                'rejected' => Colors.red,
                'expired' => Colors.grey,
                _ => Colors.blueGrey,
              };

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
                color: Colors.white,
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),
                  title: Text(
                    property.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFF003366),
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "السعر: ${property.price} جنيه",
                          style: const TextStyle(
                            color: Colors.grey,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // زر التعديل
                      IconButton(
                        icon:
                            const Icon(Icons.edit_rounded, color: Colors.blue),
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  EditPropertyScreen(property: property),
                            ),
                          );
                          if (mounted) _reloadProperties();
                        },
                      ),
                      // زر الحذف
                      IconButton(
                        icon: _deletingPropertyIds.contains(property.id)
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.red,
                                ),
                              )
                            : const Icon(Icons.delete_rounded, color: Colors.red),
                        onPressed: _deletingPropertyIds.contains(property.id)
                            ? null
                            : () async {
                                final propertyId = property.id;
                                if (propertyId == null ||
                                    _deletingPropertyIds.contains(propertyId)) {
                                  return;
                                }

                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16)),
                                    title: const Text("حذف الإعلان"),
                                    content: const Text(
                                        "هل أنت متأكد من رغبتك في حذف هذا الإعلان؟"),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text("إلغاء",
                                            style: TextStyle(color: Colors.grey)),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text(
                                          "حذف",
                                          style: TextStyle(
                                              color: Colors.red,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirm != true || !mounted) return;

                                setState(() =>
                                    _deletingPropertyIds.add(propertyId));
                                try {
                                  await _propertyService.deleteProperty(propertyId);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content:
                                            const Text("تم حذف الإعلان بنجاح"),
                                        backgroundColor: Colors.green,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10)),
                                      ),
                                    );
                                  }
                                } catch (e, stackTrace) {
                                  debugPrint("تعذر حذف الإعلان: $e");
                                  debugPrintStack(stackTrace: stackTrace);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          "تعذر حذف الإعلان حالياً. حاول مرة أخرى.",
                                        ),
                                        backgroundColor: Colors.red,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() =>
                                        _deletingPropertyIds.remove(propertyId));
                                  }
                                }
                              },
                      ),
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
