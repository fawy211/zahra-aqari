import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart' as intl;

import 'package:aqari_app/widgets/header_widget.dart';
import 'package:aqari_app/widgets/property_card.dart';
import 'package:aqari_app/models/property_models.dart';
import 'package:aqari_app/views/property_details_screen.dart';
import 'package:aqari_app/views/favorites_view.dart';
import 'package:aqari_app/views/profile_screen.dart';
import 'package:aqari_app/features/property/screens/add_property_screen.dart';
import 'package:aqari_app/features/property/config/app_config.dart';
import 'package:aqari_app/utils/constants_data.dart';
import 'package:aqari_app/views/filter_bottom_sheet.dart';
import 'package:aqari_app/utils/property_mapper.dart';

// -----------------------------------------------------------------------------
// تعريف كلاس لتمرير الفلاتر وترتيب البحث
// -----------------------------------------------------------------------------
class FilterParams {
  final Map<String, dynamic> advancedFilters;
  final String sortFilter;

  const FilterParams({
    required this.advancedFilters,
    required this.sortFilter,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FilterParams &&
          runtimeType == other.runtimeType &&
          sortFilter == other.sortFilter &&
          _mapEquals(advancedFilters, other.advancedFilters);

  @override
  int get hashCode {
    final entries = advancedFilters.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    return Object.hash(
      sortFilter,
      Object.hashAll(entries.map((entry) => Object.hash(entry.key, entry.value))),
    );
  }

  bool _mapEquals(Map map1, Map map2) {
    if (map1.length != map2.length) return false;
    for (var key in map1.keys) {
      if (!map2.containsKey(key) || map2[key] != map1[key]) return false;
    }
    return true;
  }
}

// -----------------------------------------------------------------------------
// مزود البيانات المحدث للفلترة من سيرفر Supabase
// -----------------------------------------------------------------------------
final filteredPropertiesProvider = FutureProvider.autoDispose
    .family<List<PropertyModel>, FilterParams>((ref, params) async {
  final supabase = Supabase.instance.client;

  // الواجهة العامة تعرض الإعلانات الموثقة فقط
  var query = supabase.from('properties').select('*').eq('status', 'verified');
  // استبعاد الإعلانات التي انتهت صلاحيتها من نتائج البحث والفلاتر أيضًا.
  query = query.or('expires_at.is.null,expires_at.gt.${DateTime.now().toUtc().toIso8601String()}');
  final filters = params.advancedFilters;

  // Use actual database columns and tolerate legacy governorate/category values.
  final selectedGov = filters['gov']?.toString().trim() ?? '';
  if (selectedGov.isNotEmpty) {
    final govName = ConstantsData.governorates[selectedGov];
    final govCodes = ConstantsData.governorates.entries
        .where((entry) => entry.value == selectedGov)
        .map((entry) => entry.key)
        .toList();
    query = query.inFilter('gov', {
      selectedGov,
      if (govName != null) govName,
      if (govCodes.isNotEmpty) govCodes.first,
    }.toList());
  }

  final selectedCategory = filters['category']?.toString().trim() ?? '';
  if (selectedCategory.isNotEmpty) {
    final categoryName = AppConfig.mainCategories[selectedCategory];
    final categoryCodes = AppConfig.mainCategories.entries
        .where((entry) => entry.value == selectedCategory)
        .map((entry) => entry.key)
        .toList();
    query = query.inFilter('category', {
      selectedCategory,
      if (categoryName != null) categoryName,
      if (categoryCodes.isNotEmpty) categoryCodes.first,
    }.toList());
  }

  final selectedType = filters['type']?.toString().trim() ?? '';
  if (selectedType.isNotEmpty) {
    query = query.eq('type', selectedType);
  }

  // Extended property fields are stored in JSON metadata, not top-level columns.
  final selectedRooms = filters['rooms']?.toString().trim() ?? '';
  if (selectedRooms.isNotEmpty) {
    query = query.contains('metadata', {'rooms': selectedRooms});
  }

  final selectedFloors = filters['floor'];
  final floorValues = selectedFloors is List
      ? selectedFloors.map((value) => value.toString().trim()).where((value) => value.isNotEmpty)
      : (selectedFloors == null || selectedFloors.toString().trim().isEmpty
          ? const <String>[]
          : <String>[selectedFloors.toString().trim()]);
  if (floorValues.isNotEmpty) {
    query = query.contains('metadata', {'floor': floorValues.toList()});
  }
  final floorOverTen = filters['floor_over_10']?.toString().trim() ?? '';
  if (floorValues.contains('more_than_10') && floorOverTen.isNotEmpty) {
    final floorNumber = int.tryParse(floorOverTen);
    if (floorNumber != null && floorNumber > 10) {
      query = query.contains('metadata', {'floor_over_10': floorNumber});
    }
  }

  final selectedUtilities = filters['utilities'];
  if (selectedUtilities is List && selectedUtilities.isNotEmpty) {
    final values = selectedUtilities.map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty).toList();
    if (values.isNotEmpty) query = query.contains('metadata', {'utilities': values});
  }
  for (final field in const ['agricultural_activity', 'soil_type', 'irrigation_system']) {
    final value = filters[field]?.toString().trim() ?? '';
    if (value.isNotEmpty) query = query.contains('metadata', {field: value});
  }
  final selectedAreaUnit = filters['area_unit']?.toString().trim() ?? '';
  if (selectedAreaUnit.isNotEmpty) {
    query = query.contains('metadata', {'area_unit': selectedAreaUnit});
  }
  final selectedContactMethod = filters['contact_method']?.toString().trim() ?? '';
  if (selectedContactMethod.isNotEmpty) {
    query = query.contains('metadata', {'contact_method': selectedContactMethod});
  }
  final selectedStreet = filters['street']?.toString().trim() ?? '';
  if (selectedStreet.isNotEmpty) query = query.ilike('street', '%$selectedStreet%');
  final keyword = filters['keyword']?.toString().trim() ?? '';
  if (keyword.isNotEmpty) query = query.ilike('title', '%$keyword%');

  final selectedAmenities = filters['amenities'];
  if (selectedAmenities is List && selectedAmenities.isNotEmpty) {
    final values = selectedAmenities.map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty).toList();
    if (values.isNotEmpty) query = query.contains('metadata', {'amenties': values});
  }

  // Database rows may use legacy English finishing values.
  final selectedFinishing = filters['finishing']?.toString().trim() ?? '';
  if (selectedFinishing.isNotEmpty) {
    const finishingAliases = <String, List<String>>{
      'متشطب': ['finished'],
      'نصف تشطيب': ['semi_finished'],
      'محارة وحلوق': ['core_shell'],
      'على المحارة': ['core_shell'],
      'بدون تشطيب': ['unfinished'],
      'لوكس': ['lux'],
      'سوبر لوكس': ['super_lux'],
      'الترا سوبر لوكس': ['ultra_super_lux'],
    };
    query = query.inFilter('finishing', {
      selectedFinishing,
      ...(finishingAliases[selectedFinishing] ?? const <String>[]),
    }.toList());
  }

  final selectedCity = filters['city']?.toString().trim() ?? '';
  if (selectedCity.isNotEmpty) {
    query = query.ilike('city', '%$selectedCity%');
  }

  if (filters['min_price'] != null &&
      filters['min_price'].toString().isNotEmpty) {
    final minPrice = double.tryParse(filters['min_price'].toString());
    if (minPrice != null) query = query.gte('price', minPrice);
  }

  if (filters['max_price'] != null &&
      filters['max_price'].toString().isNotEmpty) {
    final maxPrice = double.tryParse(filters['max_price'].toString());
    if (maxPrice != null) query = query.lte('price', maxPrice);
  }

  if (filters['min_area'] != null &&
      filters['min_area'].toString().isNotEmpty) {
    final minArea = double.tryParse(filters['min_area'].toString());
    if (minArea != null) query = query.gte('area', minArea);
  }

  if (filters['max_area'] != null &&
      filters['max_area'].toString().isNotEmpty) {
    final maxArea = double.tryParse(filters['max_area'].toString());
    if (maxArea != null) query = query.lte('area', maxArea);
  }

  if (filters['advertiser_type'] != null &&
      filters['advertiser_type'].toString().isNotEmpty) {
    query = query.eq('advertiser_type', filters['advertiser_type']);
  }

  if (filters['is_negotiable'] != null &&
      filters['is_negotiable'].toString().isNotEmpty) {
    final value = filters['is_negotiable'].toString().toLowerCase();
    final isNegotiable =
        value == 'نعم' || value == 'true' || value == 'yes' || value == '1';
    query = query.eq('is_negotiable', isNegotiable);
  }

  final sortOptions = <String, (String, bool)>{
    'الأحدث': ('created_at', false),
    'الأقدم': ('created_at', true),
    'السعر الأقل': ('price', true),
    'السعر الأعلى': ('price', false),
    'المساحة الأصغر': ('area', true),
    'المساحة الأكبر': ('area', false),
  };
  final sort = sortOptions[params.sortFilter] ?? sortOptions['الأحدث']!;
  final orderedQuery = query.order(sort.$1, ascending: sort.$2);

  final response = await orderedQuery.limit(100);
  return (response as List).map((doc) => PropertyModel.fromMap(doc)).toList();
});

