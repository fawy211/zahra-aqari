import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final db = Supabase.instance.client;
  bool loading = true;
  String? error;
  Map<String, dynamic>? wallet;
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> requests = [];
  List<Map<String, dynamic>> paymentMethods = [];

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final id = db.auth.currentUser!.id;
      final w = await db.from('wallets').select().eq('user_id', id).maybeSingle();
      final t = await db.from('wallet_transactions').select().eq('user_id', id).order('created_at', ascending: false).limit(50);
      final r = await db.from('wallet_topup_requests').select().eq('user_id', id).order('created_at', ascending: false).limit(30);
      final pm = await db.rpc('wallet_list_payment_methods');
      if (mounted) setState(() { wallet = w; transactions = List<Map<String,dynamic>>.from(t); requests = List<Map<String,dynamic>>.from(r); paymentMethods = List<Map<String,dynamic>>.from(pm as List); });
    } catch (e) { if (mounted) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> requestTopup() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final availableMethods = paymentMethods.where((m) => m['enabled'] == true).toList();
    if (availableMethods.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'لا توجد وسيلة دفع متاحة حالياً. يرجى المحاولة لاحقاً.' : 'No payment method is currently available. Please try again later.')));
      return;
    }
    final amount = TextEditingController();
    final reference = TextEditingController();
    XFile? receipt;
    String selectedMethodId = availableMethods.first['id'].toString();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: Text(isArabic ? 'طلب شحن الرصيد' : 'Request a top-up'),
      content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: isArabic ? 'المبلغ بالجنيه المصري' : 'Amount in EGP'), validator: (v) { final n = num.tryParse(v ?? ''); return n == null || n < 10 || n > 50000 ? (isArabic ? 'المبلغ من 10 إلى 50,000 جنيه' : 'Amount must be between EGP 10 and 50,000') : null; }),
        DropdownButtonFormField<String>(
          value: selectedMethodId,
          decoration: InputDecoration(labelText: isArabic ? 'وسيلة الدفع' : 'Payment method'),
          items: availableMethods.map((m) => DropdownMenuItem<String>(value: m['id'].toString(), child: Text(m['display_name'].toString()))).toList(),
          onChanged: (v) => refresh(() => selectedMethodId = v ?? selectedMethodId),
        ),
        Builder(builder: (_) {
          final selected = availableMethods.firstWhere((m) => m['id'].toString() == selectedMethodId);
          return Card(
            child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(selected['display_name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
              if ((selected['account_name'] ?? '').toString().isNotEmpty) Text(isArabic ? 'اسم صاحب الحساب: ${selected['account_name']}' : 'Account holder: ${selected['account_name']}'),
              SelectableText(selected['account_number'].toString()),
              if ((selected['instructions'] ?? '').toString().isNotEmpty) Text(selected['instructions'].toString()),
            ])),
          );
        }),
        TextField(controller: reference, decoration: InputDecoration(labelText: isArabic ? 'مرجع التحويل (اختياري)' : 'Transfer reference (optional)')),
        OutlinedButton.icon(onPressed: () async { final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82); if (picked != null) refresh(() => receipt = picked); }, icon: const Icon(Icons.attach_file), label: Text(receipt == null ? (isArabic ? 'اختيار صورة إيصال الدفع' : 'Choose payment receipt') : (isArabic ? 'تم اختيار: ' : 'Selected: ') + receipt!.name)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: Text(isArabic ? 'إرسال' : 'Submit'))],
    )));
    if (ok == true) {
      try {
        final requestId = await db.rpc('wallet_create_topup_request', params: {'p_amount': num.parse(amount.text), 'p_payment_method': availableMethods.firstWhere((m) => m['id'].toString() == selectedMethodId)['method'], 'p_sender_reference': reference.text.trim().isEmpty ? null : reference.text.trim(), 'p_receipt_path': null});
        if (receipt != null) {
          final uid = db.auth.currentUser!.id;
          final ext = receipt!.name.contains('.') ? receipt!.name.split('.').last.toLowerCase() : 'jpg';
          final safeExt = ['jpg','jpeg','png','webp','pdf'].contains(ext) ? ext : 'jpg';
          final path = '$uid/$requestId/receipt.$safeExt';
          final mime = safeExt == 'pdf' ? 'application/pdf' : safeExt == 'png' ? 'image/png' : safeExt == 'webp' ? 'image/webp' : 'image/jpeg';
          await db.storage.from('wallet-receipts').uploadBinary(path, await receipt!.readAsBytes(), fileOptions: FileOptions(contentType: mime, upsert: false));
          await db.rpc('wallet_attach_topup_receipt', params: {'p_request_id': requestId, 'p_receipt_path': path});
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(receipt == null
            ? (isArabic ? 'تم إرسال طلب الشحن للمراجعة' : 'Top-up request submitted for review')
            : (isArabic ? 'تم إرسال الطلب وإرفاق الإيصال' : 'Request submitted with receipt'))));
        await load();
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((isArabic ? 'تعذر إرسال الطلب: ' : 'Could not submit request: ') + e.toString()))); }
    }
    amount.dispose(); reference.dispose();
  }


  Future<void> transferBalance() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final email = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isArabic ? 'تحويل رصيد لمستخدم' : 'Transfer wallet balance'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(labelText: isArabic ? 'بريد المستلم الإلكتروني' : 'Recipient email'),
                validator: (v) => v == null || !v.contains('@')
                    ? (isArabic ? 'أدخل بريداً إلكترونياً صحيحاً' : 'Enter a valid email')
                    : null,
              ),
              TextFormField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: isArabic ? 'المبلغ بالجنيه' : 'Amount in EGP'),
                validator: (v) {
                  final n = num.tryParse(v ?? '');
                  return n == null || n <= 0 || n > 50000
                      ? (isArabic ? 'المبلغ يجب أن يكون أكبر من صفر وحتى 50,000 جنيه' : 'Amount must be above zero and at most EGP 50,000')
                      : null;
                },
              ),
              TextFormField(
                controller: note,
                maxLength: 250,
                decoration: InputDecoration(labelText: isArabic ? 'ملاحظة (اختياري)' : 'Note (optional)'),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')),
          FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(ctx, true); },
            child: Text(isArabic ? 'تأكيد التحويل' : 'Confirm transfer')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await db.rpc('wallet_transfer_to_user', params: {
          'p_recipient_email': email.text.trim(),
          'p_amount': num.parse(amount.text),
          'p_idempotency_key': 'xfer-\${DateTime.now().microsecondsSinceEpoch}',
          'p_note': note.text.trim().isEmpty ? null : note.text.trim(),
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(isArabic ? 'تم تحويل الرصيد بنجاح' : 'Balance transferred successfully'),
        ));
        await load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text((isArabic ? 'تعذر التحويل: ' : 'Transfer failed: ') + e.toString()),
        ));
      }
    }
    email.dispose(); amount.dispose(); note.dispose();
  }

  String status(dynamic s) => s == 'pending' ? (Localizations.localeOf(context).languageCode == 'ar' ? 'قيد المراجعة' : 'Pending review') : s == 'approved' ? (Localizations.localeOf(context).languageCode == 'ar' ? 'تم الاعتماد' : 'Approved') : s == 'rejected' ? (Localizations.localeOf(context).languageCode == 'ar' ? 'مرفوض' : 'Rejected') : (s?.toString() ?? '-');
  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    return Scaffold(
    appBar: AppBar(title: Text(isArabic ? 'محفظة زهرة' : 'Zahra Wallet'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null ? Center(child: Text((isArabic ? 'تعذر تحميل المحفظة: ' : 'Could not load wallet: ') + error!)) : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(16), children: [
      Card(color: theme.colorScheme.primary, child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(isArabic ? 'رصيدك المتاح داخل زهرة فقط' : 'Your available balance inside Zahra only', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 8),
        Text((wallet?['balance'] ?? 0).toString() + ' ج.م', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: requestTopup, icon: const Icon(Icons.add_card), label: Text(isArabic ? 'طلب شحن الرصيد' : 'Request top-up'), style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF003366))),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: transferBalance, icon: const Icon(Icons.swap_horiz), label: Text(isArabic ? 'تحويل رصيد لمستخدم آخر' : 'Transfer to another user'), style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70))),
      ]))),
      const SizedBox(height: 20), Text(isArabic ? 'طلبات الشحن' : 'Top-up requests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      if (requests.isEmpty) ListTile(title: Text(isArabic ? 'لا توجد طلبات شحن' : 'No top-up requests')),
      ...requests.map((r) => Card(child: ListTile(leading: const Icon(Icons.receipt_long), title: Text(r['amount'].toString() + ' ج.م'), subtitle: Text(status(r['status']) + (r['admin_note'] == null ? '' : '\n' + r['admin_note'].toString()))))),
      const SizedBox(height: 20), Text(isArabic ? 'سجل الحركات' : 'Transactions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      if (transactions.isEmpty) ListTile(title: Text(isArabic ? 'لا توجد حركات مالية' : 'No transactions yet')),
      ...transactions.map((t) => Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet_outlined), title: Text(t['transaction_type'].toString()), subtitle: Text(t['description']?.toString() ?? ''), trailing: Text(t['amount'].toString() + ' ج.م')))),
    ])),
    );
  }
}
