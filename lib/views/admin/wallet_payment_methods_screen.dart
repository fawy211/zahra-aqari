import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class WalletPaymentMethodsScreen extends StatefulWidget {
  const WalletPaymentMethodsScreen({super.key});

  @override
  State<WalletPaymentMethodsScreen> createState() => _WalletPaymentMethodsScreenState();
}

class _WalletPaymentMethodsScreenState extends State<WalletPaymentMethodsScreen> {
  final db = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> methods = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await db.rpc('wallet_list_payment_methods');
      if (mounted) setState(() => methods = List<Map<String, dynamic>>.from(result as List));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحميل بيانات الدفع: $e')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? item]) async {
    final name = TextEditingController(text: item?['display_name']?.toString() ?? '');
    final owner = TextEditingController(text: item?['account_name']?.toString() ?? '');
    final number = TextEditingController(text: item?['account_number']?.toString() ?? '');
    final instructions = TextEditingController(text: item?['instructions']?.toString() ?? '');
    final order = TextEditingController(text: (item?['sort_order'] ?? 0).toString());
    String method = item?['method']?.toString() ?? 'bank_transfer';
    bool enabled = item?['enabled'] != false;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: Text(item == null ? 'إضافة وسيلة دفع' : 'تعديل وسيلة الدفع'),
        content: SizedBox(width: 440, child: SingleChildScrollView(child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: method,
              decoration: const InputDecoration(labelText: 'نوع الوسيلة'),
              items: const [
                DropdownMenuItem(value: 'bank_transfer', child: Text('تحويل بنكي')),
                DropdownMenuItem(value: 'mobile_wallet', child: Text('محفظة إلكترونية')),
              ],
              onChanged: (v) => refresh(() => method = v ?? method),
            ),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'اسم الوسيلة الظاهر للمستخدم'), validator: (v) => (v?.trim().length ?? 0) < 2 ? 'أدخل اسماً صحيحاً' : null),
            TextFormField(controller: owner, decoration: const InputDecoration(labelText: 'اسم صاحب الحساب (اختياري)')),
            TextFormField(controller: number, decoration: const InputDecoration(labelText: 'رقم الحساب / IBAN / رقم المحفظة'), validator: (v) => (v?.trim().length ?? 0) < 3 ? 'أدخل رقم الحساب أو المحفظة' : null),
            TextFormField(controller: instructions, maxLines: 3, decoration: const InputDecoration(labelText: 'تعليمات التحويل (اختياري)')),
            TextFormField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ترتيب العرض')),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('مفعّلة ومتاحة للمستخدمين'), value: enabled, onChanged: (v) => refresh(() => enabled = v)),
          ]),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('حفظ')),
        ],
      )),
    );

    if (ok == true) {
      try {
        await db.rpc('wallet_save_payment_method', params: {
          'p_id': item?['id'],
          'p_method': method,
          'p_display_name': name.text.trim(),
          'p_account_name': owner.text.trim().isEmpty ? null : owner.text.trim(),
          'p_account_number': number.text.trim(),
          'p_instructions': instructions.text.trim().isEmpty ? null : instructions.text.trim(),
          'p_enabled': enabled,
          'p_sort_order': int.tryParse(order.text) ?? 0,
        });
        await load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ وسيلة الدفع: $e')));
      }
    }
    name.dispose(); owner.dispose(); number.dispose(); instructions.dispose(); order.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة بيانات الدفع'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('إضافة وسيلة')),
    body: loading ? const Center(child: CircularProgressIndicator()) : methods.isEmpty
      ? const Center(child: Text('لا توجد وسائل دفع مضافة. أضف بيانات الحسابات الفعلية لعرضها للمستخدمين.'))
      : ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: methods.length,
          itemBuilder: (ctx, i) {
            final m = methods[i];
            return Card(child: ListTile(
              leading: Icon(m['method'] == 'bank_transfer' ? Icons.account_balance : Icons.phone_android),
              title: Text(m['display_name']?.toString() ?? ''),
              subtitle: Text([
                if ((m['account_name'] ?? '').toString().isNotEmpty) m['account_name'].toString(),
                m['account_number']?.toString() ?? '',
                m['enabled'] == true ? 'مفعّلة' : 'متوقفة',
              ].join('\n')),
              isThreeLine: true,
              trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => edit(m)),
            ));
          },
        ),
  );
}
