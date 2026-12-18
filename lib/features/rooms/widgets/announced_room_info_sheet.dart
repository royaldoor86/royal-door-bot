import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../app_theme.dart';
import '../../../services/firestore_service.dart';
import '../../../services/room_navigation_service.dart';

class AnnouncedRoomInfoSheet extends StatefulWidget {
  final String roomId;

  const AnnouncedRoomInfoSheet({super.key, required this.roomId});

  @override
  State<AnnouncedRoomInfoSheet> createState() => _AnnouncedRoomInfoSheetState();
}

class _AnnouncedRoomInfoSheetState extends State<AnnouncedRoomInfoSheet> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final FirestoreService _firestoreService = FirestoreService();

  DocumentSnapshot? _roomData;
  String? _ownerName;
  bool _isLoading = true;
  bool _isFollowing = false;
  bool _isFan = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final roomSnap = await _db.collection('rooms').doc(widget.roomId).get();
      if (!roomSnap.exists) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final roomData = roomSnap.data() as Map<String, dynamic>;
      final ownerId = roomData['ownerId'];
      String? ownerName;
      if (ownerId != null) {
        // قراءة docs/users للآخرين مقيّدة — الملف العام عبر Cloud Function
        final ownerUser = await _firestoreService.getPublicUserProfile(ownerId);
        ownerName = ownerUser?.name;
      }

      final userSnap = await _db.collection('users').doc(_currentUserId).get();
      final followingRooms =
          (userSnap.data())?['following_rooms'] as Map? ?? {};

      final fanSnap = await _db
          .collection('rooms')
          .doc(widget.roomId)
          .collection('fan_club')
          .doc(_currentUserId)
          .get();

      if (mounted) {
        setState(() {
          _roomData = roomSnap;
          _ownerName = ownerName;
          _isFollowing = followingRooms[widget.roomId] == true;
          _isFan = fanSnap.exists;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _followRoom() async {
    await _firestoreService.toggleFollowRoom(_currentUserId, widget.roomId);
    setState(() => _isFollowing = !_isFollowing);
  }

  Future<void> _joinOrLeaveFanClub() async {
    final fanRef = _db
        .collection('rooms')
        .doc(widget.roomId)
        .collection('fan_club')
        .doc(_currentUserId);
    if (_isFan) {
      try {
        await fanRef.delete();
        setState(() => _isFan = false);
      } catch (e) {
        debugPrint('Leave fan club error: $e');
      }
      return;
    }

    // الانضمام عبر الدالة السحابية — تفرض رسوم الدخول وتضيف العضوية والـ XP
    final entryPoints =
        ((_roomData?.data() as Map<String, dynamic>?)?['entryPoints'] ?? 0)
            .toInt();
    if (entryPoints > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A242F),
          title: const Text('الانضمام لنادي المعجبين',
              style: TextStyle(color: Colors.amber),
              textAlign: TextAlign.center),
          content: Text('تكلفة الانضمام: $entryPoints نقطة 🍎',
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد',
                  style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      await FirebaseFunctions.instance
          .httpsCallable('joinFanClub')
          .call({'roomId': widget.roomId});
      setState(() => _isFan = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: Colors.redAccent));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingState();
    }

    if (_roomData == null || !_roomData!.exists) {
      return _buildErrorState('لم يتم العثور على الغرفة');
    }

    final room = _roomData!.data() as Map<String, dynamic>;


    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Color(0xFF0F1B25),
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        border: Border(top: BorderSide(color: AppTheme.royalGold, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
          CircleAvatar(
            radius: 40,
            backgroundImage:
                CachedNetworkImageProvider(room['roomImage'] ?? ''),
          ),
          const SizedBox(height: 12),
          Text(room['name'] ?? 'غرفة ملكية',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
          if (_ownerName != null)
            Text('بواسطة: ${_ownerName ?? ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 8),
          Text(
              'ID: ${room['shortId'] ?? room['royalId'] ?? (widget.roomId.length > 8 ? widget.roomId.substring(0, 8) : widget.roomId)}',
              style: const TextStyle(color: AppTheme.royalGold, fontSize: 12)),
          const Divider(color: Colors.white12, height: 30),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Expanded(
                child: _buildActionButton(
                    onPressed: _joinOrLeaveFanClub,
                    label: _isFan ? 'أنت عضو' : 'انضم للنادي',
                    icon: _isFan ? Icons.star_rounded : Icons.star_border_rounded,
                    isActive: _isFan,
                    activeColor: Colors.green,
                    inactiveColor: AppTheme.royalGold),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionButton(
                    onPressed: _followRoom,
                    label: _isFollowing ? 'إلغاء المتابعة' : 'متابعة',
                    icon: _isFollowing
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    isActive: _isFollowing,
                    activeColor: Colors.grey[600]!,
                    inactiveColor: Colors.blueAccent),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close sheet
              RoomNavigationService.joinRoom(context, {
                ...room,
                'id': widget.roomId,
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 45),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)),
            ),
            child: const Text('الانتقال إلى الغرفة 🚀',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildActionButton(
      {required VoidCallback onPressed,
      required String label,
      required IconData icon,
      required bool isActive,
      required Color activeColor,
      required Color inactiveColor}) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Flexible(
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
      ),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        backgroundColor:
            isActive ? activeColor.withValues(alpha: 0.2) : inactiveColor,
        foregroundColor: isActive ? activeColor : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: isActive ? BorderSide(color: activeColor) : null,
      ),
    );
  }

  Widget _buildLoadingState() => Container(
      height: 300,
      decoration: const BoxDecoration(
        color: Color(0xFF0F1B25),
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      child: const Center(
          child: CircularProgressIndicator(color: AppTheme.royalGold)));

  Widget _buildErrorState(String message) => Container(
      height: 300,
      decoration: const BoxDecoration(
        color: Color(0xFF0F1B25),
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      child: Center(
          child: Text(message, style: const TextStyle(color: Colors.white))));
}
