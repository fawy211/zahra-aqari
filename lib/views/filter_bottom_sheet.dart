import 'package:flutter/material.dart';
import 'package:aqari_app/utils/constants_data.dart';
import 'package:aqari_app/features/property/config/app_config.dart';

class PropertyFilterBottomSheet extends StatefulWidget {
  final Function(Map<String, dynamic> filters) onApplyFilters;
  final Map<String, dynamic> initialFilters;

  const PropertyFilterBottomSheet({
    super.key,
    required this.onApplyFilters,
    required this.initialFilters,
  });

  @override
  State<PropertyFilterBottomSheet> createState() =>
      _PropertyFilterBottomSheetState();
}

class _PropertyFilterBottomSheetState extends State<PropertyFilterBottomSheet> {
  bool get _isAgriculturalLandFilter {
    final type = (_selectedType ?? '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا');
    return _selectedMainCategory == 'agricultural' &&
        (type.contains('ارض زراعية') || type.contains('اراض زراعية'));
  }

  bool _selectedTypeSupportsField(String fieldLabel) {
    if (_selectedType == null) return false;
    final fields = AppConfig.categories[_selectedType]?['fields'];
    return fields is List && fields.contains(fieldLabel);
  }
  String? _selectedGov;
  String? _selectedMainCategory;
  String? _selectedType;
  String? _selectedFinishing;
  String? _advertiserType;
  String? _isNegotiable;
  String? _selectedRooms;
  final Set<String> _selectedFloors = {};
  String? _selectedAgriculturalActivity;
  String? _selectedSoilType;
  String? _selectedIrrigationSystem;
  String? _selectedAreaUnit;
  String? _selectedContactMethod;
  final Set<String> _selectedUtilities = {};
  final TextEditingController _streetController = TextEditingController();
  final TextEditingController _keywordController = TextEditingController();
  final TextEditingController _floorOverTenController = TextEditingController();
  final Set<String> _selectedAmenities = {};
  final TextEditingController _cityController = TextEditingController();

  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();
  final TextEditingController _minAreaController = TextEditingController();
  final TextEditingController _maxAreaController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedGov = _normalizeGovernorate(widget.initialFilters['gov']);
    _selectedMainCategory =
        _normalizeCategory(widget.initialFilters['category'] ??
            widget.initialFilters['categoryCode']);
    _selectedType = widget.initialFilters['type']?.toString();
    final initialSubTypes = _selectedMainCategory == null
        ? <String>[]
        : AppConfig.categorySubTypes[_selectedMainCategory] ?? <String>[];
    if (_selectedType != null && !initialSubTypes.contains(_selectedType)) {
      _selectedType = null;
    }
    _selectedFinishing = _normalizeFinishing(widget.initialFilters['finishing']);
    const finishingOptions = {'متشطب','سوبر لوكس','لوكس','نصف تشطيب','على المحارة','بدون تشطيب','الترا سوبر لوكس'};
    if (!finishingOptions.contains(_selectedFinishing)) _selectedFinishing = null;
    _advertiserType = _normalizeAdvertiser(widget.initialFilters['advertiser_type']);
    if (!_advertiserTypeInOptions(_advertiserType)) _advertiserType = null;
    _isNegotiable = _normalizeYesNo(widget.initialFilters['is_negotiable']);
    const roomOptions = {'1','2','3','4','5','6','7','8','9','10','+10'};
    final initialRoom = widget.initialFilters['rooms']?.toString();
    _selectedRooms = initialRoom == 'أكثر من 10' ? '+10' :
        (roomOptions.contains(initialRoom) ? initialRoom : null);
    final initialFloors = widget.initialFilters['floor'];
    if (initialFloors is List) {
      _selectedFloors.addAll(initialFloors.map((value) => value.toString()));
    } else if (initialFloors != null) {
      _selectedFloors.add(initialFloors.toString());
    }
    const activityOptions = {'مزروعة','غير مزروعة'};
    const soilOptions = {'طينية','رملية','جيرية','اخرى'};
    const irrigationOptions = {'نيلي','ابار','اخرى'};
    const areaUnitOptions = {'فدان','قيراط','سهم','م²'};
    const contactOptions = {'whatsapp','call','chat','all'};
    final activity = widget.initialFilters['agricultural_activity']?.toString();
    final soil = widget.initialFilters['soil_type']?.toString().replaceAll('أ', 'ا');
    final irrigation = widget.initialFilters['irrigation_system']?.toString()
        .replaceAll('آ', 'ا').replaceAll('أ', 'ا');
    final areaUnit = widget.initialFilters['area_unit']?.toString();
    final contact = widget.initialFilters['contact_method']?.toString();
    _selectedAgriculturalActivity = activityOptions.contains(activity) ? activity : null;
    _selectedSoilType = soilOptions.contains(soil) ? soil : null;
    _selectedIrrigationSystem = irrigationOptions.contains(irrigation) ? irrigation : null;
    _selectedAreaUnit = areaUnitOptions.contains(areaUnit) ? areaUnit : null;
    _selectedContactMethod = contactOptions.contains(contact) ? contact : null;
    final initialUtilities = widget.initialFilters['utilities'];
    if (initialUtilities is List) {
      _selectedUtilities.addAll(initialUtilities.map((value) => value.toString()));
    } else if (widget.initialFilters['utility'] != null) {
      _selectedUtilities.add(widget.initialFilters['utility'].toString());
    }
    _streetController.text = widget.initialFilters['street']?.toString() ?? '';
    _keywordController.text = widget.initialFilters['keyword']?.toString() ?? '';
    _floorOverTenController.text = widget.initialFilters['floor_over_10']?.toString() ?? '';
    final initialAmenities = widget.initialFilters['amenities'];
    if (initialAmenities is List) {
      _selectedAmenities.addAll(initialAmenities.map((value) => value.toString()));
    }

