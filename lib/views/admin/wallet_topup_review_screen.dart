import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class WalletTopupReviewScreen extends StatefulWidget {
  const WalletTopupReviewScreen({super.key});
  @override
  State<WalletTopupReviewScreen> createState() => _WalletTopupReviewScreenState();
}
class _WalletTopupReviewScreenState extends State<WalletTopupReviewScreen> {
  final db = Supabase.instance.client;
  bool loading = true;
  String filter = 'pending';
  List<Map<String,dynamic>> rows = [];
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await db.rpc('wallet_admin_list_topup_requests', params: {'p_status': filter});
      if (mounted) setState(() => rows = List<Map<String,dynamic>>.from(result as List));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحميل الطلبات: ' + e.toString()))); }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> openReceipt(String path) async {
    try {
      final url = await db.storage.from('wallet-receipts').createSignedUrl(path, 300);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح الإيصال: ' + e.toString())));
    }
  }
  Future<void> review(Map<String,dynamic> row, bool approve) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: Text(approve ? 'اعتماد الشحن' : 'رفض الطلب'), content: TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة للمستخدم (اختياري)')), actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('تأكيد'))]));
    if (ok == true) {
      try {
        await db.rpc('wallet_review_topup', params: {'p_request_id': row['request_id'], 'p_approve': approve, 'p_admin_note': note.text.trim().isEmpty ? null : note.text.trim()});
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(approve ? 'تم اعتماد الشحن' : 'تم رفض الطلب')));
        await load();
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت المراجعة: ' + e.toString()))); }
    }
    note.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('طلبات شحن المحافظ'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]), body: Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: DropdownButtonFormField<String>(value: filter, decoration: const InputDecoration(labelText: 'حالة الطلب'), items: const [DropdownMenuItem(value:'pending',child:Text('قيد المراجعة')),DropdownMenuItem(value:'approved',child:Text('المعتمدة')),DropdownMenuItem(value:'rejected',child:Text('المرفوضة')),DropdownMenuItem(value:'all',child:Text('الكل'))], onChanged: (v) { if (v != null) { setState(() => filter = v); load(); } })),
    Expanded(child: loading ? const Center(child:CircularProgressIndicator()) : rows.isEmpty ? const Center(child:Text('لا توجد طلبات')) : ListView.builder(itemCount:rows.length,itemBuilder:(ctx,i){final r=rows[i]; final pending=r['status']=='pending'; return Card(margin:const EdgeInsets.all(10),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text((r['user_name'] ?? 'مستخدم').toString() + ' • ' + r['amount'].toString() + ' ج.م',style:const TextStyle(fontWeight:FontWeight.bold)),
      Text(r['user_email']?.toString() ?? ''),
      Text(r['payment_method']=='bank_transfer'?'تحويل بنكي':'محفظة إلكترونية'),
      if(r['sender_reference']!=null) Text('مرجع التحويل: ' + r['sender_reference'].toString()),
      if(r['receipt_path']!=null) Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>openReceipt(r['receipt_path'].toString()),icon:const Icon(Icons.receipt_long),label:const Text('عرض إيصال الدفع'))),
      Text('الحالة: ' + r['status'].toString()),
      if(pending) Row(mainAxisAlignment:MainAxisAlignment.end,children:[TextButton(onPressed:()=>review(r,false),child:const Text('رفض')),FilledButton(onPressed:()=>review(r,true),child:const Text('اعتماد الشحن'))]),
    ])));})),
  ]));
}
