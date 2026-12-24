import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../../widgets/point_apple_icon.dart';
import '../../../widgets/purchase_feedback.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import '../../../services/storage_service.dart';

/// استوديو خلفيات محادثات المجموعات — نفس موضوعات الغرف لكن يُطبَّق
/// على chatRooms/{roomId}.wallpaperUrl بدل خلفية الغرفة الصوتية.
class ChatStudioSheet extends StatefulWidget {
  final String roomId;
  const ChatStudioSheet({super.key, required this.roomId});

  static Future<void> show(BuildContext context, String roomId) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatStudioSheet(roomId: roomId),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<ChatStudioSheet> createState() => _ChatStudioSheetState();
}

class _ChatStudioSheetState extends State<ChatStudioSheet>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');
  final ImagePicker _picker = ImagePicker();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1B25),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1B25),
        elevation: 0,
        title: const Text('استوديو الخلفيات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'رفع صورة من المعرض',
            icon: const Icon(Icons.upload_rounded, color: Colors.amber),
            onPressed: _uploadFromGallery,
          ),
          IconButton(
            tooltip: 'إزالة الخلفية',
            icon: const Icon(Icons.format_color_reset_rounded,
                color: Colors.white54),
            onPressed: _removeWallpaper,
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.amber,
          labelColor: Colors.amber,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'خلفياتي'),
            Tab(text: 'متجر الاستوديو'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOwnedThemesView(),
          _buildStoreThemesView(),
        ],
      ),
    );
  }

  Widget _buildOwnedThemesView() {
    final user = _auth.currentUser;
    if (user == null) {
      return const Center(
          child: Text('يرجى تسجيل الدخول',
              style: TextStyle(color: Colors.white38)));
    }

    return StableStreamBuilder<QuerySnapshot>(
      stream:
          _db.collection('users').doc(user.uid).collection('owned_themes').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
              child: Text('حدث خطأ في تحميل الخلفيات',
                  style: TextStyle(color: Colors.redAccent)));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }

        var docs = snapshot.data!.docs;
        docs.sort((a, b) {
          final aTime =
              (a.data() as Map<String, dynamic>)['boughtAt'] as Timestamp?;
          final bTime =
              (b.data() as Map<String, dynamic>)['boughtAt'] as Timestamp?;
          if (aTime == null || bTime == null) return 0;
          return bTime.compareTo(aTime);
        });

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.palette_outlined,
                    size: 64, color: Colors.white10),
                const SizedBox(height: 16),
                const Text('لا تملك خلفيات بعد — تصفح متجر الاستوديو 🛍️',
                    style: TextStyle(color: Colors.white38)),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => _tabController.animateTo(1),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
                  child: const Text('اذهب للمتجر',
                      style: TextStyle(color: Colors.black)),
                ),
              ],
            ),
          );
        }

        return _buildThemesGrid(docs.map((d) =>
            MapEntry(d.id, Map<String, dynamic>.from(d.data() as Map))).toList(),
            isStore: false);
      },
    );
  }

  Widget _buildStoreThemesView() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db.collection('room_themes').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
              child: Text('حدث خطأ في تحميل المتجر',
                  style: TextStyle(color: Colors.redAccent)));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }

        final docs = snapshot.data!.docs
            .where((d) =>
                (d.data() as Map<String, dynamic>)['isActive'] != false)
            .toList();
        if (docs.isEmpty) {
          return const Center(
              child: Text('المتجر فارغ حالياً 📦',
                  style: TextStyle(color: Colors.white38)));
        }

        return _buildThemesGrid(docs.map((d) =>
            MapEntry(d.id, Map<String, dynamic>.from(d.data() as Map))).toList(),
            isStore: true);
      },
    );
  }

  Widget _buildThemesGrid(List<MapEntry<String, Map<String, dynamic>>> items,
      {required bool isStore}) {
    final user = _auth.currentUser;
    return GridView.builder(
      padding: const EdgeInsets.all(15),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150,
        childAspectRatio: 0.7,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final entry = items[index];
        final data = entry.value;
        final String imageUrl = data['imageUrl'] ?? data['url'] ?? '';
        final String name = data['name'] ?? 'خلفية ملكية';
        final double price = _parseDouble(data['price'] ?? 0);
        final String currencyType = data['currencyType'] ?? 'stars';

        // في تبويب المتجر نتحقق إن كانت الخلفية مملوكة فعلاً
        Widget card = _buildThemeCard(
          imageUrl: imageUrl,
          name: name,
          price: price,
          currencyType: currencyType,
          owned: !isStore,
          onTap: () => _showThemePreview(
              entry.key, imageUrl, name, price, currencyType, !isStore, data),
        );

        if (isStore && user != null) {
          return StableStreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('users')
                .doc(user.uid)
                .collection('owned_themes')
                .where('imageUrl', isEqualTo: imageUrl)
                .snapshots(),
            builder: (context, ownedSnap) {
              final owned =
                  ownedSnap.hasData && ownedSnap.data!.docs.isNotEmpty;
              if (!owned) return card;
              return _buildThemeCard(
                imageUrl: imageUrl,
                name: name,
                price: price,
                currencyType: currencyType,
                owned: true,
                onTap: () => _showThemePreview(
                    entry.key, imageUrl, name, price, currencyType, true, data),
              );
            },
          );
        }
        return card;
      },
    );
  }

  Widget _buildThemeCard({
    required String imageUrl,
    required String name,
    required double price,
    required String currencyType,
    required bool owned,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1A242F),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: owned
                  ? Colors.green.withValues(alpha: 0.3)
                  : Colors.white.withValues(alpha: 0.08),
              width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
                child: SmartCachedImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                      color: Colors.black12,
                      child: const Center(
                          child:
                              CircularProgressIndicator(strokeWidth: 2))),
                  errorWidget: (c, url, error) => Container(
                    color: const Color(0xFF1A242F),
                    child:
                        const Icon(Icons.image, color: Colors.white10, size: 40),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  if (!owned)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            price.toStringAsFixed(0),
                            style: const TextStyle(
                                color: Colors.amber,
                                fontSize: 10,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 3),
                          currencyType == 'points'
                              ? const PointAppleIcon(size: 16)
                              : const Icon(Icons.stars_rounded,
                                  size: 13, color: Colors.amber),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'مملوكة ✅',
                        style: TextStyle(
                            color: Colors.green,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showThemePreview(
    String themeId,
    String imageUrl,
    String name,
    double price,
    String currencyType,
    bool owned,
    Map<String, dynamic> data,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: Container(
                color: Colors.black.withValues(alpha: 0.95),
                child: Center(
                  child: SmartCachedImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(ctx).padding.top + 20,
            left: 20,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 30,
            right: 30,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                if (!owned)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                      minimumSize: const Size(double.infinity, 55),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _purchaseTheme(themeId, data);
                    },
                    child: Text('اقتناء وتطبيق ($price ${currencyType == 'stars' ? '⭐' : '🍎'})',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  )
                else
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 55),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _applyWallpaper(imageUrl);
                    },
                    child: const Text('تطبيق على المجموعة',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _purchaseTheme(
      String themeId, Map<String, dynamic> themeData) async {
    if (_auth.currentUser == null) return;
    try {
      // نشتري الموضوع فقط (بدون roomId) ثم نطبقه على خلفية المحادثة
      await _functions.httpsCallable('purchaseRoomTheme').call({
        'themeId': themeId,
      });
      final imageUrl = themeData['imageUrl'] ?? themeData['url'] ?? '';
      if (imageUrl.isNotEmpty) {
        await _applyWallpaper(imageUrl.toString());
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم شراء وتطبيق الخلفية بنجاح 🎁✨'),
            backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'فشل عملية الشراء');
      }
    }
  }

  Future<void> _applyWallpaper(String url) async {
    try {
      await _db
          .collection('chatRooms')
          .doc(widget.roomId)
          .update({'wallpaperUrl': url});
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم تغيير خلفية الدردشة بنجاح ✅'),
            backgroundColor: Colors.blueAccent));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل تطبيق التغيير ❌'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  Future<void> _uploadFromGallery() async {
    final image =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (image == null) return;
    try {
      final bytes = await image.readAsBytes();
      final mimeType = guessUploadMimeType(image.name);
      final parts = image.name.split('.');
      final extension = parts.length > 1
          ? parts.last.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')
          : 'jpg';
      final ref = FirebaseStorage.instance.ref().child(
          'group_wallpapers/${widget.roomId}/custom_${DateTime.now().millisecondsSinceEpoch}.${extension.isEmpty ? 'jpg' : extension}');
      await ref.putData(bytes, SettableMetadata(contentType: mimeType));
      final url = await ref.getDownloadURL();
      await _applyWallpaper(url);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل رفع الصورة — تحقق من اتصالك أو صلاحيات الرفع'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  Future<void> _removeWallpaper() async {
    try {
      await _db.collection('chatRooms').doc(widget.roomId).update({
        'wallpaperUrl': FieldValue.delete(),
      });
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تمت إزالة الخلفية ✅'),
            backgroundColor: Colors.blueAccent));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل إزالة الخلفية ❌'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }
}
