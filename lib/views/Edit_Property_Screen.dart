import 'package:flutter/material.dart';
import 'package:aqari_app/models/property_models.dart';
import '../services/property_service.dart';
import '../utils/number_formatters.dart';

class EditPropertyScreen extends StatefulWidget {
  final PropertyModel property;
  const EditPropertyScreen({super.key, required this.property});

  @override
  State<EditPropertyScreen> createState() => _EditPropertyScreenState();
}

class _EditPropertyScreenState extends State<EditPropertyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = PropertyService();
  final Map<String, TextEditingController> _controllers = {};
  bool _saving = false;

  static const _baseFields = <String, String>{
    'title': 'عنوان الإعلان',
    'description': 'وصف الإعلان',
    'price': 'السعر',
    'area': 'المساحة',
    'gov': 'المحافظة',
    'city': 'المدينة',
    'street': 'العنوان / الشارع',
    'type': 'نوع العقار',
    'finishing': 'التشطيب',
    'advertiser_type': 'صفة المعلن',
    'phone': 'رقم الهاتف',
    'transaction_type': 'نوع المعاملة',
    'is_negotiable': 'السعر قابل للتفاوض (نعم / لا)',
  };

  bool get _isAgriculturalProperty {
    final p = widget.property;
    return p.categoryCode == 'agricultural' ||
        p.categoryCode.toString().contains('زراعي') ||
        p.type.contains('زراعية') || p.type.contains('اراض زراعية');
  }

  @override
  void initState() {
    super.initState();
    final p = widget.property;
    final isAgricultural = p.categoryCode == 'agricultural' ||
        p.categoryCode.toString().contains('زراعي') ||
        p.type.contains('زراعية') || p.type.contains('اراض زراعية');
    final values = <String, dynamic>{
      'title': p.title,
      'description': p.description,
      'price': p.price,
      'area': p.area,
      'gov': p.gov,
      'city': p.city,
      'street': p.street,
      'type': p.type,
      'finishing': p.finishing,
      'advertiser_type': p.advertiserType,
      'phone': p.phone,
      if (isAgricultural) 'area_unit': p.metadata['area_unit'] ?? 'فدان',
      ...p.metadata,
    };
    for (final entry in values.entries) {
      final rawText = entry.value is List ? (entry.value as List).join(', ') : (entry.value?.toString() ?? '');
      _controllers[entry.key] = TextEditingController(
        text: entry.key == 'price' ? formatGroupedNumber(rawText) : rawText,
      );
    }
    for (final key in _baseFields.keys) {
      _controllers.putIfAbsent(key, () => TextEditingController());
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _label(String key) {
    const labels = {
      'floor': 'الدور / الطوابق',
      'floors': 'الطوابق',
      'rooms': 'عدد الغرف',
      'bathrooms': 'عدد الحمامات',
      'utilities': 'المرافق العامة',
      'amenties': 'الكماليات',
      'amenities': 'الكماليات',
      'agricultural_activity': 'النشاط الزراعي',
      'soil_type': 'نوع التربة',
      'irrigation_system': 'نظام الري',
      'area_unit': 'وحدة المساحة',
      'floor_over_10': 'رقم الدور (أكثر من 10)',
      'rental_type': 'نوع الإيجار',
      'rental_duration': 'مدة الإيجار',
      'ownership': 'الملكية',
      'licenses': 'التراخيص',
      'delivery_specs': 'مواصفات التسليم',
      'equipment': 'التجهيزات',
      'property_specs': 'مواصفات العقار',
    };
    return labels[key] ?? key.replaceAll('_', ' ');
  }

  dynamic _metadataValue(String key, String value) {
    final original = widget.property.metadata[key];
    if (original is List) {
      return value.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
    }
    if (original is bool) return value.trim().toLowerCase() == 'نعم' || value.trim().toLowerCase() == 'true';
    if (original is num) return parseGroupedNumber(value) ?? value.trim();
    return value.trim();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final id = widget.property.id;
    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('معرّف الإعلان غير متوفر')));
      return;
    }
    setState(() => _saving = true);
    try {
      final p = widget.property;
      final metadata = Map<String, dynamic>.from(p.metadata);
      for (final key in p.metadata.keys) {
        metadata[key] = _metadataValue(key, _controllers[key]?.text ?? '');
      }
      if (_isAgriculturalProperty) {
        metadata['area_unit'] = _controllers['area_unit']?.text ?? 'فدان';
      }
      final updated = <String, dynamic>{
        'title': _controllers['title']!.text.trim(),
        'description': _controllers['description']!.text.trim(),
        'price': parseGroupedNumber(_controllers['price']!.text)!,
        'area': double.tryParse(_controllers['area']!.text.trim()) ?? 0,
        'gov': _controllers['gov']!.text.trim(),
        'city': _controllers['city']!.text.trim(),
        'street': _controllers['street']!.text.trim(),
        'type': _controllers['type']!.text.trim(),
        'finishing': _controllers['finishing']!.text.trim(),
        'advertiser_type': _controllers['advertiser_type']!.text.trim(),
        'phone': _controllers['phone']!.text.trim(),
        'metadata': metadata,
      };
      final negotiable = _controllers['is_negotiable']!.text.trim();
      if (negotiable.isNotEmpty) {
        updated['is_negotiable'] = negotiable == 'نعم' || negotiable.toLowerCase() == 'true';
      }
      for (final key in const [
        'floor', 'rooms', 'utilities', 'amenties', 'agricultural_activity',
        'soil_type', 'irrigation_system',
      ]) {
        if (_controllers.containsKey(key)) {
          updated[key] = _metadataValue(key, _controllers[key]!.text);
        }
      }
      await _service.updateProperty(id, updated);
      final result = p.copyWith(
        title: updated['title'] as String,
        description: updated['description'] as String,
        price: updated['price'] as double,
        area: updated['area'] as double,
        gov: updated['gov'] as String,
        city: updated['city'] as String,
        street: updated['street'] as String,
        type: updated['type'] as String,
        finishing: updated['finishing'] as String,
        advertiserType: updated['advertiser_type'] as String,
        phone: updated['phone'] as String,
        metadata: metadata,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الإعلان بنجاح')));
      Navigator.pop(context, result);
    } catch (e, st) {
      debugPrint('تعذر تحديث الإعلان: $e');
      debugPrintStack(stackTrace: st);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تعذر تحديث الإعلان. راجع البيانات والاتصال ثم حاول مرة أخرى.'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String key, String label, {bool multiline = false, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _controllers.putIfAbsent(key, () => TextEditingController()),
        keyboardType: keyboard ?? (multiline ? TextInputType.multiline : TextInputType.text),
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? 5 : 1,
        textDirection: TextDirection.rtl,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: multiline,
          filled: true,
          fillColor: Colors.white,
          prefixIcon: const Icon(Icons.edit_outlined, color: Color(0xFF003366)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
        ),
        inputFormatters: key == 'price' ? [ThousandsSeparatorInputFormatter()] : null,
        validator: key == 'title' ? (v) => v == null || v.trim().isEmpty ? 'يرجى إدخال عنوان الإعلان' : null
          : key == 'price' ? (v) { final n = parseGroupedNumber(v); return n == null || !n.isFinite || n <= 0 ? 'أدخل سعراً صحيحاً أكبر من صفر' : null; }
          : null,
      ),
    );
  }

  Widget _areaUnitField() {
    const units = ['فدان', 'قيراط', 'سهم', 'م²'];
    final controller = _controllers.putIfAbsent('area_unit', () => TextEditingController(text: 'فدان'));
    final selected = units.contains(controller.text) ? controller.text : 'فدان';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        value: selected,
        decoration: const InputDecoration(labelText: 'وحدة المساحة', border: OutlineInputBorder()),
        items: units.map((unit) => DropdownMenuItem(value: unit, child: Text(unit == 'م²' ? 'متر مربع' : unit))).toList(),
        onChanged: (value) { if (value != null) controller.text = value; },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metadataKeys = widget.property.metadata.keys.toList();
    if (_isAgriculturalProperty && !metadataKeys.contains('area_unit')) {
      metadataKeys.add('area_unit');
    }
    metadataKeys.sort();
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('تعديل الإعلان', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('عدّل بيانات إعلانك، وسيتم الاحتفاظ بالصور والفيديو والحالة الحالية للإعلان.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 22),
            ..._baseFields.entries.map((e) => _field(
              e.key, e.value,
              multiline: e.key == 'description',
              keyboard: e.key == 'price' || e.key == 'area' ? const TextInputType.numberWithOptions(decimal: true) : null,
            )),
            if (metadataKeys.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('بيانات وتفاصيل العقار', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF003366))),
              ),
              ...metadataKeys.where((k) => !_baseFields.containsKey(k)).map((key) => key == 'area_unit' ? _areaUnitField() : _field(
                key, _label(key), multiline: key != 'floor_over_10',
                keyboard: key == 'floor_over_10' ? TextInputType.number : null,
              )),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF003366), foregroundColor: Colors.white),
                child: _saving ? const CircularProgressIndicator(color: Colors.white) : const Text('حفظ التعديلات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
