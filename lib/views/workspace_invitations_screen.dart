import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class WorkspaceInvitationsScreen extends StatefulWidget {
  const WorkspaceInvitationsScreen({super.key});
  @override
  State<WorkspaceInvitationsScreen> createState() => _WorkspaceInvitationsScreenState();
}

class _WorkspaceInvitationsScreenState extends State<WorkspaceInvitationsScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _invitationsFuture;
  String? _acceptingInviteId;

  @override
  void initState() { super.initState(); _invitationsFuture = _loadInvitations(); }

  Future<List<Map<String, dynamic>>> _loadInvitations() async {
    final user = _supabase.auth.currentUser;
    final email = user?.email?.trim().toLowerCase() ?? '';
    if (user == null || email.isEmpty) return [];
    final rows = await _supabase.from('workspace_invites')
      .select('id, email, role, status, expires_at, created_at')
      .ilike('email', email)
      .eq('status', 'pending')
      .gt('expires_at', DateTime.now().toUtc().toIso8601String())
      .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _refresh() { setState(() => _invitationsFuture = _loadInvitations()); }

  Future<void> _accept(Map<String, dynamic> invitation) async {
    final id = invitation['id']?.toString() ?? '';
    if (id.isEmpty || _acceptingInviteId != null) return;
    setState(() => _acceptingInviteId = id);
    try {
      await _supabase.rpc('accept_workspace_invite', params: {'p_invite_id': id});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تم قبول الدعوة والانضمام إلى فريق العمل بنجاح.'),
        backgroundColor: Colors.green));
      _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.message.toLowerCase();
      final friendly = message.contains('already a member')
        ? 'أنت عضو بالفعل في مساحة العمل هذه.'
        : (message.contains('expired') || message.contains('not found') || message.contains('another account'))
          ? 'الدعوة غير متاحة أو انتهت صلاحيتها أو لا تخص هذا الحساب.'
          : 'تعذر قبول الدعوة. تأكد من تسجيل الدخول بالبريد المدعو وحاول مرة أخرى.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendly), backgroundColor: Colors.red));
      _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('حدث خطأ أثناء قبول الدعوة. حاول مرة أخرى.'),
        backgroundColor: Colors.red));
    } finally { if (mounted) setState(() => _acceptingInviteId = null); }
  }

  String _expiry(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'تاريخ الانتهاء غير متاح';
    return 'تنتهي في ${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (_supabase.auth.currentUser == null) return Scaffold(
      appBar: AppBar(title: const Text('دعوات فرق العمل')),
      body: const Center(child: Text('يرجى تسجيل الدخول لعرض الدعوات.')));
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(title: const Text('دعوات فرق العمل',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF003366),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [IconButton(onPressed: _refresh, tooltip: 'تحديث',
          icon: const Icon(Icons.refresh, color: Colors.white))]),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _invitationsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              const Text('تعذر تحميل الدعوات حالياً.'),
              TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'))]));
          final invitations = snapshot.data ?? [];
          if (invitations.isEmpty) return Center(child: Padding(
            padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min,
              children: [Icon(Icons.mark_email_read_outlined, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 14),
                const Text('لا توجد دعوات معلّقة على بريد حسابك.', textAlign: TextAlign.center)])));
          return ListView.separated(padding: const EdgeInsets.all(16),
            itemCount: invitations.length, separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final invite = invitations[index];
              final id = invite['id']?.toString() ?? '';
              final busy = _acceptingInviteId == id;
              return Card(elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: Colors.grey.shade200)),
                child: Padding(padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Row(children: [Icon(Icons.business_outlined, color: Color(0xFF003366)),
                      SizedBox(width: 8), Text('دعوة للانضمام إلى مساحة عمل',
                        style: TextStyle(fontWeight: FontWeight.bold))]),
                    const SizedBox(height: 10),
                    Text('البريد: ${invite['email'] ?? ''}'),
                    Text('الدور: ${invite['role'] ?? 'عضو فريق'}'),
                    const SizedBox(height: 4),
                    Text(_expiry(invite['expires_at']), style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                    const SizedBox(height: 14),
                    SizedBox(width: double.infinity, child: ElevatedButton.icon(
                      onPressed: _acceptingInviteId == null ? () => _accept(invite) : null,
                      icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_circle_outline),
                      label: Text(busy ? 'جارٍ قبول الدعوة...' : 'قبول الدعوة'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF003366),
                        foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12))))
                  ])));
            });
        }));
  }
}