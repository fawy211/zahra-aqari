import 'package:flutter/foundation.dart';
import 'package:aqari_app/models/Office_Model.dart';
import 'package:aqari_app/services/Office_Service.dart';
import 'dart:async'; // نحتاجها لإدارة الـ StreamSubscription

class OfficeProvider with ChangeNotifier {
  final OfficeService _officeService = OfficeService();

  List<OfficeModel> _offices = [];
  bool _isLoading = false;
  String? _error;

  StreamSubscription<List<OfficeModel>>? _officesSubscription;
  bool _isDisposed = false;
  int _fetchRequestId = 0;

  List<OfficeModel> get offices => _offices;
  bool get isLoading => _isLoading;
  String? get error => _error;

  OfficeProvider() {
    // جلب المكاتب تلقائياً عند إنشاء الـ Provider
    fetchOffices();
  }

  // الاستماع للـ Stream وتحديث الحالة فوراً مع منع تكرار الاتصالات
  Future<void> fetchOffices() async {
    if (_isDisposed) return;
    final requestId = ++_fetchRequestId;
    _isLoading = true;
    _error = null;
    notifyListeners();

    // انتظر إلغاء الاشتراك السابق حتى لا تتراكم طلبات التحديث.
    await _officesSubscription?.cancel();
    if (_isDisposed || requestId != _fetchRequestId) return;

    try {
      _officesSubscription = _officeService.getOffices().listen(
        (officesList) {
          if (_isDisposed || requestId != _fetchRequestId) return;
          _offices = officesList;
          _isLoading = false;
          _error = null;
          notifyListeners();
        },
        onError: (Object error) {
          if (_isDisposed || requestId != _fetchRequestId) return;
          debugPrint('تعذر تحميل دليل المكاتب: $error');
          _error = 'تعذر تحميل المكاتب حالياً. حاول مرة أخرى.';
          _isLoading = false;
          notifyListeners();
        },
      );
    } catch (error) {
      debugPrint('تعذر بدء تحميل دليل المكاتب: $error');
      if (_isDisposed || requestId != _fetchRequestId) return;
      _error = 'تعذر تحميل المكاتب حالياً. حاول مرة أخرى.';
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    // إلغاء الاشتراك عندما يتم تدمير الـ Provider لحماية الذاكرة
    _isDisposed = true;
    _fetchRequestId++;
    _officesSubscription?.cancel();
    super.dispose();
  }
}
