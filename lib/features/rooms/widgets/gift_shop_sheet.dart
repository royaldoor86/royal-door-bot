import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import '../../../app_theme.dart';
import '../../../services/challenges_service.dart';
import '../../../models/family_model.dart';
import '../../../widgets/point_apple_icon.dart';
import '../../../widgets/purchase_feedback.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class GiftShopSheet extends StatefulWidget {
  final String roomId;
  const GiftShopSheet({super.key, required this.roomId});

  @override
  State<GiftShopSheet> createState() => _GiftShopSheetState();
}

class _GiftShopSheetState extends State<GiftShopSheet> {
  int _selectedGiftIndex = -1;
  List<DocumentSnapshot>? _gifts;
  final TextEditingController _countController =
      TextEditingController(text: "1");
  int _giftCount = 1;
  String? _selectedReceiverId;
  String? _selectedReceiverName;
  Map<String, int> _userSeats = {};
  StreamSubscription? _seatsSub;

  final List<String> _tabs = ['رويال', 'نادي الأعضاء', 'النشاط', 'كلاسيكي'];
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _listenToSeats();
    _countController.addListener(() {
      final val = int.tryParse(_countController.text) ?? 1;
      if (val != _giftCount) {
        setState(() => _giftCount = val > 0 ? val : 1);
      }
    });
  }

  @override
  void dispose() {
    _seatsSub?.cancel();
    _countController.dispose();
    super.dispose();
  }

  void _listenToSeats() {
    _seatsSub = FirebaseFirestore.instance
        .collection('rooms')
        .doc(widget.roomId)
        .collection('mic_seats')
        .snapshots()
        .listen((snap) {
      Map<String, int> seats = {};
      for (var doc in snap.docs) {
        final data = doc.data();
        seats[data['userId']] = int.tryParse(doc.id) ?? 0;
      }
      if (mounted) setState(() => _userSeats = seats);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final screenHeight = MediaQuery.of(context).size.height;
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      height: screenHeight,
      decoration: const BoxDecoration(
        color: Color(0xFF0F1B25),
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 45,
            height: 5,
            decoration: BoxDecoration(
                color: Colors.white12, borderRadius: BorderRadius.circular(10)),
          ),
          if (user != null)
            StableStreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                final data = snapshot.data?.data() as Map<String, dynamic>?;
                final int stars =
                    (data?['stars'] ?? data?['stars'] ?? 0).toInt();
                final int points = (data?['points'] ?? 0).toInt();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 15, 20, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text("إرسال هدية ملكية 🎁",
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      Row(
                        children: [
                            _buildBalanceItem('$points', null, Colors.cyan),
                          const SizedBox(width: 12),
                          _buildBalanceItem(
                              '$stars', Icons.stars_rounded, Colors.amber),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          _buildTabsHeader(),
          Expanded(
            child: StableStreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('gifts')
                  .where('showInStore', isEqualTo: true)
                  .where('category', isEqualTo: _tabs[_selectedTabIndex])
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                      child:
                          CircularProgressIndicator(color: AppTheme.royalGold));
                }

                final gifts = snapshot.data?.docs ?? [];
                _gifts = gifts;

                if (gifts.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.card_giftcard,
                            color: Colors.white10, size: 60),
                        const SizedBox(height: 10),
                        Text(
                            'لا توجد هدايا في قسم ${_tabs[_selectedTabIndex]} حالياً',
                            style: const TextStyle(color: Colors.white38)),
                      ],
                    ),
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(15),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.75,
                  ),
                  itemCount: gifts.length,
                  itemBuilder: (context, index) =>
                      _buildGiftItemFirestore(index, gifts[index]),
                );
              },
            ),
          ),
          _buildBottomActions(),
        ],
      ),
    );
  }

  Widget _buildTabsHeader() {
    return Container(
      height: 50,
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        itemCount: _tabs.length,
        itemBuilder: (context, index) {
          bool isSelected = _selectedTabIndex == index;
          return GestureDetector(
            onTap: () => setState(() {
              _selectedTabIndex = index;
              _selectedGiftIndex = -1;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.royalGold.withValues(alpha: 0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: isSelected ? AppTheme.royalGold : Colors.white10),
              ),
              child: Center(
                child: Text(_tabs[index],
                    style: TextStyle(
                        color: isSelected ? AppTheme.royalGold : Colors.white38,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal)),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBalanceItem(String value, IconData? icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(width: 5),
            icon == null
              ? const PointAppleIcon(size: 17)
              : Icon(icon, color: color, size: 14),
        ],
      ),
    );
  }

  Widget _buildGiftItemFirestore(int index, DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    final String name = d['name'] ?? '';
    final String imageUrl = d['imageUrl'] ?? '';
    final String thumbnailUrl = d['thumbnailUrl'] ?? '';
    final int price = d['price'] ?? 0;
    final String currencyType = d['currencyType'] ?? 'points';
    final int? battlePoints = d['battlePoints'];
    bool isSelected = index == _selectedGiftIndex;

    return GestureDetector(
      onTap: () => setState(() => _selectedGiftIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
              color: isSelected ? AppTheme.royalGold : Colors.transparent,
              width: 1.5),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                      color: AppTheme.royalGold.withValues(alpha: 0.1),
                      blurRadius: 10)
                ]
              : [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: d['giftType'] == 'video' && imageUrl.isNotEmpty
                  ? _GiftVideoThumbnail(url: imageUrl, fallbackUrl: thumbnailUrl)
                  : d['giftType'] == 'video'
                    ? const Icon(Icons.image_outlined, color: Colors.white38, size: 38)
                  : SmartCachedImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                    placeholder: (c, u) => const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 1))),
                    errorWidget: (c, u, e) => const Icon(Icons.card_giftcard,
                      color: Colors.amber, size: 30)),
              ),
            ),
            const SizedBox(height: 4),
            Text(name,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
                maxLines: 1),
            const SizedBox(height: 2),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('$price',
                  style: TextStyle(
                      color: isSelected ? AppTheme.royalGold : Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.bold)),
              const SizedBox(width: 3),
              Text(currencyType == 'points' ? '🍎' : '⭐',
                  style: const TextStyle(fontSize: 9)),
            ]),
            // عرض نقاط المعركة
            if (battlePoints != null && battlePoints > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$battlePoints',
                      style: TextStyle(
                          color: isSelected ? Colors.amber : Colors.white54,
                          fontSize: 9,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(width: 2),
                  const Text('⚔️', style: TextStyle(fontSize: 8)),
                ]),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      decoration: BoxDecoration(
        color: const Color(0xFF0A121A),
        border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: StableStreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('rooms')
                      .doc(widget.roomId)
                      .collection('online_users')
                      .snapshots(),
                  builder: (context, snapshot) {
                    final members = snapshot.data?.docs ?? [];
                    if (members.isNotEmpty && _selectedReceiverId == null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _selectedReceiverId == null) {
                          setState(() {
                            _selectedReceiverId = members.first.id;
                            _selectedReceiverName = (members.first.data()
                                    as Map<String, dynamic>?)?['name'] ??
                                'مستخدم';
                          });
                        }
                      });
                    }

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(15)),
                      child: DropdownButton<String>(
                        value: _selectedReceiverId,
                        dropdownColor: const Color(0xFF0A121A),
                        isExpanded: true,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                        icon: const Icon(Icons.keyboard_arrow_up,
                            color: AppTheme.royalGold, size: 20),
                        underline: const SizedBox(),
                        items: [
                          const DropdownMenuItem<String>(
                              value: 'all',
                              child: Text('الكل في الروم',
                                  style: TextStyle(
                                      color: AppTheme.royalGold,
                                      fontWeight: FontWeight.bold))),
                          ...members.map((doc) => DropdownMenuItem<String>(
                              value: doc.id,
                              child: Text((doc.data()
                                      as Map<String, dynamic>?)?['name'] ??
                                  'مستخدم')))
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedReceiverId = val;
                              _selectedReceiverName = (val == 'all')
                                  ? 'الكل'
                                  : (members
                                              .firstWhere((m) => m.id == val)
                                              .data()
                                          as Map<String, dynamic>?)?['name'] ??
                                      'مستخدم';
                            });
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove,
                            color: Colors.white54, size: 16),
                        onPressed: () {
                          if (_giftCount > 1) {
                            setState(() {
                              _giftCount--;
                              _countController.text = _giftCount.toString();
                            });
                          }
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: _countController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: AppTheme.royalGold,
                              fontWeight: FontWeight.bold,
                              fontSize: 14),
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add,
                            color: Colors.white54, size: 16),
                        onPressed: () {
                          setState(() {
                            _giftCount++;
                            _countController.text = _giftCount.toString();
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: (_gifts == null ||
                    _selectedGiftIndex == -1 ||
                    _selectedReceiverId == null)
                ? null
                : () => _sendGift(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: (_selectedGiftIndex != -1)
                    ? AppTheme.royalGold
                    : Colors.grey.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
                boxShadow: (_selectedGiftIndex != -1)
                    ? [
                        BoxShadow(
                            color: AppTheme.royalGold.withValues(alpha: 0.3),
                            blurRadius: 10)
                      ]
                    : [],
              ),
              child: Center(
                child: Text("إرسال الهدايا (x$_giftCount)",
                    style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendGift(BuildContext context) async {
    if (_gifts == null ||
        _selectedGiftIndex == -1 ||
        _selectedReceiverId == null) {
      return;
    }

    // التحقق من قفل صندوق الهدايا
    final systemDoc = await FirebaseFirestore.instance
        .collection('system_settings')
        .doc('global')
        .get();
    if (systemDoc.exists) {
      final data = systemDoc.data()!;
      if (data['isGiftBoxLocked'] == true) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
          final userData = userDoc.data() ?? {};
          final String role = userData['role'] ?? 'user';
          final bool isAdmin = userData['isAdmin'] ?? false;
          if (!isAdmin &&
              !['admin', 'owner', 'developer', 'staff'].contains(role)) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content:
                    Text('عذراً، نظام الهدايا قيد الصيانة الملكية حالياً 👑'),
                backgroundColor: Colors.orange,
              ));
            }
            return;
          }
        }
      }
    }

    final selectedGift = _gifts![_selectedGiftIndex];
    final giftData = selectedGift.data() as Map<String, dynamic>;
    final String currencyType = giftData['currencyType'] ?? 'points';
    final int price = (giftData['price'] ?? 0).toInt();
    final int totalCost = price * _giftCount;
    final String? soundUrl = giftData['soundUrl'];

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      // إرسال الهدية عبر Cloud Function — خصم الرصيد وتسجيل الحدث يتمان في السيرفر
      await FirebaseFunctions.instance.httpsCallable('sendRoomGift').call({
        'roomId': widget.roomId,
        'giftId': selectedGift.id,
        'receiverId': _selectedReceiverId,
        'receiverName': _selectedReceiverName ?? 'الجميع',
        'count': _giftCount,
        'currency': currencyType,
      });

      // ربط التحديات اليومية (تحديث تقدم تحدي إرسال الهدايا)
      await ChallengesService.updateProgress(ChallengesService.typeGift,
          increment: _giftCount);

      HapticFeedback.heavyImpact(); // اهتزاز قوي ملكي عند نجاح إرسال الهدية

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'فشل إرسال الهدية');
      }
    }
  }
}

class _GiftVideoThumbnail extends StatefulWidget {
  final String url;
  final String fallbackUrl;

  const _GiftVideoThumbnail({required this.url, required this.fallbackUrl});

  @override
  State<_GiftVideoThumbnail> createState() => _GiftVideoThumbnailState();
}

class _GiftVideoThumbnailState extends State<_GiftVideoThumbnail> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..setLooping(true)
      ..initialize().then((_) {
        if (mounted) {
          setState(() {});
          _controller?.setVolume(0.0);
          _controller?.play();
        }
      }).catchError((_) {});
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      );
    }
    return widget.fallbackUrl.isNotEmpty
        ? SmartCachedImage(imageUrl: widget.fallbackUrl, fit: BoxFit.contain)
        : const Icon(Icons.image_outlined, color: Colors.white38, size: 38);
  }
}
