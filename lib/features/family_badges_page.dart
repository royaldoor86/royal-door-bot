import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../services/firestore_service.dart';
import '../services/badge_service.dart';
import '../app_theme.dart';
import '../models/user_model.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class FamilyBadgesPage extends StatefulWidget {
  final String familyId;
  const FamilyBadgesPage({super.key, required this.familyId});

  @override
  State<FamilyBadgesPage> createState() => _FamilyBadgesPageState();
}

class _FamilyBadgesPageState extends State<FamilyBadgesPage>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _firestoreService = FirestoreService();

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF1A050E),
        appBar: AppBar(
          title: const Text('حقيبة الشارات الملكية',
              style: TextStyle(color: Colors.white)),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3D0B16), Color(0xFF1A050E)],
            ),
          ),
          child: _buildRoyalBadgesTab(user),
        ),
      ),
    );
  }

  Widget _buildRoyalBadgesTab(User? user) {
    if (user == null) {
      return const Center(
        child: Text('يجب تسجيل الدخول', style: TextStyle(color: Colors.white38)),
      );
    }

    return StableStreamBuilder<UserModel>(
      stream: _firestoreService.streamUserData(user.uid),
      builder: (context, userSnapshot) {
        if (!userSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: Colors.amber));
        }

        final userData = userSnapshot.data!;

        return StableStreamBuilder<QuerySnapshot>(
          stream: _db.collection('badges_templates').orderBy('createdAt', descending: true).snapshots(),
          builder: (context, templatesSnapshot) {
            if (!templatesSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: Colors.amber));
            }

            final royalBadges = templatesSnapshot.data!.docs;

            return StableStreamBuilder<QuerySnapshot>(
              stream: _db.collection('users').doc(userData.uid).collection('inventory').snapshots(),
              builder: (context, invSnapshot) {
                final ownedIcons = invSnapshot.data?.docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return data['icon'] ?? data['imageUrl'] ?? '';
                }).where((icon) => icon.toString().isNotEmpty).toList() ?? [];

                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('شارات الديوان الملكي',
                          style: TextStyle(
                              color: Colors.amber,
                              fontSize: 18,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 15),
                      Expanded(
                        child: GridView.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.7,
                            crossAxisSpacing: 15,
                            mainAxisSpacing: 15,
                          ),
                          itemCount: royalBadges.length,
                          itemBuilder: (context, index) {
                            final badgeData = royalBadges[index].data() as Map<String, dynamic>;
                            final iconData = badgeData['icon'] ?? '';
                            final isImage = badgeData['isImage'] ?? false;
                            final price = badgeData['price'] ?? 0;
                            final isOwned = ownedIcons.contains(iconData);
                            final isActive = userData.activeBadge == iconData;

                            return _buildRoyalBadgeCard(
                              royalBadges[index].id,
                              badgeData['name'] ?? 'شارة',
                              iconData,
                              isImage,
                              price,
                              isOwned,
                              isActive,
                              userData,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildRoyalBadgeCard(
    String badgeId,
    String name,
    String icon,
    bool isImage,
    int price,
    bool isOwned,
    bool isActive,
    UserModel userData,
  ) {
    return AppTheme.glassContainer(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 28,
            backgroundImage: isImage && icon.startsWith('http') ? NetworkImage(icon) : null,
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            child: !isImage || !icon.startsWith('http')
                ? Text(icon, style: const TextStyle(fontSize: 24))
                : null,
          ),
          const SizedBox(height: 8),
          Text(name,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          if (isActive)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
              ),
              child: const Text('مرتدي', style: TextStyle(color: Colors.green, fontSize: 10)),
            )
          else if (isOwned)
            ElevatedButton(
              onPressed: () => _equipRoyalBadge(name, icon, isImage),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                minimumSize: const Size(double.infinity, 30),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('ارتداء', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11)),
            )
          else if (price > 0)
            ElevatedButton(
              onPressed: () => _purchaseRoyalBadge(badgeId, name, icon, isImage, price, userData),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                minimumSize: const Size(double.infinity, 30),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('$price ⭐', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11)),
            )
          else
            ElevatedButton(
              onPressed: () => _equipRoyalBadge(name, icon, isImage),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                minimumSize: const Size(double.infinity, 30),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('مجاني', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
            ),
        ],
      ),
    );
  }

  Future<void> _equipRoyalBadge(String name, String icon, bool isImage) async {
    try {
      await BadgeService.equipBadge(
        badgeName: name,
        badgeIcon: icon,
        category: 'badge',
        isImage: isImage,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم ارتداء الشارة بنجاح! 🏆'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل ارتداء الشارة: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _purchaseRoyalBadge(String badgeId, String name, String icon, bool isImage, int price, UserModel userData) async {
    if (userData.stars < price) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('رصيد النجوم غير كافٍ'), backgroundColor: Colors.red),
        );
      }
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('شراء شارة من الديوان الملكي', style: TextStyle(color: Colors.white)),
        content: Text('هل تريد شراء شارة ($name) مقابل $price نجوم؟', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final user = FirebaseAuth.instance.currentUser;
                if (user == null) return;

                // الشراء يتم في السيرفر — السعر والرصيد يُتحققان هناك
                await FirebaseFunctions.instance
                    .httpsCallable('purchaseStoreItem')
                    .call({'type': 'badge', 'itemId': badgeId});

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم شراء الشارة بنجاح! 🎉'), backgroundColor: Colors.green),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
            child: const Text('شراء', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }
}
