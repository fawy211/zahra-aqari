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

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';
  String _text(String ar, String en) => _isEnglish ? en : ar;

  String _baseLabel(String key, String arabicLabel) {
    const english = <String, String>{
      'title': 'Ad title',
      'description': 'Description',
      'price': 'Price',
      'area': 'Area',
      'gov': 'Governorate',
      'city': 'City',
      'street': 'Address / Street',
      'type': 'Property type',
      'finishing': 'Finishing',
      'advertiser_type': 'Advertiser type',
      'phone': 'Phone number',
      'transaction_type': 'Transaction type',
      'is_negotiable': 'Negotiable price (Yes / No)',
    };
    return _isEnglish ? (english[key] ?? arabicLabel) : arabicLabel;
  }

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

  bool _controllersInitialized = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controllersInitialized) return;
    _controllersInitialized = true;

    final p = widget.property;
    final isAgricultural = p.categoryCode == 'agricultural' ||
        p.categoryCode.toString().contains('زراعي') ||
        p.type.contains('زراعية') || p.type.contains('اراض زراعية');
    final values = <String, dynamic>{
      ...p.metadata,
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
    };
    for (final entry in values.entries) {
      final rawText = entry.value is List
          ? (entry.value as List).join(', ')
          : _displayMetadataValue(entry.key, entry.value);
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

  // مفاتيح قديمة/مترجمة تُخزَّن بجانب الحقول الأساسية للتوافق مع الإصدارات السابقة.
  // لا نعرضها مرة ثانية في شاشة التعديل؛ تبقى محفوظة داخل metadata.
  static const Set<String> _metadataAliases = {
    'governorate', 'المحافظة', 'city', 'المدينة', 'street', 'الشارع',
    'property_type', 'نوع العقار', 'finishing', 'التشطيب', 'area', 'المساحة',
    'price', 'السعر', 'advertiser_type', 'صفة المعلن', 'phone', 'رقم الهاتف',
    'is_negotiable', 'قابل للتفاوض', 'طريقة التواصل',
  };

  static const Set<String> _multilineMetadata = {
    'agricultural_activity', 'soil_type', 'irrigation_system',
    'licenses', 'delivery_specs', 'equipment', 'property_specs',
  };

  String _label(String key) {
    const arabic = <String, String>{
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
      'contact_method': 'طريقة التواصل',
      'is_furnished': 'مفروش',
    };
    const english = <String, String>{
      'floor': 'Floor',
      'floors': 'Floors',
      'rooms': 'Number of rooms',
      'bathrooms': 'Bathrooms',
      'utilities': 'Utilities',
      'amenties': 'Amenities',
      'amenities': 'Amenities',
      'agricultural_activity': 'Agricultural activity',
      'soil_type': 'Soil type',
      'irrigation_system': 'Irrigation system',
      'area_unit': 'Area unit',
      'floor_over_10': 'Floor number (above 10)',
      'rental_type': 'Rental type',
      'rental_duration': 'Rental duration',
      'ownership': 'Ownership',
      'licenses': 'Licenses',
      'delivery_specs': 'Delivery specifications',
      'equipment': 'Equipment',
      'property_specs': 'Property specifications',
      'contact_method': 'Contact method',
      'is_furnished': 'Furnished',
    };
    final fallback = arabic[key] ?? key.replaceAll('_', ' ');
    return _isEnglish ? (english[key] ?? fallback) : fallback;
  }

  String _displayMetadataValue(String key, dynamic value) {
    final raw = value?.toString() ?? '';
    if (key == 'contact_method') {
      const labels = {
        'all': ['جميع وسائل التواصل', 'All contact methods'],
        'whatsapp': ['واتساب', 'WhatsApp'],
        'call': ['اتصال هاتفي', 'Phone call'],
        'chat': ['محادثة داخل التطبيق', 'In-app chat'],
      };
      final pair = labels[raw.toLowerCase()];
      if (pair != null) return pair[_isEnglish ? 1 : 0];
    }
    return raw;
  }

  dynamic _metadataValue(String key, String value) {
    if (key == 'contact_method') {
      const reverse = {
        'جميع وسائل التواصل': 'all',
        'all contact methods': 'all',
        'واتساب': 'whatsapp',
        'whatsapp': 'whatsapp',
        'اتصال هاتفي': 'call',
        'phone call': 'call',
        'محادثة داخل التطبيق': 'chat',
        'in-app chat': 'chat',
      };
      return reverse[value.trim().toLowerCase()] ?? value.trim();
    }
    final original = widget.property.metadata[key];
    if (original is List) {
      return value.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
    }
    if (original is bool) { final normalized = value.trim().toLowerCase(); return normalized == 'نعم' || normalized == 'yes' || normalized == 'true' || normalized == '1'; }
    if (original is num) return parseGroupedNumber(value) ?? value.trim();
    return value.trim();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final id = widget.property.id;
    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_text('معرّف الإعلان غير متوفر', 'Listing ID is missing'))));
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
        'area': parseGroupedNumber(_controllers['area']!.text) ?? 0,
        'gov': _controllers['gov']!.text.trim(),
        'city': _controllers['city']!.text.trim(),
        'street': _controllers['street']!.text.trim(),
        'type': _controllers['type']!.text.trim(),
        'finishing': _controllers['finishing']!.text.trim(),
        'advertiser_type': _controllers['advertiser_type']!.text.trim(),
        'phone': _controllers['phone']!.text.trim(),
        'transaction_type': _controllers['transaction_type']!.text.trim(),
        'metadata': metadata,
      };
      final negotiable = _controllers['is_negotiable']!.text.trim().toLowerCase();
      if (negotiable.isNotEmpty) {
        updated['is_negotiable'] = const ['نعم', 'yes', 'true', '1'].contains(negotiable);
      }
      for (final key in const [
        'floor', 'rooms', 'utilities', 'amenties', 'agricultural_activity',
        'soil_type', 'irrigation_system', 'bathrooms', 'amenities',
        'floor_over_10', 'area_unit', 'contact_method', 'is_furnished', 'code',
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_text('تم تحديث الإعلان بنجاح', 'Listing updated successfully'))));
      Navigator.pop(context, result);
    } catch (e, st) {
      debugPrint('تعذر تحديث الإعلان: $e');
      debugPrintStack(stackTrace: st);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_text('تعذر تحديث الإعلان. راجع البيانات والاتصال ثم حاول مرة أخرى.', 'Could not update the listing. Check the details and your connection, then try again.')),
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
        textDirection: Directionality.of(context),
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
        validator: key == 'title' ? (v) => v == null || v.trim().isEmpty ? _text('يرجى إدخال عنوان الإعلان', 'Please enter a listing title') : null
          : key == 'price' ? (v) { final n = parseGroupedNumber(v); return n == null || !n.isFinite || n <= 0 ? _text('أدخل سعراً صحيحاً أكبر من صفر', 'Enter a valid price greater than zero') : null; }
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
        decoration: InputDecoration(labelText: _text('وحدة المساحة', 'Area unit'), border: const OutlineInputBorder()),
        items: units.map((unit) => DropdownMenuItem(value: unit, child: Text(_isEnglish ? ({'فدان': 'Feddan', 'قيراط': 'Kirat', 'سهم': 'Sahm', 'م²': 'm²'}[unit] ?? unit) : (unit == 'م²' ? 'متر مربع' : unit)))).toList(),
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
        title: Text(_text('تعديل الإعلان', 'Edit listing'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF003366),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(_text('عدّل بيانات إعلانك، وسيتم الاحتفاظ بالصور والفيديو والحالة الحالية للإعلان.', 'Edit your listing details. Existing photos, video, and listing status will be kept.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 22),
            ..._baseFields.entries.map((e) => _field(
              e.key, _baseLabel(e.key, e.value),
              multiline: e.key == 'description',
              keyboard: e.key == 'price' || e.key == 'area' ? const TextInputType.numberWithOptions(decimal: true) : null,
            )),
            if (metadataKeys.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_text('بيانات وتفاصيل العقار', 'Property details'), textAlign: TextAlign.start, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF003366))),
              ),
              ...metadataKeys
                  .where((k) => !_baseFields.containsKey(k) &&
                      !_metadataAliases.contains(k) &&
                      k != 'code')
                  .map((key) => key == 'area_unit'
                      ? _areaUnitField()
                      : _field(
                          key,
                          _label(key),
                          multiline: _multilineMetadata.contains(key),
                          keyboard: key == 'floor_over_10'
                              ? TextInputType.number
                              : null,
                        )),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF003366), foregroundColor: Colors.white),
                child: _saving ? const CircularProgressIndicator(color: Colors.white) : Text(_text('حفظ التعديلات', 'Save changes'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
