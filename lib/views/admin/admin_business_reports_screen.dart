import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminBusinessReportsScreen extends StatefulWidget {
  const AdminBusinessReportsScreen({super.key});
  @override
  State<AdminBusinessReportsScreen> createState() => _AdminBusinessReportsScreenState();
}

class _AdminBusinessReportsScreenState extends State<AdminBusinessReportsScreen> {
  final db = Supabase.instance.client;
  DateTime from = DateTime.now().subtract(const Duration(days: 30));
  DateTime to = DateTime.now();
  Map<String, dynamic>? report;
  bool loading = false;
  bool exporting = false;
  String? error;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await db.rpc('wallet_admin_business_report', params: {
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      });
      if (mounted) setState(() => report = Map<String, dynamic>.from(result as Map));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _csvCell(dynamic value) {
    final raw = value == null ? '' : value is Map || value is List ? jsonEncode(value) : value.toString();
    return '"${raw.replaceAll('"', '""')}"';
  }

  Future<void> exportCsv() async {
    if (report == null) return;
    setState(() => exporting = true);
    try {
      final b = StringBuffer();
      final summary = Map<String, dynamic>.from(report!['summary'] as Map? ?? {});
      b.writeln('Summary');
      b.writeln('Metric,Value');
      summary.forEach((k, v) => b.writeln('${_csvCell(k)},${_csvCell(v)}'));
      for (final section in ['users', 'properties', 'wallet_transactions', 'payments']) {
        b.writeln();
        b.writeln(section);
        final rows = List<dynamic>.from(report![section] as List? ?? []);
        final keys = <String>{};
        for (final row in rows) { if (row is Map) keys.addAll(row.keys.map((e) => e.toString())); }
        if (keys.isEmpty) { b.writeln('No records'); continue; }
        final columns = keys.toList();
        b.writeln(columns.map(_csvCell).join(','));
        for (final row in rows) {
          final map = Map<String, dynamic>.from(row as Map);
          b.writeln(columns.map((key) => _csvCell(map[key])).join(','));
        }
      }
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/zahra_admin_report_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString('\uFEFF${b.toString()}', encoding: utf8);
      await Share.shareXFiles([XFile(file.path, mimeType: 'text/csv')], text: 'Zahra admin report');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تصدير التقرير: $e')));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> chooseFrom() async {
    final picked = await showDatePicker(context: context, initialDate: from, firstDate: DateTime(2020), lastDate: to);
    if (picked != null) setState(() => from = picked);
  }

  Future<void> chooseTo() async {
    final picked = await showDatePicker(context: context, initialDate: to, firstDate: from, lastDate: DateTime.now().add(const Duration(days: 1)));
    if (picked != null) setState(() => to = DateTime(picked.year, picked.month, picked.day, 23, 59, 59));
  }

  String _date(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final summary = Map<String, dynamic>.from(report?['summary'] as Map? ?? {});
    final metrics = <String, String>{
      'users_total': isArabic ? 'إجمالي المستخدمين' : 'All users',
      'individuals': isArabic ? 'الأفراد' : 'Individuals',
      'offices': isArabic ? 'المكاتب' : 'Offices',
      'companies': isArabic ? 'الشركات' : 'Companies',
      'properties_total': isArabic ? 'إجمالي الإعلانات' : 'All listings',
      'properties_created_period': isArabic ? 'إعلانات أضيفت خلال الفترة' : 'Listings created in period',
      'properties_pending': isArabic ? 'إعلانات قيد المراجعة' : 'Pending listings',
      'properties_approved': isArabic ? 'إعلانات معتمدة' : 'Approved listings',
      'wallet_balance_total': isArabic ? 'إجمالي أرصدة المحافظ' : 'Total wallet balances',
      'wallet_transaction_count': isArabic ? 'عدد حركات المحفظة' : 'Wallet transactions',
      'wallet_inflow_period': isArabic ? 'إجمالي الإضافات' : 'Wallet inflows',
      'wallet_outflow_period': isArabic ? 'إجمالي الخصومات' : 'Wallet outflows',
      'payments_count': isArabic ? 'عدد عمليات الدفع' : 'Payment operations',
      'payments_amount_period': isArabic ? 'المدفوعات المكتملة' : 'Completed payments',
    };
    return Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'التقارير الإدارية' : 'Admin reports'), actions: [
        IconButton(onPressed: loading ? null : load, icon: const Icon(Icons.refresh)),
        IconButton(onPressed: report == null || exporting ? null : exportCsv, icon: exporting ? const Icon(Icons.hourglass_top) : const Icon(Icons.download)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) : error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(error!)))
          : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(16), children: [
              Text(isArabic ? 'الفترة الزمنية' : 'Reporting period', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: chooseFrom, child: Text('${isArabic ? 'من' : 'From'}: ${_date(from)}'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: chooseTo, child: Text('${isArabic ? 'إلى' : 'To'}: ${_date(to)}'))),
              ]),
              FilledButton.icon(onPressed: load, icon: const Icon(Icons.assessment), label: Text(isArabic ? 'تحديث التقرير' : 'Refresh report')),
              const SizedBox(height: 14),
              if (summary.isEmpty) Text(isArabic ? 'لا توجد بيانات للتقرير.' : 'No report data available.')
              else ...metrics.entries.map((entry) => Card(child: ListTile(
                title: Text(entry.value),
                trailing: Text((summary[entry.key] ?? 0).toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
              ))),
              const SizedBox(height: 12),
              Text(isArabic ? 'محتويات ملف التصدير' : 'Export contents', style: Theme.of(context).textTheme.titleMedium),
              Text(isArabic
                ? 'ملخص الأرقام، المستخدمون الجدد، الإعلانات المضافة، حركات المحافظ، وعمليات الدفع للفترة المحددة.'
                : 'Summary, new users, listings created, wallet ledger entries and payments for the selected period.'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: report == null || exporting ? null : exportCsv, icon: const Icon(Icons.file_download_outlined), label: Text(isArabic ? 'تصدير التقرير CSV' : 'Export CSV report')),
            ])),
    );
  }
}
