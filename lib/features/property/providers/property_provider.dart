import 'dart:io' as io;

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_compress/video_compress.dart';
import '../../../models/property_models.dart';

// حالة الجلب (State)
class PropertyState {
  final List<PropertyModel> properties;
  final bool isLoading;
  final int page;
  final bool hasMore;
  final String? errorMessage;

  PropertyState({
    required this.properties,
    required this.isLoading,
    this.page = 0,
    this.hasMore = true,
    this.errorMessage,
  });

  PropertyState copyWith({
    List<PropertyModel>? properties,
    bool? isLoading,
    int? page,
    bool? hasMore,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PropertyState(
      properties: properties ?? this.properties,
      isLoading: isLoading ?? this.isLoading,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

// مُدير الحالة (Notifier)
class PropertyNotifier extends StateNotifier<PropertyState> {
  PropertyNotifier() : super(PropertyState(properties: [], isLoading: false)) {
    fetchMore();
  }

  final int limit = 10;

  Future<void> fetchMore() async {
    if (state.isLoading || !state.hasMore) return;

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final supabase = Supabase.instance.client;
      final int from = state.page * limit;
      final int to = from + limit - 1;

      final response = await supabase
          .from('properties')
          .select()
          // القوائم العامة تعرض الإعلانات الموثقة فقط
          .eq('status', 'verified')
          .or('expires_at.is.null,expires_at.gt.${DateTime.now().toUtc().toIso8601String()}')
          .order('created_at', ascending: false)
          .range(from, to);

      final List<dynamic> data = response as List<dynamic>;

      if (data.isEmpty) {
        state = state.copyWith(isLoading: false, hasMore: false, clearError: true);
        return;
      }

      final newProperties = data
          .map((item) => PropertyModel.fromMap(item as Map<String, dynamic>,
              id: item['id']?.toString()))
          .toList();

      state = state.copyWith(
        properties: [...state.properties, ...newProperties],
        isLoading: false,
        page: state.page + 1,
        hasMore: data.length == limit,
      );
    } catch (e) {
      debugPrint("خطأ في جلب تفاصيل العقارات: $e");
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل العقارات. حاول مرة أخرى.',
      );
    }
  }

  Future<void> retryFetch() async {
    if (state.isLoading) return;
    await fetchMore();
  }

  Future<bool> addProperty(
      PropertyModel property, List<String> imagePaths) async {
    final List<String> uploadedImagePaths = [];
    String? uploadedVideoPath;
    bool propertyInserted = false;
    try {
      final supabase = Supabase.instance.client;
      final authUser = supabase.auth.currentUser;
      if (authUser == null) {
        debugPrint("لا يمكن نشر عقار بدون تسجيل الدخول");
        return false;
      }

      // عقارات الشركة لا تُضاف لمجرد تمرير companyId من الواجهة:
      // يجب أن يكون المستخدم عضواً في مساحة عمل الشركة وممنوحاً صلاحية الإضافة.
      final companyId = property.companyId?.trim();
      if (companyId != null && companyId.isNotEmpty) {
        final workspace = await supabase
            .from('workspaces')
            .select('id')
            .eq('company_id', companyId)
            .eq('workspace_type', 'company')
            .maybeSingle();

        if (workspace == null) {
          throw Exception('لم يتم العثور على مساحة عمل الشركة');
        }

        final membership = await supabase
            .from('workspace_members')
            .select('role, status, permissions')
            .eq('workspace_id', workspace['id'])
            .eq('user_id', authUser.id)
            .maybeSingle();

        if (membership == null ||
            membership['status']?.toString().toLowerCase() != 'active') {
          throw Exception('عضويتك في مساحة عمل الشركة غير نشطة');
        }

        final role = membership['role']?.toString().toLowerCase();
        final rawPermissions = membership['permissions'];
        final permissions = rawPermissions is Map
            ? Map<String, dynamic>.from(rawPermissions)
            : <String, dynamic>{};
        final canAddProperties = role == 'owner' ||
            permissions['can_add_properties'] == true;

        if (!canAddProperties) {
          throw Exception('ليس لديك صلاحية إضافة عقارات باسم الشركة');
        }
      }

      final userFolder = authUser.id;
      List<String> uploadedImageUrls = [];
      String uploadedVideoUrl = '';

      // 1. رفع الصور إلى Bucket الخاص بالصور (property_images)
      for (String path in imagePaths) {
        final String fileName =
            '$userFolder/images/${DateTime.now().microsecondsSinceEpoch}_${path.split('/').last}';

        if (kIsWeb) {
          final bytes = await XFile(path).readAsBytes();
          if (bytes.isEmpty) throw Exception('ملف صورة فارغ أو غير صالح');
          await supabase.storage
              .from('property_images')
              .uploadBinary(fileName, bytes)
              .timeout(const Duration(seconds: 90));
        } else {
          final io.File file = io.File(path);
          if (!await file.exists() || await file.length() == 0) {
            throw Exception('ملف الصورة غير موجود أو فارغ');
          }
          await supabase.storage
              .from('property_images')
              .upload(fileName, file)
              .timeout(const Duration(seconds: 90));
        }

        uploadedImagePaths.add(fileName);
        final String downloadUrl =
            supabase.storage.from('property_images').getPublicUrl(fileName);
        uploadedImageUrls.add(downloadUrl);
      }

      // 2. معالجة ورفع الفيديو إلى Bucket الخاص بالفيديوهات (property_Videos) مع حماية الواجهة من التهنيج
      Map<String, dynamic> propertyMap = property.toMap();
      String localVideoPath = propertyMap['video'] ?? '';

      if (localVideoPath.isNotEmpty && !localVideoPath.startsWith('http')) {
        if (kIsWeb) {
          final String videoName =
              '$userFolder/videos/${DateTime.now().microsecondsSinceEpoch}_video.mp4';
          final bytes = await XFile(localVideoPath).readAsBytes();
          await supabase.storage
              .from('property_Videos')
              .uploadBinary(videoName, bytes)
              .timeout(const Duration(seconds: 120));
          uploadedVideoPath = videoName;
          uploadedVideoUrl =
              supabase.storage.from('property_Videos').getPublicUrl(videoName);
        } else {
          final io.File videoFile = io.File(localVideoPath);

          // استخدام Isolates أو تشغيل الضغط في الخلفية لمنع تجميد الشاشة
          MediaInfo? mediaInfo;
          try {
            // Compression plugins can stall on unsupported codecs or large files.
            // Bound the wait and fall back to the original video instead of
            // leaving the add-listing screen in a permanent loading state.
            mediaInfo = await VideoCompress.compressVideo(
              videoFile.path,
              quality: VideoQuality.MediumQuality,
              deleteOrigin: false,
              includeAudio: true,
            ).timeout(const Duration(seconds: 60));
          } catch (compressError) {
            debugPrint(
                "فشل أو تجاوز ضغط الفيديو المهلة؛ سيتم رفع الملف الأصلي: $compressError");
          }

          final io.File fileToUpload =
              (mediaInfo != null && mediaInfo.file != null)
                  ? mediaInfo.file!
                  : videoFile;

          final String videoName =
              '$userFolder/videos/${DateTime.now().microsecondsSinceEpoch}_video.mp4';

          await supabase.storage
              .from('property_Videos')
              .upload(videoName, fileToUpload)
              .timeout(const Duration(seconds: 120));
          uploadedVideoPath = videoName;

          uploadedVideoUrl =
              supabase.storage.from('property_Videos').getPublicUrl(videoName);

          try {
            await VideoCompress.deleteAllCache();
          } catch (_) {}
        }
      } else {
        uploadedVideoUrl = localVideoPath;
      }

      // 3. تجهيز البيانات النهائية للرفع وضبط الـ owner_id
      propertyMap['owner_id'] = authUser.id;
      // لا يحدد العميل حالة اعتماد الإعلان أو يمنحه التمييز عند الإنشاء.
      propertyMap['status'] = 'pending';
      propertyMap['is_featured'] = false;
      propertyMap['is_reported'] = false;
      propertyMap['report_count'] = 0;
      // لا نسمح بتمرير تواريخ صلاحية أو تحديث أو تمييز من كائن العميل.
      // يبدأ الإعلان الجديد بمدة الصلاحية التي تحددها الإدارة بعد المراجعة.
      propertyMap.remove('expires_at');
      propertyMap.remove('featured_until');
      propertyMap.remove('last_refreshed');
      propertyMap['images'] = uploadedImageUrls;
      propertyMap['video'] = uploadedVideoUrl;
      propertyMap['created_at'] = DateTime.now().toIso8601String();

      propertyMap.remove('id');

      final insertedData = await supabase
          .from('properties')
          .insert(propertyMap)
          .select()
          .single();
      propertyInserted = true;

      PropertyModel createdProperty = PropertyModel.fromMap(
        insertedData,
        id: insertedData['id']?.toString(),
      );

      // لا نضيف الإعلان المحلي إلى قائمة المستخدمين العامة إلا إذا كان موثقاً.
      // الإعلان الجديد يكون pending، ويظهر بعد موافقة الإدارة وجلب القائمة مجدداً.
      if (createdProperty.status == 'verified') {
        state = state.copyWith(
          properties: [createdProperty, ...state.properties],
        );
      }

      return true;
    } catch (e, stackTrace) {
      // إذا فشل إنشاء سجل العقار، ننظف الوسائط التي رفعناها في هذه المحاولة.
      // لا نحذفها إذا كان السجل قد أُنشئ بالفعل.
      if (!propertyInserted) {
        try {
          final storage = Supabase.instance.client.storage;
          if (uploadedImagePaths.isNotEmpty) {
            await storage.from('property_images').remove(uploadedImagePaths);
          }
          if (uploadedVideoPath != null) {
            await storage.from('property_Videos').remove([uploadedVideoPath]);
          }
        } catch (cleanupError) {
          debugPrint("تعذر تنظيف بعض الملفات المرفوعة: $cleanupError");
        }
      }
      debugPrint("========== خطأ في إضافة ونشر العقار ==========");
      debugPrint(e.toString());
      debugPrint("Stack trace: $stackTrace");
      debugPrint("========================================");
      return false;
    }
  }
}

final propertyProvider = StateNotifierProvider<PropertyNotifier, PropertyState>(
  (ref) => PropertyNotifier(),
);
