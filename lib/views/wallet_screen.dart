import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final id = db.auth.currentUser!.id;
      final w = await db.from('wallets').select().eq('user_id', id).maybeSingle();
      final t = await db.from('wallet_transactions').select().eq('user_id', id).order('created_at', ascending: false).limit(50);
      final r = await db.from('wallet_topup_requests').select().eq('user_id', id).order('created_at', ascending: false).limit(30);
      if (mounted) setState(() { wallet = w; transactions = List<Map<String,dynamic>>.from(t); requests = List<Map<String,dynamic>>.from(r); });
    } catch (e) { if (mounted) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> requestTopup() async {
    final amount = TextEditingController();
    final reference = TextEditingController();
    String method = 'bank_transfer';
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('طلب شحن الرصيد'),
      content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ بالجنيه المصري'), validator: (v) { final n = num.tryParse(v ?? ''); return n == null || n < 10 || n > 50000 ? 'المبلغ من 10 إلى 50,000 جنيه' : null; }),
        DropdownButtonFormField<String>(value: method, decoration: const InputDecoration(labelText: 'وسيلة الدفع'), items: const [DropdownMenuItem(value: 'bank_transfer', child: Text('تحويل بنكي')), DropdownMenuItem(value: 'mobile_wallet', child: Text('محفظة إلكترونية'))], onChanged: (v) => refresh(() => method = v ?? 'bank_transfer')),
        TextField(controller: reference, decoration: const InputDecoration(labelText: 'مرجع التحويل (اختياري)')),
        const Text('إرفاق إيصال الدفع سيُتاح بعد تجهيز مساحة رفع الإيصالات الآمنة.', style: TextStyle(fontSize: 11, color: Colors.grey)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('إرسال'))],
    )));
    if (ok == true) {
      try {
        await db.rpc('wallet_create_topup_request', params: {'p_amount': num.parse(amount.text), 'p_payment_method': method, 'p_sender_reference': reference.text.trim().isEmpty ? null : reference.text.trim(), 'p_receipt_path': null});
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال طلب الشحن للمراجعة')));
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
