import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/user_model.dart';
import '../../../services/firestore_service.dart';
import '../../../theme/design_tokens.dart';
import '../../../widgets/purchase_feedback.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

/// هدايا المجموعات — اختيار الهدية ثم اختيار العضو المستلم،
/// والدفع يتم عبر sendChatGift مثل المحادثات الخاصة.
class GroupGiftSheet extends StatefulWidget {
  final String chatRoomId;
  final List<String> participantIds;
  final void Function(
      QueryDocumentSnapshot<Map<String, dynamic>> gift,
      String currency,
      int price,
      UserModel receiver) onSent;

  const GroupGiftSheet({
    super.key,
    required this.chatRoomId,
    required this.participantIds,
    required this.onSent,
  });

  static Future<void> show(
    BuildContext context, {
    required String chatRoomId,
    required List<String> participantIds,
    required void Function(
            QueryDocumentSnapshot<Map<String, dynamic>> gift,
            String currency,
            int price,
            UserModel receiver)
        onSent,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: DesignTokens.backgroundDarkDeep,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
              top: Radius.circular(DesignTokens.borderRadiusXl3))),
      builder: (_) => GroupGiftSheet(
        chatRoomId: chatRoomId,
        participantIds: participantIds,
        onSent: onSent,
      ),
    );
  }

  @override
  State<GroupGiftSheet> createState() => _GroupGiftSheetState();
}

class _GroupGiftSheetState extends State<GroupGiftSheet> {
  final FirestoreService _firestoreService = FirestoreService();
  final String _myUid = FirebaseAuth.instance.currentUser?.uid ?? '';

  QueryDocumentSnapshot<Map<String, dynamic>>? _selectedGift;
  UserModel? _selectedReceiver;
  String _selectedCurrency = 'points';
  int _selectedPrice = 0;
  bool _isSending = false;

  void _pickGift(QueryDocumentSnapshot<Map<String, dynamic>> gift) {
    final d = gift.data();
    final currency = d['currencyType'] as String? ?? 'points';
    final price = (d['price'] ?? d[currency] ?? 0).toInt();
    setState(() {
      _selectedGift = gift;
      _selectedCurrency = currency;
      _selectedPrice = price;
      _selectedReceiver = null;
    });
  }