// -----------------------------------------------------------------------------
// الشاشة الرئيسية
// -----------------------------------------------------------------------------
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;
  String _selectedFilter = 'الأحدث';
  Map<String, dynamic> _advancedFilters = {};

  void _openFilterBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: PropertyFilterBottomSheet(
          initialFilters: _advancedFilters,
          onApplyFilters: (filters) {
            setState(() {
              _advancedFilters = filters;
            });
          },
        ),
      ),
    );
  }

  void _clearFilters() {
    setState(() {
      // Replace the map instead of mutating it: FilterParams uses its contents
      // for Riverpod family equality and hashing.
      _advancedFilters = {};
    });
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final List<Widget> screens = [
      _buildHomeBody(),
      FavoritesView(),
      const SizedBox.shrink(),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: _currentIndex == 0
          ? PreferredSize(
              preferredSize: Size.fromHeight(110),
              child: HeaderWidget(),
            )
          : null,
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) {
            if (index == 2) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
              return;
            }
            setState(() => _currentIndex = index);
          },
          selectedItemColor: theme.colorScheme.primary,
          unselectedItemColor: theme.colorScheme.onSurfaceVariant,
          backgroundColor: theme.colorScheme.surface,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          items: [
            BottomNavigationBarItem(
                icon: const Icon(Icons.home_rounded), label: isArabic ? 'الرئيسية' : 'Home'),
            BottomNavigationBarItem(
                icon: const Icon(Icons.favorite_rounded), label: isArabic ? 'المفضلة' : 'Favorites'),
            BottomNavigationBarItem(
                icon: const Icon(Icons.person_rounded), label: isArabic ? 'حسابي' : 'Profile'),
          ],
        ),
      ),
      floatingActionButton: _currentIndex == 0
          ? FloatingActionButton.extended(
              backgroundColor: theme.colorScheme.primary,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddPropertyScreen()),
                );
              },
              icon: const Icon(Icons.add, color: Colors.white),
              label: Text(
                isArabic ? 'إضافة إعلان' : 'Post an Ad',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildHomeBody() {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final filterParams = FilterParams(
      advancedFilters: _advancedFilters,
      sortFilter: _selectedFilter,
    );

    final propertyAsyncValue =
        ref.watch(filteredPropertiesProvider(filterParams));

    return Column(
      children: [
        _buildFilterHeader(),
        Expanded(
          child: propertyAsyncValue.when(
            data: (filteredProperties) {
              if (filteredProperties.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.search_off_rounded,
                          size: 64, color: Colors.grey),
                      const SizedBox(height: 12),
                      Text(
                        isArabic
                            ? 'لا توجد عقارات مطابقة للبحث حالياً'
                            : 'No properties match your search right now',
                        style: TextStyle(
                            color: Colors.grey,
                            fontSize: 15,
                            fontWeight: FontWeight.w500),
                      ),
                      if (_advancedFilters.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _clearFilters,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(isArabic ? 'إلغاء الفلاتر وعرض الكل' : 'Clear filters and show all'),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF003366),
                          ),
                        ),
                      ]
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 80),
                itemCount: filteredProperties.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _buildAdBannerSection();

                  final property = filteredProperties[index - 1];
                  final storedAreaUnit = property.metadata['area_unit']?.toString().trim();
                  final isAgricultural = property.categoryCode == 'agricultural' ||
                      property.categoryCode.toString().contains('زراعي');
                  final areaUnit = storedAreaUnit?.isNotEmpty == true
                      ? storedAreaUnit!
                      : (isAgricultural ? 'فدان' : 'م²');
                  final formattedPrice = intl.NumberFormat('#,###', 'en_US')
                      .format(property.price);

                  return GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DetailsScreen(property: property),
                      ),
                    ),
                    child: PropertyCard(
                      title: property.title,
                      price: "$formattedPrice ج.م",
                      location: [
                        PropertyMapper.displayFieldValue(
                            'governorate', property.gov),
                        PropertyMapper.displayValue(property.city),
                      ].where((value) => value.trim().isNotEmpty).join(' - '),
                      area: property.area > 0
                          ? property.area.toStringAsFixed(0)
                          : property.metadata['المساحة']?.toString() ?? '0',
                      areaUnit: areaUnit,
                      type: PropertyMapper.displayValue(property.categoryCode),
                      features: _extractFeatures(property),
                      imageUrl: property.images.isNotEmpty
                          ? property.images.first
                          : null,
                    ),
                  );
                },
              );
            },
            loading: () => const Center(
              child: CircularProgressIndicator(color: Color(0xFF003366)),
            ),
            error: (err, stack) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: Colors.redAccent,
                      size: 42,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isArabic
                          ? 'تعذر تحميل العقارات. تحقق من اتصالك وحاول مرة أخرى.'
                          : 'Could not load properties. Check your connection and try again.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        ref.invalidate(
                          filteredPropertiesProvider(filterParams),
                        );
                      },
                      icon: const Icon(Icons.refresh),
                      label: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterHeader() {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final int activeFiltersCount = _advancedFilters.values.where((value) {
      if (value == null) return false;
      if (value is List) return value.isNotEmpty;
      return value.toString().trim().isNotEmpty;
    }).length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF003366)),
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.surface,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedFilter,
                  isExpanded: true,
                  icon: Icon(Icons.sort, color: Theme.of(context).colorScheme.primary),
                  items: [
                    DropdownMenuItem(value: 'الأحدث', child: Text(isArabic ? 'الأحدث' : 'Newest')),
                    DropdownMenuItem(value: 'الأقدم', child: Text(isArabic ? 'الأقدم' : 'Oldest')),
                    DropdownMenuItem(value: 'السعر الأقل', child: Text(isArabic ? 'السعر الأقل' : 'Lowest price')),
                    DropdownMenuItem(value: 'السعر الأعلى', child: Text(isArabic ? 'السعر الأعلى' : 'Highest price')),
                    DropdownMenuItem(value: 'المساحة الأصغر', child: Text(isArabic ? 'المساحة الأصغر' : 'Smallest area')),
                    DropdownMenuItem(value: 'المساحة الأكبر', child: Text(isArabic ? 'المساحة الأكبر' : 'Largest area')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _selectedFilter = value);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: _openFilterBottomSheet,
            icon: const Icon(Icons.tune_rounded, size: 19),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(isArabic ? 'الفلاتر' : 'Filters'),
                if (activeFiltersCount > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF003366),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$activeFiltersCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(color: Theme.of(context).colorScheme.primary),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdBannerSection() {
    return Container(
      height: 100,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF003366), Color(0xFF004080)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF003366).withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: Text(
          Localizations.localeOf(context).languageCode == 'ar'
              ? 'إعلان مميز لشركاء زهرة'
              : 'Featured ad for Zahra partners',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  List<String> _extractFeatures(PropertyModel property) {
    List<String> features = [];

    final rooms = property.metadata['عدد الغرف'] ??
        property.metadata['rooms'] ??
        property.metadata['عدد_الغرف'];
    if (rooms != null && rooms.toString().trim().isNotEmpty) {
      final roomLabel = Localizations.localeOf(context).languageCode == 'ar' ? 'غرف' : 'rooms';
      features.add('${PropertyMapper.displayValue(rooms)} $roomLabel');
    }

    final furnished = property.metadata['مفروش'] ?? property.metadata['is_furnished'];
    if (PropertyMapper.displayValue(furnished) == 'نعم') {
      features.add(Localizations.localeOf(context).languageCode == 'ar' ? 'مفروش' : 'Furnished');
    }

    return features;
  }
}
