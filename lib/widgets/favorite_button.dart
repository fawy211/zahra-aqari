import 'package:flutter/material.dart';
import '../services/favorite_service.dart';

class FavoriteButton extends StatefulWidget {
  final String propertyId;

  const FavoriteButton({super.key, required this.propertyId});

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  final FavoriteService _favoriteService = FavoriteService();
  late Stream<bool> _favoriteStream;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _favoriteStream = _favoriteService.isFavorite(widget.propertyId);
  }

  @override
  void didUpdateWidget(covariant FavoriteButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.propertyId != widget.propertyId) {
      _favoriteStream = _favoriteService.isFavorite(widget.propertyId);
    }
  }

  Future<void> _toggleFavorite() async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);

    try {
      await _favoriteService.toggleFavorite(widget.propertyId);
    } catch (error) {
      if (!mounted) return;
      final isSignedOut = _favoriteService.isSignedOut;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSignedOut
                ? 'سجّل الدخول أولاً لاستخدام المفضلة.'
                : 'تعذر تحديث المفضلة. حاول مرة أخرى.',
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _favoriteStream,
      builder: (context, snapshot) {
        final isFavorite = snapshot.data ?? false;

        return IconButton(
          tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
          onPressed: _isUpdating ? null : _toggleFavorite,
          icon: _isUpdating
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isFavorite ? Colors.red : Colors.grey,
                ),
        );
      },
    );
  }
}
