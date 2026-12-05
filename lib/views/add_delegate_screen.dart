import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AddDelegateScreen extends StatefulWidget {
  final String companyId;

  const AddDelegateScreen({super.key, required this.companyId});

  @override
  State<AddDelegateScreen> createState() => _AddDelegateScreenState();
}

class _AddDelegateScreenState extends State<AddDelegateScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final TextEditingController emailController = TextEditingController();

  bool canAddProperties = false;
  bool canReplyToMessages = false;
  bool _isLoading = false;
  late Future<List<Map<String, dynamic>>> _invitationsFuture;
  late Future<List<Map<String, dynamic>>> _membersFuture;

  @override
  void initState() {
    super.initState();
    _invitationsFuture = _loadInvitations();
    _membersFuture = _loadMembers();
  }

  Future<String?> _getWorkspaceId() async {
    final workspace = await _supabase
        .from('workspaces')
        .select('id')
        .eq('company_id', widget.companyId)
        .eq('workspace_type', 'company')
        .maybeSingle();
    return workspace?['id']?.toString();
  }

  Future<List<Map<String, dynamic>>> _loadMembers() async {
    final workspaceId = await _getWorkspaceId();
    if (workspaceId == null) return [];

    final rows = await _supabase
        .from('workspace_members')
        .select('user_id, role, status, permissions, created_at')
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: true);

    final members = List<Map<String, dynamic>>.from(rows);
    final userIds = members
        .map((member) => member['user_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (userIds.isEmpty) return members;

    final profiles = await _supabase
        .from('profiles_public')
        .select('id, name, avatar_path')
        .inFilter('id', userIds);
    final profilesById = {
      for (final profile in profiles)
        profile['id'].toString(): profile,
    };

    return members.map((member) {
      final profile = profilesById[member['user_id']?.toString()];
      return {
        ...member,
        'display_name': profile?['name'],
        'avatar_path': profile?['avatar_path'],
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _loadInvitations() async {
    final workspace = await _supabase
        .from('workspaces')
        .select('id')
        .eq('company_id', widget.companyId)
        .eq('workspace_type', 'company')
        .maybeSingle();

    if (workspace == null) return [];

    final rows = await _supabase
        .from('workspace_invites')
        .select('id, email, role, status, expires_at, created_at')
        .eq('workspace_id', workspace['id'])
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(rows);
  }

  void _refreshInvitations() {
    setState(() {
      _invitationsFuture = _loadInvitations();
      _membersFuture = _loadMembers();
    });
  }

  @override
  void dispose() {
    emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          "دعوة مندوب جديد",
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: const Color(0xFF003366),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              "أدخل البريد الإلكتروني المرتبط بحساب المندوب. سيتم إنشاء دعوة داخل النظام، لكن لن يُرسل بريد إلكتروني تلقائياً حالياً، ولن تُمنح الصلاحيات قبل قبول الدعوة من حساب المندوب.",
              style: TextStyle(color: Colors.black54, height: 1.5),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    "الدعوات السابقة",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF003366),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _refreshInvitations,
                  tooltip: "تحديث الدعوات",
                  icon: const Icon(Icons.refresh, color: Color(0xFF003366)),
                ),
              ],
            ),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _invitationsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      "تعذر تحميل الدعوات السابقة. يمكنك إعادة المحاولة من زر التحديث.",
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  );
                }
                final invitations = snapshot.data ?? [];
                if (invitations.isEmpty) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: const Text(
                      "لا توجد دعوات سابقة لهذه الشركة.",
                      style: TextStyle(color: Colors.black54),
                    ),
                  );
                }
                return Column(
                  children: invitations.map((invite) {
                    final status = invite['status']?.toString() ?? 'unknown';
                    final expiresAt = DateTime.tryParse(
                      invite['expires_at']?.toString() ?? '',
                    );
                    final isExpired = status == 'pending' &&
                        expiresAt != null &&
                        !expiresAt.isAfter(DateTime.now().toUtc());
                    final statusLabel = isExpired
                        ? 'منتهية'
                        : status == 'pending'
                            ? 'في انتظار القبول'
                            : status == 'accepted'
                                ? 'تم القبول'
                                : status == 'expired'
                                    ? 'منتهية'
                                    : status == 'revoked'
                                        ? 'ملغاة'
                                        : status;
                    final statusColor = status == 'accepted'
                        ? Colors.green
                        : status == 'pending' && !isExpired
                            ? Colors.orange
                            : Colors.grey;
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.mail_outline,
                              color: Color(0xFF003366)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  invite['email']?.toString() ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  statusLabel,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    "أعضاء فريق الشركة",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF003366),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _refreshInvitations,
                  tooltip: "تحديث الفريق",
                  icon: const Icon(Icons.groups_outlined,
                      color: Color(0xFF003366)),
                ),
              ],
            ),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _membersFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return const Text(
                    "تعذر تحميل أعضاء الفريق حالياً.",
                    style: TextStyle(color: Colors.redAccent),
                  );
                }
                final members = snapshot.data ?? [];
                if (members.isEmpty) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: const Text(
                      "لا يوجد أعضاء مسجلون في مساحة عمل الشركة حتى الآن.",
                      style: TextStyle(color: Colors.black54),
                    ),
                  );
                }
                return Column(
                  children: members.map((member) {
                    final userId = member['user_id']?.toString() ?? '';
                    final role = member['role']?.toString() ?? 'member';
                    final status = member['status']?.toString() ?? 'unknown';
                    final roleLabel = role == 'owner'
                        ? 'مالك الشركة'
                        : role == 'broker'
                            ? 'مندوب'
                            : role;
                    final statusLabel = status == 'active'
                        ? 'نشط'
                        : status == 'pending'
                            ? 'في انتظار التفعيل'
                            : status;
                    final rawPermissions = member['permissions'];
                    final permissions = rawPermissions is Map
                        ? Map<String, dynamic>.from(rawPermissions)
                        : <String, dynamic>{};
                    final displayName =
                        member['display_name']?.toString().trim() ?? '';
                    final avatarPath =
                        member['avatar_path']?.toString().trim() ?? '';
                    // avatar_path may be a private Storage object path, not a
                    // directly accessible URL. Only pass absolute URLs to
                    // NetworkImage; private paths fall back to the default icon.
                    final avatarUrl = avatarPath.startsWith('https://') ||
                            avatarPath.startsWith('http://')
                        ? avatarPath
                        : null;
                    final canAdd = permissions['can_add_properties'] == true;
                    final canReply =
                        permissions['can_reply_to_messages'] == true;
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    const Color(0xFF003366).withOpacity(0.08),
                                backgroundImage: avatarUrl != null
                                    ? NetworkImage(avatarUrl)
                                    : null,
                                child: avatarUrl == null
                                    ? const Icon(Icons.person_outline,
                                        size: 18, color: Color(0xFF003366))
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  displayName.isNotEmpty
                                      ? displayName
                                      : roleLabel,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: status == 'active'
                                      ? Colors.green
                                      : Colors.orange,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            displayName.isNotEmpty
                                ? roleLabel
                                : 'عضو بالفريق',
                            style: const TextStyle(
                                fontSize: 11, color: Colors.black45),
                          ),
                          if (role != 'owner') ...[
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Text(
                                  canAdd ? "إضافة العقارات: مسموح" : "إضافة العقارات: غير مسموح",
                                  style: const TextStyle(fontSize: 11),
                                ),
                                Text(
                                  canReply ? "الرسائل: مسموح" : "الرسائل: غير مسموح",
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              "إنشاء دعوة جديدة",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF003366),
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: "البريد الإلكتروني",
                prefixIcon:
                    const Icon(Icons.email_outlined, color: Color(0xFF003366)),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                        .hasMatch(email)
                    ? null
                    : "يرجى إدخال بريد إلكتروني صحيح";
              },
            ),
            const SizedBox(height: 24),
            const Text(
              "الصلاحيات المطلوبة",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF003366),
              ),
            ),
            const SizedBox(height: 12),
            _permissionTile(
              title: "إضافة عقارات",
              subtitle: "السماح للمندوب بإضافة عقارات باسم الشركة",
              icon: Icons.home_work_outlined,
              value: canAddProperties,
              onChanged: (value) =>
                  setState(() => canAddProperties = value),
            ),
            const SizedBox(height: 12),
            _permissionTile(
              title: "الرد على الرسائل",
              subtitle: "السماح للمندوب بالرد على استفسارات العملاء",
              icon: Icons.chat_bubble_outline,
              value: canReplyToMessages,
              onChanged: (value) =>
                  setState(() => canReplyToMessages = value),
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003366),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                onPressed: _isLoading ? null : _sendInvitation,
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Text(
                        "إنشاء الدعوة",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permissionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SwitchListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        secondary: Icon(icon, color: const Color(0xFF003366)),
        activeColor: const Color(0xFF003366),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Future<void> _sendInvitation() async {
    if (!_formKey.currentState!.validate()) return;

    final user = _supabase.auth.currentUser;
    if (user == null) {
      _showMessage("يرجى تسجيل الدخول أولاً", isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // لا نعتمد على companyId المرسل من الواجهة وحده:
      // قاعدة البيانات تتحقق أيضاً من أن المستخدم مدير مساحة العمل.
      final workspace = await _supabase
          .from('workspaces')
          .select('id')
          .eq('company_id', widget.companyId)
          .eq('workspace_type', 'company')
          .maybeSingle();

      if (workspace == null) {
        throw Exception("لم يتم العثور على مساحة عمل الشركة");
      }

      final email = emailController.text.trim().toLowerCase();
      if (user.email != null && user.email!.trim().toLowerCase() == email) {
        throw Exception("لا يمكنك دعوة بريدك الإلكتروني كعضو في فريقك");
      }
      final expiresAt =
          DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String();

      await _supabase.from('workspace_invites').insert({
        'workspace_id': workspace['id'],
        'email': email,
        'role': 'broker',
        'permissions': {
          'can_add_properties': canAddProperties,
          'can_reply_to_messages': canReplyToMessages,
        },
        'invited_by': user.id,
        'status': 'pending',
        'expires_at': expiresAt,
      });

      if (!mounted) return;
      _refreshInvitations();
      _showMessage(
        "تم إنشاء الدعوة داخل النظام. لم يتم إرسال بريد إلكتروني تلقائياً، ويجب استكمال قبولها من حساب المندوب.",
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        _showMessage(
          "تعذر إنشاء الدعوة حالياً. تأكد من البريد والصلاحيات وحاول مرة أخرى.",
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
