import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class OrganizationVerificationAdminScreen extends StatefulWidget {
  const OrganizationVerificationAdminScreen({super.key});

  @override
  State<OrganizationVerificationAdminScreen> createState() =>
      _OrganizationVerificationAdminScreenState();
}

class _OrganizationVerificationAdminScreenState
    extends State<OrganizationVerificationAdminScreen> {
  String _status = 'pending';
  bool _loading = true;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() => _loading = true);
    try {
      final result = await Supabase.instance.client.rpc(
        'organization_verification_admin_list',
        params: {'p_status': _status},
      );
      _requests = List<Map<String, dynamic>>.from(result as List);
    } catch (e) {
      _showMessage('تعذر تحميل طلبات التوثيق. تأكد من تطبيق تحديث قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDocument(String path) async {
    try {
      final url = await Supabase.instance.client.storage
          .from('organization-verification-documents')
          .createSignedUrl(path, 300);
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) _showMessage('تعذر فتح المستند على هذا الجهاز');
    } catch (_) {
      _showMessage('تعذر إنشاء رابط آمن للمستند');
    }
  }

  Future<void> _review(Map<String, dynamic> request, String decision) async {
    final noteController = TextEditingController();
    final note = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'approved' ? 'اعتماد التوثيق' : 'رفض التوثيق'),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'ملاحظة للمراجعة (اختياري)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, noteController.text),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    noteController.dispose();
    if (note == null) return;

    try {
      await Supabase.instance.client.rpc(
        'organization_verification_review',
        params: {
          'p_request_id': request['id'],
          'p_decision': decision,
          'p_review_note': note,
        },
      );
      _showMessage(decision == 'approved'
          ? 'تم اعتماد الجهة ومنحها شارة زهرة'
          : 'تم رفض طلب التوثيق');
      await _loadRequests();
    } catch (_) {
      _showMessage('تعذر حفظ قرار المراجعة');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: const Text('توثيق المكاتب والشركات'),
        backgroundColor: const Color(0xFF003366),
        foregroundColor: Colors.white,
        actions: [
          IconButton(onPressed: _loadRequests, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              value: _status,
              decoration: const InputDecoration(
                labelText: 'حالة الطلبات',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
              items: const [
                DropdownMenuItem(value: 'pending', child: Text('قيد المراجعة')),
                DropdownMenuItem(value: 'approved', child: Text('معتمدة')),
                DropdownMenuItem(value: 'rejected', child: Text('مرفوضة')),
                DropdownMenuItem(value: 'all', child: Text('الكل')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _status = value);
                _loadRequests();
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _requests.isEmpty
                    ? const Center(child: Text('لا توجد طلبات في هذه الحالة'))
                    : RefreshIndicator(
                        onRefresh: _loadRequests,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _requests.length,
                          itemBuilder: (context, index) => _requestCard(_requests[index]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _requestCard(Map<String, dynamic> request) {
    final isOffice = request['organization_type'] == 'office';
    final documents = request['document_paths'] is List
        ? List<String>.from(request['document_paths'])
        : <String>[];
    final pending = request['status'] == 'pending';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(isOffice ? Icons.apartment : Icons.business, color: const Color(0xFF003366)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    request['organization_name']?.toString() ?? 'جهة بدون اسم',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Chip(label: Text(isOffice ? 'مكتب' : 'شركة')),
              ],
            ),
            const SizedBox(height: 6),
            Text('مقدم الطلب: ${request['applicant_name'] ?? '-'}'),
            Text('البريد: ${request['applicant_email'] ?? '-'}'),
            Text('السجل/الترخيص: ${request['registration_number'] ?? '-'}'),
            Text('الهاتف: ${request['contact_phone'] ?? '-'}'),
            if ((request['business_field'] ?? '').toString().isNotEmpty)
              Text('النشاط: ${request['business_field']}'),
            const SizedBox(height: 10),
            const Text('المستندات المرفقة', style: TextStyle(fontWeight: FontWeight.w600)),
            if (documents.isEmpty)
              const Text('لا توجد مستندات مرفقة')
            else
              ...documents.asMap().entries.map((entry) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined),
                    title: Text('مستند ${entry.key + 1}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => _openDocument(entry.value),
                    ),
                  )),
            if (pending) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _review(request, 'rejected'),
                      icon: const Icon(Icons.close, color: Colors.red),
                      label: const Text('رفض'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: documents.isEmpty ? null : () => _review(request, 'approved'),
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text('اعتماد ومنح الشارة'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF003366),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ] else
              Text('الحالة: ${request['status'] == 'approved' ? 'معتمد' : 'مرفوض'}'),
          ],
        ),
      ),
    );
  }
}
