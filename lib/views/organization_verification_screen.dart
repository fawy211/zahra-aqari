import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OrganizationVerificationScreen extends StatefulWidget {
  final String organizationType;
  final String organizationName;
  final String phone;
  final String email;

  const OrganizationVerificationScreen({
    super.key,
    required this.organizationType,
    this.organizationName = '',
    this.phone = '',
    this.email = '',
  });

  @override
  State<OrganizationVerificationScreen> createState() =>
      _OrganizationVerificationScreenState();
}

class _OrganizationVerificationScreenState
    extends State<OrganizationVerificationScreen> {
  static const _bucket = 'organization-verification-documents';
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _registration = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _field = TextEditingController();
  final _picker = ImagePicker();

  List<XFile> _documents = [];
  String? _requestId;
  bool _loading = true;
  bool _submitting = false;
  bool _alreadySubmitted = false;

  bool get _isOffice => widget.organizationType == 'office';
  String get _typeLabel => _isOffice ? 'المكتب العقاري' : 'الشركة';

  @override
  void initState() {
    super.initState();
    _name.text = widget.organizationName;
    _phone.text = widget.phone;
    _email.text = widget.email;
    _loadPendingRequest();
  }

  @override
  void dispose() {
    _name.dispose();
    _registration.dispose();
    _phone.dispose();
    _email.dispose();
    _field.dispose();
    super.dispose();
  }

  Future<void> _loadPendingRequest() async {
    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('يجب تسجيل الدخول أولاً');
      final row = await supabase
          .from('organization_verification_requests')
          .select('id, document_paths, status, organization_name, registration_number, contact_phone, contact_email, business_field')
          .eq('user_id', userId)
          .eq('status', 'pending')
          .maybeSingle();
      if (row != null) {
        final paths = row['document_paths'];
        final hasDocuments = paths is List && paths.isNotEmpty;
        if (mounted) {
          setState(() {
            _requestId = row['id'].toString();
            _alreadySubmitted = hasDocuments;
            _name.text = row['organization_name']?.toString() ?? _name.text;
            _registration.text = row['registration_number']?.toString() ?? '';
            _phone.text = row['contact_phone']?.toString() ?? _phone.text;
            _email.text = row['contact_email']?.toString() ?? _email.text;
            _field.text = row['business_field']?.toString() ?? '';
          });
        }
      }
    } catch (e) {
      debugPrint('تعذر تحميل حالة طلب التوثيق: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDocuments() async {
    try {
      final picked = await _picker.pickMultiImage(imageQuality: 88);
      if (picked.isEmpty || !mounted) return;
      final combined = [..._documents, ...picked];
      if (combined.length > 5) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يمكن إرفاق خمسة مستندات كحد أقصى')),
        );
      }
      setState(() => _documents = combined.take(5).toList());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر اختيار الصور من الجهاز')),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_alreadySubmitted) return;
    if (!_formKey.currentState!.validate()) return;
    if (_documents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أرفق صورة واحدة على الأقل من مستندات إثبات النشاط')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('يجب تسجيل الدخول أولاً');

      var requestId = _requestId;
      if (requestId == null) {
        requestId = (await supabase.rpc(
          'organization_verification_create_request',
          params: {
            'p_organization_type': widget.organizationType,
            'p_organization_name': _name.text.trim(),
            'p_registration_number': _registration.text.trim(),
            'p_contact_phone': _phone.text.trim(),
            'p_contact_email': _email.text.trim(),
            'p_business_field': _field.text.trim(),
          },
        )).toString();
        _requestId = requestId;
      }

      final paths = <String>[];
      for (var i = 0; i < _documents.length; i++) {
        final file = _documents[i];
        final extension = file.name.split('.').last.toLowerCase();
        final safeExtension = ['jpg', 'jpeg', 'png', 'webp'].contains(extension)
            ? extension
            : 'jpg';
        final path = '${user.id}/$requestId/${DateTime.now().microsecondsSinceEpoch}_$i.$safeExtension';
        final bytes = await file.readAsBytes();
        await supabase.storage.from(_bucket).uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(
                contentType: switch (safeExtension) {
                  'png' => 'image/png',
                  'webp' => 'image/webp',
                  _ => 'image/jpeg',
                },
              ),
            );
        paths.add(path);
      }

      await supabase.rpc(
        'organization_verification_attach_documents',
        params: {
          'p_request_id': requestId,
          'p_document_paths': paths,
        },
      );

      if (!mounted) return;
      setState(() => _alreadySubmitted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إرسال طلب التوثيق والمستندات إلى إدارة زهرة للمراجعة'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر إرسال الطلب بالكامل. يمكنك المحاولة مرة أخرى من نفس الصفحة.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: Text('توثيق $_typeLabel'),
        backgroundColor: const Color(0xFF003366),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _alreadySubmitted
              ? _buildPending()
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF1F8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'التوثيق اختياري للمكاتب والشركات. بعد مراجعة البيانات والمستندات واعتمادها، تمنحك زهرة شارة التوثيق. لن تظهر المستندات للمستخدمين.',
                          style: TextStyle(height: 1.5, color: Color(0xFF183B5B)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _fieldInput(_name, 'اسم $_typeLabel', required: true),
                      _fieldInput(_registration, 'رقم السجل التجاري أو الترخيص', required: true),
                      _fieldInput(_phone, 'رقم هاتف التواصل', required: true, keyboard: TextInputType.phone),
                      _fieldInput(_email, 'البريد الإلكتروني', keyboard: TextInputType.emailAddress),
                      _fieldInput(_field, 'مجال النشاط'),
                      const SizedBox(height: 8),
                      const Text('مستندات إثبات النشاط', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      const Text(
                        'أرفق صورة واضحة للسجل التجاري أو الترخيص والمستندات الداعمة. يمكنك إضافة حتى 5 صور.',
                        style: TextStyle(color: Colors.black54, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _submitting ? null : _pickDocuments,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text('إضافة مستندات (${_documents.length}/5)'),
                      ),
                      if (_documents.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ..._documents.asMap().entries.map((entry) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.image_outlined),
                              title: Text(entry.value.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: IconButton(
                                icon: const Icon(Icons.close, color: Colors.red),
                                onPressed: _submitting
                                    ? null
                                    : () => setState(() => _documents.removeAt(entry.key)),
                              ),
                            )),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _submitting ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF003366),
                            foregroundColor: Colors.white,
                          ),
                          child: _submitting
                              ? const CircularProgressIndicator(color: Colors.white)
                              : const Text('إرسال طلب التوثيق'),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildPending() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.hourglass_top_rounded, color: Color(0xFFC5A059), size: 58),
            SizedBox(height: 14),
            Text('طلب التوثيق قيد المراجعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text(
              'تم استلام مستنداتك. ستظهر شارة «موثّق من زهرة» بعد اعتماد الطلب من الإدارة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldInput(
    TextEditingController controller,
    String label, {
    bool required = false,
    TextInputType keyboard = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return 'هذا الحقل مطلوب';
          }
          return null;
        },
      ),
    );
  }
}
