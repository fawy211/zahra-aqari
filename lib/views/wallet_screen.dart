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
    final availableMethods = paymentMethods.where((m) => m['enabled'] == true).toList();
    if (availableMethods.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا توجد وسيلة دفع متاحة حالياً. يرجى المحاولة لاحقاً.')));
      return;
    }
    final amount = TextEditingController();
    final reference = TextEditingController();
    XFile? receipt;
    String selectedMethodId = availableMethods.first['id'].toString();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('طلب شحن الرصيد'),
      content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ بالجنيه المصري'), validator: (v) { final n = num.tryParse(v ?? ''); return n == null || n < 10 || n > 50000 ? 'المبلغ من 10 إلى 50,000 جنيه' : null; }),
        DropdownButtonFormField<String>(
          value: selectedMethodId,
          decoration: const InputDecoration(labelText: 'وسيلة الدفع'),
          items: availableMethods.map((m) => DropdownMenuItem<String>(value: m['id'].toString(), child: Text(m['display_name'].toString()))).toList(),
          onChanged: (v) => refresh(() => selectedMethodId = v ?? selectedMethodId),
        ),
        Builder(builder: (_) {
          final selected = availableMethods.firstWhere((m) => m['id'].toString() == selectedMethodId);
          return Card(
            child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(selected['display_name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
              if ((selected['account_name'] ?? '').toString().isNotEmpty) Text('اسم صاحب الحساب: ${selected['account_name']}'),
              SelectableText(selected['account_number'].toString()),
              if ((selected['instructions'] ?? '').toString().isNotEmpty) Text(selected['instructions'].toString()),
            ])),
          );
        }),
        TextField(controller: reference, decoration: const InputDecoration(labelText: 'مرجع التحويل (اختياري)')),
        OutlinedButton.icon(onPressed: () async { final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82); if (picked != null) refresh(() => receipt = picked); }, icon: const Icon(Icons.attach_file), label: Text(receipt == null ? 'اختيار صورة إيصال الدفع' : 'تم اختيار: ' + receipt!.name)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('إرسال'))],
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
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(receipt == null ? 'تم إرسال طلب الشحن للمراجعة' : 'تم إرسال الطلب وإرفاق الإيصال')));
        await load();
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: ' + e.toString()))); }
    }
    amount.dispose(); reference.dispose();
  }

  String status(dynamic s) => s == 'pending' ? 'قيد المراجعة' : s == 'approved' ? 'تم الاعتماد' : s == 'rejected' ? 'مرفوض' : (s?.toString() ?? '-');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('محفظة زهرة'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null ? Center(child: Text('تعذر تحميل المحفظة: ' + error!)) : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(16), children: [
      Card(color: const Color(0xFF003366), child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('رصيدك المتاح داخل زهرة فقط', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 8),
        Text((wallet?['balance'] ?? 0).toString() + ' ج.م', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: requestTopup, icon: const Icon(Icons.add_card), label: const Text('طلب شحن الرصيد'), style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF003366))),
      ]))),
      const SizedBox(height: 20), const Text('طلبات الشحن', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      if (requests.isEmpty) const ListTile(title: Text('لا توجد طلبات شحن')),
      ...requests.map((r) => Card(child: ListTile(leading: const Icon(Icons.receipt_long), title: Text(r['amount'].toString() + ' ج.م'), subtitle: Text(status(r['status']) + (r['admin_note'] == null ? '' : '\n' + r['admin_note'].toString()))))),
      const SizedBox(height: 20), const Text('سجل الحركات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      if (transactions.isEmpty) const ListTile(title: Text('لا توجد حركات مالية')),
      ...transactions.map((t) => Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet_outlined), title: Text(t['transaction_type'].toString()), subtitle: Text(t['description']?.toString() ?? ''), trailing: Text(t['amount'].toString() + ' ج.م')))),
    ])),
  );
}