  Future<void> _confirmSend() async {
    final gift = _selectedGift;
    final receiver = _selectedReceiver;
    if (gift == null || receiver == null || _isSending) return;

    setState(() => _isSending = true);
    try {
      await FirebaseFunctions.instance
          .httpsCallable('sendChatGift')
          .call({
        'giftId': gift.id,
        'receiverId': receiver.uid,
        'receiverName': receiver.name,
        'chatRoomId': widget.chatRoomId,
        'count': 1,
        'currency': _selectedCurrency,
      });
      widget.onSent(gift, _selectedCurrency, _selectedPrice, receiver);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        showPurchaseError(context, e,
            fallback: 'فشل إرسال الهدية', currency: _selectedCurrency);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(DesignTokens.spacingMd),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                      _selectedGift == null
                          ? 'إرسال هدية للمجموعة 🎁'
                          : 'إلى من؟ — ${_selectedGift!.data()['name'] ?? 'هدية'}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
                ),
                if (_selectedGift != null)
                  TextButton.icon(
                    onPressed: _isSending
                        ? null
                        : () => setState(() {
                              _selectedGift = null;
                              _selectedReceiver = null;
                            }),
                    icon: const Icon(Icons.arrow_back,
                        color: Colors.white54, size: 18),
                    label: const Text('تغيير الهدية',
                        style: TextStyle(color: Colors.white54)),
                  ),
                IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close,
                        color: Colors.white54)),
              ],
            ),
          ),
          Expanded(
            child: _selectedGift == null
                ? _buildGiftGrid(scrollController)
                : _buildRecipientList(scrollController),
          ),
        ],
      ),
    );
  }

  Widget _buildGiftGrid(ScrollController scrollController) {
    return StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('gifts')
          .where('showInStore', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(
                  color: DesignTokens.primaryGold));
        }
        final gifts = snapshot.data?.docs ?? [];
        if (gifts.isEmpty) {
          return const Center(
            child: Text('لا توجد هدايا متاحة حالياً',
                style: TextStyle(color: Colors.white38)),
          );
        }
        return GridView.builder(
          controller: scrollController,
          padding: const EdgeInsets.all(DesignTokens.spacingMd),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.75,
          ),
          itemCount: gifts.length,
          itemBuilder: (context, index) {
            final gift = gifts[index];
            final d = gift.data();
            final name = d['name'] as String? ?? '';
            final imageUrl = d['imageUrl'] as String? ?? '';
            final thumbnailUrl = d['thumbnailUrl'] as String? ?? '';
            final giftType =
                d['giftType'] as String? ?? d['type'] as String? ?? '';
            final currency = d['currencyType'] as String? ?? 'points';
            final price = (d['price'] ?? d[currency] ?? 0).toInt();
            // Video gifts store the .mp4 in imageUrl — show the thumbnail
            // (or a placeholder) instead of trying to decode the video.
            final displayUrl = giftType == 'video'
                ? thumbnailUrl
                : imageUrl;
            final hasImage = displayUrl.isNotEmpty;
            return InkWell(
              borderRadius:
                  BorderRadius.circular(DesignTokens.borderRadiusLg),
              onTap: () => _pickGift(gift),
              child: Container(
                decoration: BoxDecoration(
                  color: DesignTokens.backgroundDarkMedium,
                  borderRadius:
                      BorderRadius.circular(DesignTokens.borderRadiusLg),
                  border: Border.all(
                      color: DesignTokens.primaryGold.withValues(alpha: 0.2)),
                ),
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                          DesignTokens.borderRadiusMd),
                      child: hasImage
                          ? SmartCachedImage(
                              imageUrl: displayUrl,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              placeholder: (c, u) => const SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Center(
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))),
                              errorWidget: (c, e, s) => const SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Icon(
                                      Icons.card_giftcard_rounded,
                                      color: DesignTokens.primaryGold,
                                      size: 30)))
                          : Icon(
                              giftType == 'video'
                                  ? Icons.videocam_rounded
                                  : Icons.card_giftcard_rounded,
                              color: DesignTokens.primaryGold, size: 36),
                    ),
                    const SizedBox(height: 6),
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 10)),
                    Text('$price ${currency == 'stars' ? '⭐' : '🍎'}',
                        style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRecipientList(ScrollController scrollController) {
    return StableStreamBuilder<List<UserModel>>(
      stream: _firestoreService.streamUsersFromList(widget.participantIds),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final users = (snapshot.data ?? [])
            .where((u) => u.uid != _myUid)
            .toList();
        if (users.isEmpty) {
          return const Center(
              child: Text('لا يوجد أعضاء آخرون في المجموعة',
                  style: TextStyle(color: Colors.white38)));
        }
        return Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: users.length,
                itemBuilder: (context, i) {
                  final u = users[i];
                  final selected = _selectedReceiver?.uid == u.uid;
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundImage:
                          (u.profilePic.isNotEmpty &&
                                  Uri.tryParse(u.profilePic)
                                          ?.host
                                          .isNotEmpty ==
                                      true)
                              ? CachedNetworkImageProvider(u.profilePic)
                              : null,
                      child: u.profilePic.isEmpty
                          ? const Icon(Icons.person,
                              color: Colors.white38)
                          : null,
                    ),
                    title: Text(u.name,
                        style: const TextStyle(color: Colors.white)),
                    trailing: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selected
                          ? DesignTokens.primaryGold
                          : Colors.white24,
                    ),
                    onTap: _isSending
                        ? null
                        : () => setState(() => _selectedReceiver = u),
                  );
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.spacingMd),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedReceiver == null
                          ? Colors.white12
                          : DesignTokens.primaryGold,
                      foregroundColor: _selectedReceiver == null
                          ? Colors.white38
                          : Colors.black,
                      minimumSize: const Size(0, 50),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25)),
                    ),
                    onPressed:
                        (_selectedReceiver == null || _isSending)
                            ? null
                            : _confirmSend,
                    icon: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.black))
                        : const Icon(Icons.card_giftcard_rounded),
                    label: Text(
                      _selectedReceiver == null
                          ? 'اختر العضو المستلم'
                          : 'إرسال بـ $_selectedPrice ${_selectedCurrency == 'stars' ? '⭐' : '🍎'}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
