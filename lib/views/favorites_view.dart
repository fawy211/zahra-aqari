import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/favorite_service.dart';
import 'package:aqari_app/views/property_details_screen.dart';
import 'package:aqari_app/models/property_models.dart';
import 'package:aqari_app/widgets/login_required_view.dart';

class FavoritesView extends StatelessWidget {
  final FavoriteService _service = FavoriteService();

  FavoritesView({super.key});

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    if (Supabase.instance.client.auth.currentUser == null) {
      return const LoginRequiredView(
        message: isArabic
            ? 'سجّل الدخول لحفظ العقارات ومشاهدة قائمتك المفضلة.'
            : 'Sign in to save properties and view your favorites.',
      );
    }
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          isArabic ? 'عقاراتي المفضلة' : 'My favorites',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _service.getFavorites(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: theme.colorScheme.primary),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 42),
                    const SizedBox(height: 12),
                    Text(
                      isArabic
                          ? 'تعذر تحميل المفضلة. تحقق من اتصالك وحاول مرة أخرى.'
                          : 'Could not load favorites. Check your connection and try again.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.favorite_border_rounded,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isArabic ? 'لا توجد عقارات في المفضلة' : 'No favorite properties yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isArabic
                          ? 'العقارات التي ستعجبك وتحفظها ستظهر هنا'
                          : 'Properties you save will appear here',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            );
          }

          final favDocs = snapshot.data!;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: favDocs.length,
            itemBuilder: (context, index) {
              final favData = favDocs[index];
              final propertyId =
                  (favData['property_id'] ?? favData['propertyId'])?.toString();

              // تجاهل سجلات المفضلة غير المكتملة قبل إنشاء الاستعلام أو المفتاح.
              if (propertyId == null || propertyId.trim().isEmpty) {
                return const SizedBox.shrink();
              }

              return FutureBuilder<Map<String, dynamic>?>(
                future: Supabase.instance.client
                    .from('properties')
                    .select()
                    .eq('id', propertyId)
                    .maybeSingle(),
                builder: (context, propertySnapshot) {
                  if (propertySnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return Container(
                      height: 90,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF003366),
                          ),
                        ),
                      ),
                    );
                  }

                  if (propertySnapshot.hasError) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Text(
                        isArabic
                            ? 'تعذر تحميل بيانات أحد العقارات المحفوظة'
                            : 'Could not load a saved property',
                        style: TextStyle(color: Colors.grey),
                      ),
                    );
                  }

                  if (!propertySnapshot.hasData ||
                      propertySnapshot.data == null) {
                    return const SizedBox.shrink();
                  }

                  final propData = propertySnapshot.data!;
                  // PropertyModel.fromMap now expects a single map argument;
                  // include the id in the map so the model can read it.
                  final mergedData = Map<String, dynamic>.from(propData);
                  mergedData['id'] = propertyId;
                  final property = PropertyModel.fromMap(mergedData);
                  final rawImages = propData['images'];
                  final String imageUrl = rawImages is List &&
                          rawImages.isNotEmpty
                      ? rawImages.first.toString()
                      : (propData['imageUrl'] ?? propData['image'] ?? '')
                          .toString();

                  return Dismissible(
                    key: Key(propertyId),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    confirmDismiss: (direction) async {
                      try {
                        await _service.toggleFavorite(propertyId);
                        return true;
                      } catch (error) {
                        if (!context.mounted) return false;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              isArabic
                                  ? 'تعذر إزالة العقار من المفضلة. حاول مرة أخرى.'
                                  : 'Could not remove this property. Please try again.',
                            ),
                          ),
                        );
                        return false;
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                        border: Border.all(color: Colors.grey.shade100),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DetailsScreen(property: property),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: imageUrl.isNotEmpty
                                      ? Image.network(
                                          imageUrl,
                                          width: 75,
                                          height: 75,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (context, error, stack) =>
                                                  Container(
                                            width: 75,
                                            height: 75,
                                            color: Colors.grey[100],
                                            child: const Icon(
                                              Icons.broken_image,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        )
                                      : Container(
                                          width: 75,
                                          height: 75,
                                          color: Colors.grey[100],
                                          child: const Icon(
                                            Icons.home_work_outlined,
                                            color: Colors.grey,
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        property.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Color(0xFF003366),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        "${property.price} ج.م",
                                        style: const TextStyle(
                                          color: Colors.green,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.favorite_rounded,
                                    color: Colors.redAccent,
                                  ),
                                  onPressed: () async {
                                    try {
                                      await _service.toggleFavorite(propertyId);
                                    } catch (error) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'تعذر تحديث المفضلة: $error',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