    _cityController.text = widget.initialFilters['city']?.toString() ?? '';
    _minPriceController.text =
        widget.initialFilters['min_price']?.toString() ?? '';
    _maxPriceController.text =
        widget.initialFilters['max_price']?.toString() ?? '';
    _minAreaController.text =
        widget.initialFilters['min_area']?.toString() ?? '';
    _maxAreaController.text =
        widget.initialFilters['max_area']?.toString() ?? '';
  }

  @override
  void dispose() {
    _cityController.dispose();
    _streetController.dispose();
    _keywordController.dispose();
    _floorOverTenController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    _minAreaController.dispose();
    _maxAreaController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    setState(() {
      _selectedGov = null;
      _selectedMainCategory = null;
      _selectedType = null;
      _selectedFinishing = null;
      _advertiserType = null;
      _isNegotiable = null;
      _selectedRooms = null;
      _selectedFloors.clear();
      _selectedAgriculturalActivity = null;
      _selectedSoilType = null;
      _selectedIrrigationSystem = null;
      _selectedAreaUnit = null;
      _selectedContactMethod = null;
      _selectedUtilities.clear();
      _streetController.clear();
      _keywordController.clear();
      _floorOverTenController.clear();
      _selectedAmenities.clear();
      _cityController.clear();
      _minPriceController.clear();
      _maxPriceController.clear();
      _minAreaController.clear();
      _maxAreaController.clear();
    });
  }

  void _apply() {
    final minPriceText = _minPriceController.text.trim();
    final maxPriceText = _maxPriceController.text.trim();
    final minAreaText = _minAreaController.text.trim();
    final maxAreaText = _maxAreaController.text.trim();
    final minPrice = _parseNumber(minPriceText);
    final maxPrice = _parseNumber(maxPriceText);
    final minArea = _parseNumber(minAreaText);
    final maxArea = _parseNumber(maxAreaText);

    if ((minPriceText.isNotEmpty && minPrice == null) ||
        (maxPriceText.isNotEmpty && maxPrice == null) ||
        (minAreaText.isNotEmpty && minArea == null) ||
        (maxAreaText.isNotEmpty && maxArea == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_localized('أدخل أرقامًا صحيحة للسعر والمساحة'))),
      );
      return;
    }

    if ((minPrice != null && maxPrice != null && minPrice > maxPrice) ||
        (minArea != null && maxArea != null && minArea > maxArea)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(_localized('تأكد أن الحد الأدنى لا يتجاوز الحد الأعلى')),
        ),
      );
      return;
    }

    final candidates = <String, dynamic>{
      'gov': _selectedGov,
      'category': _selectedMainCategory,
      'type': _selectedType,
      'finishing': _selectedFinishing,
      'city': _cityController.text.trim(),
      'advertiser_type': _advertiserType,
      'is_negotiable': _isNegotiable,
      'rooms': _selectedRooms,
      'floor': _selectedFloors.toList()..sort(),
      'agricultural_activity': _selectedAgriculturalActivity,
      'soil_type': _selectedSoilType,
      'irrigation_system': _selectedIrrigationSystem,
      'area_unit': _selectedAreaUnit,
      'contact_method': _selectedContactMethod,
      'utilities': _selectedUtilities.toList()..sort(),
      'street': _streetController.text.trim(),
      'keyword': _keywordController.text.trim(),
      'floor_over_10': _floorOverTenController.text.trim(),
      'amenities': _selectedAmenities.toList()..sort(),
      'min_price': minPrice?.toString(),
      'max_price': maxPrice?.toString(),
      'min_area': minArea?.toString(),
      'max_area': maxArea?.toString(),
    };
    final filters = Map<String, dynamic>.fromEntries(
      candidates.entries.where((entry) {
        final value = entry.value;
        if (value == null) return false;
        if (value is List) return value.isNotEmpty;
        return value.toString().trim().isNotEmpty;
      }),
    );
    widget.onApplyFilters(filters);
    Navigator.pop(context);
  }

  bool _advertiserTypeInOptions(String? value) =>
      value == 'مالك' || value == 'وسيط' || value == 'شركة';

  String? _normalizeGovernorate(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (ConstantsData.governorates.containsKey(text)) return text;
    final matches = ConstantsData.governorates.entries
        .where((entry) => entry.value == text)
        .map((entry) => entry.key)
        .toList();
    return matches.isEmpty ? null : matches.first;
  }

  String? _normalizeCategory(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (AppConfig.mainCategories.containsKey(text)) return text;
    final matches = AppConfig.mainCategories.entries
        .where((entry) => entry.value == text)
        .map((entry) => entry.key)
        .toList();
    return matches.isEmpty ? null : matches.first;
  }

  String? _normalizeFinishing(dynamic value) {
    if (value == null) return null;
    const aliases = <String, String>{
      'finished': 'متشطب',
      'semi_finished': 'نصف تشطيب',
      'core_shell': 'على المحارة',
      'unfinished': 'بدون تشطيب',
      'lux': 'لوكس',
      'super_lux': 'سوبر لوكس',
      'ultra_super_lux': 'الترا سوبر لوكس',
    };
    final text = value.toString().trim();
    return aliases[text.toLowerCase()] ?? text;
  }

  String? _normalizeAdvertiser(dynamic value) {
    if (value == null) return null;
    const aliases = <String, String>{
      'owner': 'مالك',
      'agent': 'وسيط',
      'company': 'شركة',
    };
    final text = value.toString().trim();
    return aliases[text.toLowerCase()] ?? text;
  }

  String? _normalizeYesNo(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim().toLowerCase();
    if (text == 'نعم' || text == 'yes' || text == 'true' || text == '1') {
      return 'نعم';
    }
    if (text == 'لا' || text == 'no' || text == 'false' || text == '0') {
      return 'لا';
    }
    return null;
  }

  double? _parseNumber(String input) {
    final normalized = input
        .trim()
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9')
        .replaceAll('٫', '.')
        .replaceAll('٬', '')
        .replaceAll(',', '');
    final number = double.tryParse(normalized);
    if (number == null || !number.isFinite || number < 0) return null;
    return number;
  }

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';
  String _localized(String value) {
    if (!_isEnglish) return value;
    const labels = <String, String>{
      'تصفية البحث المتقدم': 'Advanced filters', 'إعادة ضبط': 'Reset', 'المحافظة': 'Governorate',
      'التصنيف الرئيسي': 'Main category', 'نوع العقار الفرعي': 'Property type', 'المدينة (اختياري)': 'City (optional)',
      'الشارع': 'Street', 'كلمة في عنوان الإعلان': 'Keyword in ad title', 'عدد الغرف': 'Bedrooms',
      'غرفة واحدة': '1 room', 'غرفتان': '2 rooms', '3 غرف': '3 rooms', '4 غرف': '4 rooms', '5 غرف': '5 rooms',
      '6 غرف': '6 rooms', '7 غرف': '7 rooms', '8 غرف': '8 rooms', '9 غرف': '9 rooms', '10 غرف': '10 rooms', 'أكثر من 10': 'More than 10',
      'الطابق': 'Floor', 'رقم الدور (أكثر من 10)': 'Floor number (above 10)', 'المرافق العامة': 'Utilities', 'الكماليات': 'Amenities',
      'مستوى التشطيب': 'Finishing level', 'متشطب': 'Finished', 'سوبر لوكس': 'Super deluxe', 'لوكس': 'Deluxe', 'نصف تشطيب': 'Semi-finished',
      'على المحارة': 'Core and shell', 'بدون تشطيب': 'Unfinished', 'الترا سوبر لوكس': 'Ultra super deluxe', 'النشاط الزراعي': 'Agricultural activity',
      'مزروعة': 'Cultivated', 'غير مزروعة': 'Not cultivated', 'نوع التربة': 'Soil type', 'طينية': 'Clay', 'رملية': 'Sandy', 'جيرية': 'Limestone',
      'أخرى': 'Other', 'نظام الري': 'Irrigation system', 'نيلي': 'Canal water', 'آبار': 'Wells', 'وحدة المساحة': 'Area unit',
      'فدان': 'Feddan', 'قيراط': 'Qirat', 'سهم': 'Sahm', 'متر مربع': 'Square meters', 'أقل سعر (ج.م)': 'Minimum price (EGP)',
      'أعلى سعر (ج.م)': 'Maximum price (EGP)', 'أقل مساحة': 'Minimum area', 'أكبر مساحة': 'Maximum area', 'صفة المعلن': 'Advertiser type',
      'مالك': 'Owner', 'وسيط': 'Broker', 'وسيط (سمسار)': 'Broker', 'شركة': 'Company', 'شركة عقارية': 'Real estate company',
      'طريقة التواصل': 'Contact method', 'واتساب': 'WhatsApp', 'مكالمات': 'Phone calls', 'شات': 'Chat', 'الكل': 'All',
      'قابل للتفاوض': 'Negotiable', 'نعم': 'Yes', 'لا': 'No', 'تطبيق الفلتر': 'Apply filters',
      'أدخل أرقامًا صحيحة للسعر والمساحة': 'Enter valid numbers for price and area', 'تأكد أن الحد الأدنى لا يتجاوز الحد الأعلى': 'Make sure minimum values do not exceed maximum values'
    };
    return labels[value] ?? value;
  }

  @override
  Widget build(BuildContext context) {
    final availableSubTypes = _selectedMainCategory != null
        ? AppConfig.categorySubTypes[_selectedMainCategory] ?? []
        : [];

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header & Reset
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _localized('تصفية البحث المتقدم'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: _resetFilters,
                child: Text(_localized('إعادة ضبط'),
                    style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 10),

          // Scrollable Filter Fields
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Governorate
                  DropdownButtonFormField<String>(
                    value: _selectedGov,
                    decoration: _inputDec("المحافظة"),
                    items: ConstantsData.governorates.entries
                        .map((e) => DropdownMenuItem(
                            value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (val) => setState(() => _selectedGov = val),
                  ),
                  const SizedBox(height: 12),

                  // Main Category
                  DropdownButtonFormField<String>(
                    value: _selectedMainCategory,
                    decoration: _inputDec("التصنيف الرئيسي"),
                    items: AppConfig.mainCategories.entries
                        .map((e) => DropdownMenuItem(
                            value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedMainCategory = val;
                        _selectedType = null;
                        if (val != 'agricultural') {
                          _selectedAgriculturalActivity = null;
                          _selectedSoilType = null;
                          _selectedIrrigationSystem = null;
                          _selectedAreaUnit = null;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  // Sub Type
                  DropdownButtonFormField<String>(
                    value: _selectedType,
                    decoration: _inputDec("نوع العقار الفرعي"),
                    items: availableSubTypes
                        .map((typeName) => DropdownMenuItem<String>(
                              value: typeName,
                              child: Text(typeName),
                            ))
                        .toList(),
                    onChanged: _selectedMainCategory == null
                        ? null
                        : (val) => setState(() {
                            _selectedType = val;
                            if (!_isAgriculturalLandFilter) {
                              _selectedAgriculturalActivity = null;
                            }
                            if (!_selectedTypeSupportsField('نوع التربة')) {
                              _selectedSoilType = null;
                            }
                            if (!_selectedTypeSupportsField('نظام الرى') &&
                                !_selectedTypeSupportsField('نظام الري')) {
                              _selectedIrrigationSystem = null;
                            }
                          }),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: _cityController,
                    textInputAction: TextInputAction.search,
                    decoration: _inputDec("المدينة (اختياري)"),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: _streetController,
                    decoration: _inputDec("الشارع"),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _keywordController,
                    decoration: _inputDec("كلمة في عنوان الإعلان"),
                  ),
                  const SizedBox(height: 12),

                  // Number of rooms
                  DropdownButtonFormField<String>(
                    value: _selectedRooms,
                    decoration: _inputDec("عدد الغرف"),
                    items: const [
                      DropdownMenuItem(value: '1', child: Text('غرفة واحدة')),
                      DropdownMenuItem(value: '2', child: Text('غرفتان')),
                      DropdownMenuItem(value: '3', child: Text('3 غرف')),
                      DropdownMenuItem(value: '4', child: Text('4 غرف')),
                      DropdownMenuItem(value: '5', child: Text('5 غرف')),
                      DropdownMenuItem(value: '6', child: Text('6 غرف')),
                      DropdownMenuItem(value: '7', child: Text('7 غرف')),
                      DropdownMenuItem(value: '8', child: Text('8 غرف')),
                      DropdownMenuItem(value: '9', child: Text('9 غرف')),
                      DropdownMenuItem(value: '10', child: Text('10 غرف')),
                      DropdownMenuItem(value: '+10', child: Text('أكثر من 10')),
                    ],
                    onChanged: (value) => setState(() => _selectedRooms = value),
                  ),
                  const SizedBox(height: 12),

                  // Floor (supports the same multiple selections as property creation)
                  const Text('الطابق', style: TextStyle(fontWeight: FontWeight.w600)),
                  Wrap(
                    spacing: 6,
                    children: const {
                      'ground': 'الأرضي',
                      'basement': 'البدروم',
                      'mezzanine': 'الميزانين',
                      '1': 'الأول',
                      '2': 'الثاني',
                      '3': 'الثالث',
                      '4': 'الرابع',
                      '5': 'الخامس',
                      '6': 'السادس',
                      '7': 'السابع',
                      '8': 'الثامن',
                      '9': 'التاسع',
                      '10': 'العاشر',
                      'more_than_10': 'أكثر من 10',
                      'roof': 'الروف / الأخير',
                    }.entries.map((entry) => FilterChip(
                      label: Text(entry.value),
                      selected: _selectedFloors.contains(entry.key),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedFloors.add(entry.key);
                        } else {
                          _selectedFloors.remove(entry.key);
                        }
                      }),
                    )).toList(),
                  ),
                  if (_selectedFloors.contains('more_than_10')) ...[
                    TextField(
                      controller: _floorOverTenController,
                      keyboardType: TextInputType.number,
                      decoration: _inputDec("رقم الدور (أكثر من 10)"),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Utilities
                  Text(_localized('المرافق العامة'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Wrap(
                    spacing: 6,
                    children: const {
                      'electricity': 'عداد كهرباء',
                      'water': 'عداد مياه',
                      'gas': 'عداد غاز',
                      'phone': 'خط تليفون أرضي',
                    }.entries.map((entry) => FilterChip(
                      label: Text(entry.value),
                      selected: _selectedUtilities.contains(entry.key),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedUtilities.add(entry.key);
                        } else {
                          _selectedUtilities.remove(entry.key);
                        }
                      }),
                    )).toList(),
                  ),
                  const SizedBox(height: 12),

                  // Amenities
                  Text(_localized('الكماليات'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: {
                      'elevator': 'أسانسير',
                      'garage': 'جراج',
                      'balcony': 'شرفة',
                      'security': 'أمن',
                      'garden': 'حديقة خاصة',
                      'heating': 'تدفئة',
                      'ac': 'تكييف',
                      'central_ac': 'تكييف مركزي',
                      'intercom': 'إنتركم',
                    }.entries.map((entry) => FilterChip(
                      label: Text(entry.value),
                      selected: _selectedAmenities.contains(entry.key),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedAmenities.add(entry.key);
                        } else {
                          _selectedAmenities.remove(entry.key);
                        }
                      }),
                    )).toList(),
                  ),
                  const SizedBox(height: 12),

                  // Finishing
                  DropdownButtonFormField<String>(
                    value: _selectedFinishing,
                    decoration: _inputDec("مستوى التشطيب"),
                    items: const [
                      DropdownMenuItem(value: 'متشطب', child: Text('متشطب')),
                      DropdownMenuItem(
                          value: 'سوبر لوكس', child: Text('سوبر لوكس')),
                      DropdownMenuItem(value: 'لوكس', child: Text('لوكس')),
                      DropdownMenuItem(
                          value: 'نصف تشطيب', child: Text('نصف تشطيب')),
                      DropdownMenuItem(
                          value: 'على المحارة', child: Text('على المحارة')),
                      DropdownMenuItem(
                          value: 'بدون تشطيب', child: Text('بدون تشطيب')),
                      DropdownMenuItem(
                          value: 'الترا سوبر لوكس',
                          child: Text('الترا سوبر لوكس')),
                    ],
                    onChanged: (val) =>
                        setState(() => _selectedFinishing = val),
                  ),
                  const SizedBox(height: 12),

                  if (_selectedMainCategory == 'agricultural') ...[
                    if (_isAgriculturalLandFilter) ...[
                      DropdownButtonFormField<String>(
                        value: _selectedAgriculturalActivity,
                        decoration: _inputDec("النشاط الزراعي"),
                        items: const [
                          DropdownMenuItem(value: 'مزروعة', child: Text('مزروعة')),
                          DropdownMenuItem(value: 'غير مزروعة', child: Text('غير مزروعة')),
                        ],
                        onChanged: (value) => setState(() => _selectedAgriculturalActivity = value),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_selectedTypeSupportsField('نوع التربة')) ...[
                      DropdownButtonFormField<String>(
                        value: _selectedSoilType,
                        decoration: _inputDec("نوع التربة"),
                        items: const [
                          DropdownMenuItem(value: 'طينية', child: Text('طينية')),
                          DropdownMenuItem(value: 'رملية', child: Text('رملية')),
                          DropdownMenuItem(value: 'جيرية', child: Text('جيرية')),
                          DropdownMenuItem(value: 'اخرى', child: Text('أخرى')),
                        ],
                        onChanged: (value) => setState(() => _selectedSoilType = value),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_selectedTypeSupportsField('نظام الرى') ||
                        _selectedTypeSupportsField('نظام الري')) ...[
                      DropdownButtonFormField<String>(
                        value: _selectedIrrigationSystem,
                        decoration: _inputDec("نظام الري"),
                        items: const [
                          DropdownMenuItem(value: 'نيلي', child: Text('نيلي')),
                          DropdownMenuItem(value: 'ابار', child: Text('آبار')),
                          DropdownMenuItem(value: 'اخرى', child: Text('أخرى')),
                        ],
                        onChanged: (value) => setState(() => _selectedIrrigationSystem = value),
                      ),
                      const SizedBox(height: 12),
                    ],
                    DropdownButtonFormField<String>(
                      value: _selectedAreaUnit,
                      decoration: _inputDec("وحدة المساحة"),
                      items: const [
                        DropdownMenuItem(value: 'فدان', child: Text('فدان')),
                        DropdownMenuItem(value: 'قيراط', child: Text('قيراط')),
                        DropdownMenuItem(value: 'سهم', child: Text('سهم')),
                        DropdownMenuItem(value: 'م²', child: Text('متر مربع')),
                      ],
                      onChanged: (value) => setState(() => _selectedAreaUnit = value),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Price Range
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minPriceController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDec("أقل سعر (ج.م)"),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _maxPriceController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDec("أعلى سعر (ج.م)"),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Area Range
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minAreaController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDec("أقل مساحة"),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _maxAreaController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDec("أكبر مساحة"),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Advertiser Type
                  DropdownButtonFormField<String>(
                    value: _advertiserType,
                    decoration: _inputDec("صفة المعلن"),
                    items: const [
                      DropdownMenuItem(value: 'مالك', child: Text('مالك')),
                      DropdownMenuItem(
                          value: 'وسيط', child: Text('وسيط (سمسار)')),
                      DropdownMenuItem(
                          value: 'شركة', child: Text('شركة عقارية')),
                    ],
                    onChanged: (val) => setState(() => _advertiserType = val),
                  ),
                  const SizedBox(height: 12),

                  DropdownButtonFormField<String>(
                    value: _selectedContactMethod,
                    decoration: _inputDec("طريقة التواصل"),
                    items: const [
                      DropdownMenuItem(value: 'whatsapp', child: Text('واتساب')),
                      DropdownMenuItem(value: 'call', child: Text('مكالمات')),
                      DropdownMenuItem(value: 'chat', child: Text('شات')),
                      DropdownMenuItem(value: 'all', child: Text('الكل')),
                    ],
                    onChanged: (value) => setState(() => _selectedContactMethod = value),
                  ),
                  const SizedBox(height: 12),

                  // Is Negotiable
                  DropdownButtonFormField<String>(
                    value: _isNegotiable,
                    decoration: _inputDec("قابل للتفاوض"),
                    items: const [
                      DropdownMenuItem(value: 'نعم', child: Text('نعم')),
                      DropdownMenuItem(value: 'لا', child: Text('لا')),
                    ],
                    onChanged: (val) => setState(() => _isNegotiable = val),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Apply Button
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF003366),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _apply,
              child: Text(
                _localized('تطبيق الفلتر'),
                style: TextStyle(
                    fontSize: 16,
                    color: Colors.white,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDec(String label) {
    return InputDecoration(
      labelText: _localized(label),
      border: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black, width: 1.2),
      ),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black54, width: 1.0),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Color(0xFF003366), width: 2.0),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    );
  }
}
