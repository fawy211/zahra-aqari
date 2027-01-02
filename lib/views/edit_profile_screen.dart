import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const EditProfileScreen({super.key, required this.userData});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _companyNameController;

  bool _isLoading = false;
  File? _selectedImageFile; // لتخزين الصورة المحلية المختارة
  String? _currentAvatarUrl; // رابط الصورة الحالي من قاعدة البيانات

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.userData['name'] ?? widget.userData['fullName'] ?? '',
    );
    _phoneController = TextEditingController(
      text: widget.userData['phone'] ?? widget.userData['phoneNumber'] ?? '',
    );
    _companyNameController = TextEditingController(
      text: widget.userData['company_name'] ??
          widget.userData['companyName'] ??
          '',
    );
    // جلب رابط الصورة الشخصية القديمة إن وجد
    final avatarValue = (widget.userData['avatar_path'] ??
            widget.userData['avatar_url'] ??
            widget.userData['image'])
        ?.toString();
    if (avatarValue != null && avatarValue.isNotEmpty) {
      _loadExistingAvatar(avatarValue);
    }
  }

  Future<void> _loadExistingAvatar(String avatarValue) async {
    if (avatarValue.startsWith('http')) {
      if (mounted) setState(() => _currentAvatarUrl = avatarValue);
      return;
    }
    try {
      final url = await Supabase.instance.client.storage
          .from('profile_images')
          .createSignedUrl(avatarValue, 3600);
      if (mounted) setState(() => _currentAvatarUrl = url);
    } catch (error) {
      debugPrint('تعذر تحميل صورة الحساب الحالية: $error');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _companyNameController.dispose();
    super.dispose();
  }

  // دالة اختيار الصورة من المعرض
  Future<void> _pickImage() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80, // ضغط بسيط للجودة لتسريع الرفع
      );
      if (pickedFile != null && mounted) {
        setState(() {
          _selectedImageFile = File(pickedFile.path);
        });
      }
    } catch (e) {
      debugPrint("خطأ في اختيار الصورة: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("تعذر اختيار الصورة. حاول مرة أخرى."),
        ),
      );
    }
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) return;

    final SupabaseClient supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب تسجيل الدخول قبل تعديل الملف الشخصي.'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    String? uploadedAvatarPath;
    try {
        String? avatarPath = widget.userData['avatar_path']?.toString();

        // إذا قام المستخدم باختيار صورة جديدة، نقوم برفعها لـ Supabase Storage أولاً
        if (_selectedImageFile != null) {
          final fileName =
              'avatar_${user.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final storagePath = 'avatars/$fileName';
          uploadedAvatarPath = storagePath;

          // الصور الشخصية محفوظة في مخزن خاص؛ نستخدم رابطاً مؤقتاً للمعاينة.
          final compressedImage =
              await FlutterImageCompress.compressWithFile(
            _selectedImageFile!.path,
            format: CompressFormat.jpeg,
            quality: 85,
          );
          if (compressedImage == null || compressedImage.isEmpty) {
            throw Exception('تعذر تجهيز صورة الحساب للرفع.');
          }

          await supabase.storage.from('profile_images').uploadBinary(
                storagePath,
                compressedImage,
                fileOptions: const FileOptions(
                  contentType: 'image/jpeg',
                  upsert: false,
                ),
              );

          avatarPath = storagePath;
          _currentAvatarUrl = await supabase.storage
              .from('profile_images')
              .createSignedUrl(storagePath, 3600);
        }

        final Map<String, dynamic> updateData = {
          'name': _nameController.text.trim(),
          'phone': _phoneController.text.trim(),
          if (avatarPath != null) 'avatar_path': avatarPath,
        };

        final profileTypes = [
          widget.userData['user_type'],
          widget.userData['account_type'],
          widget.userData['accountType'],
        ].map((value) => value?.toString().toLowerCase() ?? '').toSet();
        final existingCompanyName =
            (widget.userData['company_name'] ??
                    widget.userData['companyName'] ??
                    '')
                .toString()
                .trim();
        final isCompanyProfile = profileTypes.contains('company') ||
            profileTypes.contains('office') ||
            existingCompanyName.isNotEmpty;

        // إرسال القيمة حتى لو كانت فارغة يسمح بمسح اسم الشركة القديم.
        if (isCompanyProfile) {
          updateData['company_name'] = _companyNameController.text.trim();
        }

        // Upsert also repairs older accounts that authenticated successfully
        // but never received a profiles row during registration.
        final updatedProfile = await supabase
            .from('profiles')
            .upsert({
              ...updateData,
              'id': user.id,
              if (user.email != null) 'email': user.email,
            }, onConflict: 'id')
            .select('id')
            .maybeSingle();

        if (updatedProfile == null) {
          throw Exception('لم يتم العثور على ملف المستخدم لتحديثه.');
        }

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("تم التحديث بنجاح"),
            backgroundColor: Color(0xFF003366),
            behavior: SnackBarBehavior.floating,
          ),
        );

        Navigator.pop(context, true); // إرجاع true لتحديث الشاشة السابقة
      } catch (e) {
        debugPrint('تعذر حفظ تعديلات الملف الشخصي: $e');
        // حذف الصورة الجديدة فقط إذا فشل تحديث ملف المستخدم.
        if (uploadedAvatarPath != null) {
          try {
            await supabase.storage
                .from('profile_images')
                .remove([uploadedAvatarPath]);
          } catch (cleanupError) {
            debugPrint('تعذر تنظيف صورة الملف الشخصي: $cleanupError');
          }
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("تعذر حفظ التغييرات حالياً. تحقق من الاتصال وحاول مرة أخرى."),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ImageProvider<Object>? avatarImage = _selectedImageFile != null
        ? FileImage(_selectedImageFile!) as ImageProvider<Object>
        : (_currentAvatarUrl != null && _currentAvatarUrl!.isNotEmpty
            ? NetworkImage(_currentAvatarUrl!) as ImageProvider<Object>
            : null);
    final profileTypes = [
      widget.userData['user_type'],
      widget.userData['account_type'],
      widget.userData['accountType'],
    ].map((value) => value?.toString().toLowerCase() ?? '').toSet();
    final bool isCompany = profileTypes.contains('company') ||
        profileTypes.contains('office') ||
        (widget.userData['company_name'] != null &&
            widget.userData['company_name'].toString().trim().isNotEmpty) ||
        (widget.userData['companyName'] != null &&
            widget.userData['companyName'].toString().trim().isNotEmpty);
    final String accountTypeLabel = profileTypes.contains('company')
        ? 'شركة عقارية'
        : profileTypes.contains('office')
            ? 'مكتب عقاري'
            : 'مستخدم فرد';

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          "تعديل الملف الشخصي",
          style: TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF003366),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20.0),
          children: [
            // تصميم قسم صورة البروفايل الشخصي
            Center(
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.grey.shade200,
                    backgroundImage: avatarImage,
                    onBackgroundImageError: avatarImage == null
                        ? null
                        : (_, __) {
                            if (mounted && _currentAvatarUrl != null) {
                              setState(() => _currentAvatarUrl = null);
                            }
                          },
                    child: (_selectedImageFile == null &&
                            (_currentAvatarUrl == null ||
                                _currentAvatarUrl!.isEmpty))
                        ? const Icon(Icons.person, size: 50, color: Colors.grey)
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: InkWell(
                      onTap: _pickImage,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFF003366),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "اضغط على أيقونة الكاميرا لتغيير صورة الملف الشخصي (اختياري)",
              style: TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            _buildTextField(
              controller: _nameController,
              label: "الاسم الكامل",
              icon: Icons.person_outline_rounded,
              validator: (v) => v == null || v.trim().isEmpty
                  ? 'لا يمكن ترك الاسم فارغاً'
                  : null,
            ),
            const SizedBox(height: 16),
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'نوع الحساب',
                prefixIcon: const Icon(Icons.badge_outlined,
                    color: Color(0xFF003366)),
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
              ),
              child: Text(accountTypeLabel,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (isCompany) ...[
              const SizedBox(height: 16),
              _buildTextField(
                controller: _companyNameController,
                label: profileTypes.contains('office')
                    ? "اسم المكتب العقاري"
                    : "اسم الشركة العقارية",
                icon: Icons.business_outlined,
                // Organization details are optional; only name, email and
                // phone are core profile fields.
              ),
            ],
            const SizedBox(height: 16),
            _buildTextField(
              controller: _phoneController,
              label: "رقم الهاتف",
              icon: Icons.phone_outlined,
              type: TextInputType.phone,
              validator: (v) {
                final phone = (v ?? '').trim();
                if (phone.isEmpty) return 'يرجى إدخال رقم الهاتف';
                if (phone.replaceAll(RegExp(r'[^0-9+]'), '').length < 8) {
                  return 'يرجى إدخال رقم هاتف صحيح';
                }
                return null;
              },
            ),
            const SizedBox(height: 32),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003366),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                onPressed: _isLoading ? null : _saveData,
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Text(
                        "حفظ التغييرات",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType type = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: type,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.grey, fontSize: 14),
        prefixIcon: Icon(icon, color: const Color(0xFF003366)),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF003366), width: 1.5),
        ),
      ),
      validator: validator,
    );
  }
}
