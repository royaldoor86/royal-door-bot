import 'dart:ui';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart' as intl;
import 'package:audioplayers/audioplayers.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/user_model.dart';
import '../../models/post_model.dart';
import '../../models/family_model.dart';
import '../../services/firestore_service.dart';
import '../../services/blocked_users_service.dart';
import '../../services/friends_service.dart';
import '../../services/user_settings_service.dart';
import '../edit_profile_page.dart';
import '../../services/room_navigation_service.dart';
import 'visitors_page.dart';
import 'friends_lists_page.dart';
import '../../widgets/royal_frame_widget.dart' show IDAnimatedText;
import '../../ui/widgets/royal_animated_frame.dart';
import '../../features/chat/individual_chat_page.dart';
import 'widgets/rank_badge.dart';
import 'widgets/partner_item.dart';
import 'widgets/gift_item.dart';
import 'widgets/profile_widgets.dart';
import 'widgets/active_title_display.dart';
import '../../widgets/animated_vehicle_preview.dart';
import '../../services/royal_privilege_service.dart';
import '../../app_theme.dart';
import '../badges_page.dart';
import '../user_gifts_page.dart';
import '../user_vehicles_page.dart';
import '../diaries/diaries_utils.dart' show openCommentsSheet;
import '../diaries/widgets/mention_text.dart';
import 'widgets/verified_id_badge.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class UserDetailsViewPage extends StatefulWidget {
  final UserModel user;
  const UserDetailsViewPage({super.key, required this.user});

  @override
  State<UserDetailsViewPage> createState() => _UserDetailsViewPageState();
}

class _UserDetailsViewPageState extends State<UserDetailsViewPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late AnimationController _frameController;
  late AnimationController _pulseController;
  final AudioPlayer _audioPlayer = AudioPlayer();
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _isFollowing = false;
  bool _isFriend = false;
  bool _hasPendingRequest = false;
  bool _isPlayingVoice = false;
  bool _incomingFriendRequest = false;
  double _sheetPosition = 0.4;
  bool _profileAccessChecked = false;
  bool _profileAccessDenied = false;
  bool _blockedByMe = false;

  FamilyModel? _userFamily;
  List<UserModel> _partners = [];
  List<Map<String, dynamic>> _userBadges = [];
  List<Map<String, dynamic>> _userGifts = [];
  List<Map<String, dynamic>> _userVehicles = [];
  int _visitorsCount = 0;
  int _friendsCount = 0;
  int _followingCount = 0;
  int _followersCount = 0;
  bool _hasActiveRoom = false;
  String _partnersKey = '';
  String _visitorProfilesKey = '';
  Future<Map<String, UserModel>>? _visitorProfilesFuture;
  Timer? _visitorRefreshTimer;

  final FirestoreService _firestoreService = FirestoreService();
  StreamSubscription<QuerySnapshot>? _incomingRequestSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userDataSub;
  StreamSubscription<List<Map<String, dynamic>>>? _friendsCountSub;
  StreamSubscription<List<UserModel>>? _visitorsCountSub;
  late UserModel _liveUser;

  static const List<int> _levelThresholds = RoyalPrivilegeService.xpThresholds;

  @override
  void initState() {
    super.initState();
    BlockedUsersService.instance.addListener(_onBlockedUsersChanged);
    unawaited(BlockedUsersService.instance.ensureLoaded());
    _liveUser = widget.user;
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
    _frameController =
        AnimationController(vsync: this, duration: const Duration(seconds: 10));
    _pulseController =
        AnimationController(vsync: this, duration: const Duration(seconds: 2));

    _loadRealData();
    _subscribeToUserData();
    // فحص الوصول يُستكمل بعد وصول الملف الحي حتى نستخدم أحدث isPrivate/الحظر
    if (_currentUserId.isEmpty || _currentUserId == widget.user.uid) {
      _checkProfileAccess();
    }

    if (_currentUserId.isNotEmpty) {
      try {
        _firestoreService.recordProfileVisit(_currentUserId, widget.user.uid);
      } catch (e) {
        debugPrint('Error recording profile visit: $e');
      }
    }

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() => _isPlayingVoice = state == PlayerState.playing);
      }
    });

    // تشغيل البصمة الصوتية تلقائياً عند زيارة البروفايل (للزوار فقط) مع تكرار مستمر
    if (_currentUserId.isNotEmpty &&
        _currentUserId != widget.user.uid &&
        _liveUser.voiceBioUrl != null &&
        _liveUser.voiceBioUrl!.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 500), () async {
        if (mounted) {
          try {
            await _audioPlayer.play(UrlSource(_liveUser.voiceBioUrl!));

            // إضافة مستمع لإنهاء التشغيل لإعادة التشغيل تلقائياً
            _audioPlayer.onPlayerComplete.listen((_) {
              if (mounted &&
                  _liveUser.voiceBioUrl != null &&
                  _liveUser.voiceBioUrl!.isNotEmpty) {
                _audioPlayer.play(UrlSource(_liveUser.voiceBioUrl!));
              }
            });
          } catch (e) {
            debugPrint('Error auto-playing voice bio: $e');
          }
        }
      });
    }

    _subscribeToIncomingRequests();
    _checkUserRoomStatus();
  }

  void _onBlockedUsersChanged() {
    if (!mounted || _currentUserId == widget.user.uid ||
        !BlockedUsersService.instance.isBlockedByMe(widget.user.uid) ||
        _profileAccessDenied) {
      return;
    }
    setState(() => _profileAccessDenied = true);
    _visitorRefreshTimer?.cancel();
    _audioPlayer.stop();
  }

  void _subscribeToUserData() {
    // قراءة docs/users للآخرين مقيّدة بالمالك/الأدمن — نجلب الملف العام عبر Cloud Function
    if (_currentUserId == widget.user.uid) {
      _userDataSub = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.user.uid)
          .snapshots()
          .listen((snapshot) {
        if (!snapshot.exists || snapshot.data() == null || !mounted) return;
        setState(
            () => _liveUser = UserModel.fromMap(snapshot.data()!, snapshot.id));
        _checkFollowingStatus();
        _refreshFollowCounts();
      });
      return;
    }
    _visitorRefreshTimer?.cancel();
    // الملف العام لا يملك stream مباشر (قراءة docs/users للآخرين مقيّدة) —
    // نحدّثه دورياً عبر Cloud Function كل 30 ثانية
    _visitorRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _firestoreService.getPublicUserProfile(widget.user.uid).then((user) {
        if (!mounted || user == null) return;
        setState(() => _liveUser = user);
        _fetchPartners();
        _fetchBadgesGiftsAndVehicles();
      }).catchError((_) {});
    });
    _firestoreService.getPublicUserProfile(widget.user.uid).then((user) {
      if (!mounted) return;
      if (user != null) {
        setState(() => _liveUser = user);
        _checkFollowingStatus();
        _checkFriendshipStatus();
        _fetchFamily();
        _fetchPartners();
        _fetchBadgesGiftsAndVehicles();
      }
      _checkProfileAccess();
    }).catchError((_) {
      if (mounted && !_profileAccessChecked) {
        setState(() => _profileAccessChecked = true);
      }
    });
  }

  Future<void> _checkProfileAccess() async {
    if (_profileAccessChecked) return;
    if (_currentUserId.isEmpty || _currentUserId == _liveUser.uid) {
      if (mounted) setState(() => _profileAccessChecked = true);
      return;
    }

    try {
      final currentUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .get();
      final currentData = currentUserDoc.data() ?? <String, dynamic>{};
      final currentBlocked =
          List<String>.from(currentData['blockedUsers'] ?? const []);
      final blockedSubcollection = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('blockedUsers')
          .doc(_liveUser.uid)
          .get();
      final blockedByMe = currentBlocked.contains(_liveUser.uid) ||
          blockedSubcollection.exists;
      final isBlocked = blockedByMe ||
          _liveUser.blockedUsers.contains(_currentUserId);
      final isFriend = _liveUser.friends.contains(_currentUserId);
      // الحساب الخاص مرئي للمتابعين والأصدقاء — مثل تيك توك/إنستغرام
      final isFollower = _liveUser.followers.contains(_currentUserId);

      if (mounted) {
        setState(() {
          _blockedByMe = blockedByMe;
          _profileAccessDenied = isBlocked ||
              ((_liveUser.isPrivate || !_liveUser.profileVisibilityPublic) &&
                  !isFriend &&
                  !isFollower);
          _profileAccessChecked = true;
        });
      }
    } catch (e) {
      debugPrint('Error checking profile access: $e');
      if (mounted) setState(() => _profileAccessChecked = true);
    }
  }

  Future<void> _loadRealData() async {
    _checkFollowingStatus();
    _checkFriendshipStatus();
    await Future.wait([
      _fetchFamily(),
      _fetchPartners(),
      _fetchBadgesGiftsAndVehicles(),
      _subscribeOwnStats(),
    ]);
  }

  Future<void> _checkUserRoomStatus() async {
    try {
      final roomSnap = await FirebaseFirestore.instance
          .collection('rooms')
          .where('ownerId', isEqualTo: widget.user.uid)
          .get();
      if (mounted) setState(() => _hasActiveRoom = roomSnap.docs.isNotEmpty);
    } catch (e) {
      debugPrint("Error: $e");
    }
  }

  void _checkFollowingStatus() {
    if (_currentUserId.isNotEmpty) {
      setState(() {
        _isFollowing = _liveUser.followers.contains(_currentUserId);
      });
    }
  }

  Future<void> _checkFriendshipStatus() async {
    if (_currentUserId.isEmpty || widget.user.uid == _currentUserId) return;
    try {
      final currentUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .get();
      final currentFriends = List<String>.from(
          currentUserDoc.data()?['friends'] as List? ?? const <String>[]);

      if (!mounted) return;
      var isFriend = currentFriends.contains(widget.user.uid);

      // الصداقات القديمة قد تكون مقبولة في friendRequests دون مزامنة مصفوفة friends
      if (!isFriend) {
        final accepted = await FirebaseFirestore.instance
            .collection('friendRequests')
            .where('status', isEqualTo: 'accepted')
            .where(Filter.or(
              Filter.and(
                Filter('senderId', isEqualTo: _currentUserId),
                Filter('receiverId', isEqualTo: widget.user.uid),
              ),
              Filter.and(
                Filter('senderId', isEqualTo: widget.user.uid),
                Filter('receiverId', isEqualTo: _currentUserId),
              ),
            ))
            .limit(1)
            .get();
        isFriend = accepted.docs.isNotEmpty;
      }

      setState(() {
        _isFriend = isFriend;
      });

      if (!_isFriend) {
        final incomingRequest = await FirebaseFirestore.instance
            .collection('friendRequests')
            .where('senderId', isEqualTo: widget.user.uid)
            .where('receiverId', isEqualTo: _currentUserId)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get();
        final outgoingRequest = await FirebaseFirestore.instance
            .collection('friendRequests')
            .where('senderId', isEqualTo: _currentUserId)
            .where('receiverId', isEqualTo: widget.user.uid)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get();
        if (mounted) {
          setState(() {
            _incomingFriendRequest = incomingRequest.docs.isNotEmpty;
            _hasPendingRequest = outgoingRequest.docs.isNotEmpty;
          });
        }
      }
    } catch (e) {
      debugPrint('Error checking friendship status: $e');
    }
  }

  Future<void> _fetchFamily() async {
    if (_liveUser.familyId != null && _liveUser.familyId!.isNotEmpty) {
      try {
        final familyDoc = await FirebaseFirestore.instance
            .collection('families')
            .doc(_liveUser.familyId)
            .get();
        if (familyDoc.exists && mounted) {
          setState(() => _userFamily = FamilyModel.fromFirestore(familyDoc));
        }
      } catch (e) {
        debugPrint("Error fetching family: $e");
      }
    }
  }

  Future<void> _fetchPartners() async {
    final partnerIds = _liveUser.partners;
    final key = partnerIds.join(',');
    if (key == _partnersKey) return;
    _partnersKey = key;
    if (partnerIds.isNotEmpty) {
      try {
        final profiles =
            await _firestoreService.getPublicUserProfiles(partnerIds);
        if (mounted) {
          setState(() {
            _partners = partnerIds
                .map((id) => profiles[id])
                .whereType<UserModel>()
                .toList();
          });
        }
      } catch (e) {
        debugPrint("Error fetching partners: $e");
      }
    } else if (mounted && _partners.isNotEmpty) {
      setState(() => _partners = []);
    }
  }

  Future<void> _fetchBadgesGiftsAndVehicles() async {
    try {
      // الشارات والمركبات عبر Cloud Function — قراءة subcollections للآخرين مقيّدة
      final isOwn = widget.user.uid == _currentUserId;
      final showcaseFuture = isOwn
          ? null
          : _firestoreService.getPublicUserShowcase(widget.user.uid);
      // الشارات تُخزَّن في inventory بنوع badge — لا توجد مجموعة badges فرعية
      final badgesSnap = isOwn
          ? await FirebaseFirestore.instance
              .collection('users')
              .doc(widget.user.uid)
              .collection('inventory')
              .where('type', isEqualTo: 'badge')
              .get()
          : null;
      final giftsSnap = await FirebaseFirestore.instance
          .collection('sent_gifts')
          .where('receiverId', isEqualTo: widget.user.uid)
          .get();
      final inventorySnap = widget.user.uid == _currentUserId
          ? await FirebaseFirestore.instance
              .collection('users')
              .doc(widget.user.uid)
              .collection('inventory')
              .where('type', isEqualTo: 'vehicle')
              .get()
          : null;
      final showcase = await showcaseFuture;

      if (mounted) {
        setState(() {
          _userBadges = badgesSnap != null
              ? badgesSnap.docs.map((d) => d.data()).toList()
              : (showcase?['badges'] ?? []);
          _userVehicles = inventorySnap != null
              ? inventorySnap.docs.map((d) => d.data()).toList()
              : (showcase?['vehicles'] ?? []);
          Map<String, Map<String, dynamic>> groupedGifts = {};
          for (var doc in giftsSnap.docs) {
            final data = doc.data();
            final giftId = data['giftId']?.toString() ?? doc.id;
            final sentAt = data['sentAt'];
            if (groupedGifts.containsKey(giftId)) {
              groupedGifts[giftId]!['count'] =
                  ((groupedGifts[giftId]!['count'] ?? 0) as num).toInt() +
                      ((data['count'] ?? 1) as num).toInt();
              final prevSentAt = groupedGifts[giftId]!['sentAt'];
              if (sentAt is Timestamp &&
                  (prevSentAt == null ||
                      sentAt.compareTo(prevSentAt as Timestamp) > 0)) {
                groupedGifts[giftId]!['sentAt'] = sentAt;
                groupedGifts[giftId]!['senderName'] = data['senderName'];
              }
            } else {
              groupedGifts[giftId] = {
                'name': data['giftName'],
                'imageUrl': data['giftImage'],
                'count': data['count'] ?? 1,
                'sentAt': sentAt,
                'senderName': data['senderName'],
              };
            }
          }
          _userGifts = groupedGifts.values.toList();
        });
      }
    } catch (e) {
      debugPrint("Error fetching radiance data: $e");
    }
  }

  /// اختيار الشركاء المقربين من قائمة الأصدقاء — للمالك فقط
  Future<void> _showPartnerPicker() async {
    if (_currentUserId != _liveUser.uid) return;
    HapticFeedback.lightImpact();

    final friendProfiles =
        await _firestoreService.getPublicUserProfiles(_liveUser.friends);
    if (!mounted) return;
    if (friendProfiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أضف أصدقاء أولاً لتختار شركاءك المقربين')));
      return;
    }

    final friends = friendProfiles.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final selected = Set<String>.from(_liveUser.partners);
    const maxPartners = 6;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2))),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('شركائي المقربون',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: friends.length,
                    itemBuilder: (context, index) {
                      final f = friends[index];
                      final isSelected = selected.contains(f.uid);
                      final limitReached =
                          selected.length >= maxPartners && !isSelected;
                      return ListTile(
                        enabled: !limitReached,
                        leading: CircleAvatar(
                          backgroundImage: f.profilePic.isNotEmpty
                              ? NetworkImage(f.profilePic)
                              : null,
                          child: f.profilePic.isEmpty
                              ? const Icon(Icons.person, color: Colors.white38)
                              : null,
                        ),
                        title: Text(f.name,
                            style: TextStyle(
                                color: limitReached
                                    ? Colors.white24
                                    : Colors.white,
                                fontWeight: FontWeight.w600)),
                        subtitle: Text('ROYAL ${f.userLevel}',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 11)),
                        trailing: Icon(
                          isSelected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color:
                              isSelected ? AppTheme.royalGold : Colors.white24,
                        ),
                        onTap: () => setSheetState(() {
                          if (isSelected) {
                            selected.remove(f.uid);
                          } else if (selected.length < maxPartners) {
                            selected.add(f.uid);
                          }
                        }),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.royalGold,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15)),
                    ),
                    child: const Text('حفظ ($maxPartners كحد أقصى)',
                        style: TextStyle(
                            color: Colors.black, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true && mounted) {
      try {
        await _firestoreService.updateUserPartners(
            _currentUserId, selected.toList());
        _partnersKey = '';
        await _fetchPartners();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تحديث الشركاء المقربين 💞')));
        }
      } catch (e) {
        debugPrint('Error saving partners: $e');
      }
    }
  }

  // عدّادات حية لملف المالك فقط — نفس مصادر صفحات القوائم بالضبط
  // حتى يتطابق العدد المعروض مع عدد العناصر في القائمة
  Future<void> _subscribeOwnStats() async {
    if (widget.user.uid != _currentUserId) return;
    _friendsCountSub?.cancel();
    _visitorsCountSub?.cancel();

    _friendsCountSub = FriendsService()
        .getFriendsStream()
        .listen((friends) {
      if (mounted) setState(() => _friendsCount = friends.length);
    }, onError: (e) => debugPrint('Error friends count: $e'));

    _visitorsCountSub =
        _firestoreService.streamVisitors(widget.user.uid).listen((visitors) {
      if (mounted) setState(() => _visitorsCount = visitors.length);
    }, onError: (e) => debugPrint('Error visitors count: $e'));

    _refreshFollowCounts();
  }

  // عدد المتابعة/المعجبين المعروض = عدد الملفات التي تُعرض فعلاً في القائمة
  // (الملفات المحذوفة/المحظورة تُستبعد من getPublicUserProfiles)
  Future<void> _refreshFollowCounts() async {
    if (widget.user.uid != _currentUserId) return;
    try {
      final profiles = await _firestoreService.getPublicUserProfiles([
        ..._liveUser.following,
        ..._liveUser.followers,
      ]);
      if (!mounted) return;
      setState(() {
        _followingCount = _liveUser.following
            .where((id) => profiles.containsKey(id))
            .length;
        _followersCount = _liveUser.followers
            .where((id) => profiles.containsKey(id))
            .length;
      });
    } catch (e) {
      debugPrint('Error follow counts: $e');
    }
  }

  Future<void> _toggleFollow() async {
    if (_currentUserId.isEmpty) return;
    HapticFeedback.mediumImpact();
    setState(() => _isFollowing = !_isFollowing);
    try {
      await _firestoreService.toggleFollow(_currentUserId, widget.user.uid);
    } catch (e) {
      if (mounted) setState(() => _isFollowing = !_isFollowing);
    }
  }

  Future<void> _handleFriendAction() async {
    if (_currentUserId.isEmpty || widget.user.uid == _currentUserId) return;
    HapticFeedback.lightImpact();
    try {
      if (_isFriend) {
        await _firestoreService.removeFriend(_currentUserId, widget.user.uid);
        if (mounted) setState(() => _isFriend = false);
        return;
      }
      if (_hasPendingRequest) {
        // الطلبات تُنشأ بـ .add() (معرّف عشوائي) — نبحث بالحقول لا بالمعرّف
        final outgoing = await FirebaseFirestore.instance
            .collection('friendRequests')
            .where('senderId', isEqualTo: _currentUserId)
            .where('receiverId', isEqualTo: widget.user.uid)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get();
        if (outgoing.docs.isNotEmpty) {
          await outgoing.docs.first.reference.delete();
        }
        if (mounted) setState(() => _hasPendingRequest = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم إلغاء طلب الصداقة')));
        return;
      }
      if (_incomingFriendRequest) {
        final incomingSnap = await FirebaseFirestore.instance
            .collection('friendRequests')
            .where('senderId', isEqualTo: widget.user.uid)
            .where('receiverId', isEqualTo: _currentUserId)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get();
        if (incomingSnap.docs.isNotEmpty) {
          final reqDoc = incomingSnap.docs.first;
          await _firestoreService.acceptFriendRequest(
              reqDoc.id, widget.user.uid, _currentUserId);
          if (mounted) {
            setState(() {
              _isFriend = true;
              _incomingFriendRequest = false;
            });
          }
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم قبول طلب الصداقة')));
        } else {
          await _sendFriendRequest();
        }
        return;
      }
      await _sendFriendRequest();
    } catch (e) {
      debugPrint("Error handling friend action: $e");
    }
  }

  Future<void> _sendFriendRequest() async {
    // التحقق من إعدادات الخصوصية قبل إرسال طلب الصداقة
    final canSend =
        await UserSettingsService.canSendFriendRequestTo(widget.user.uid);
    if (!canSend) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('هذا المستخدم لا يقبل طلبات صداقة حالياً'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    setState(() => _hasPendingRequest = true);
    try {
      await _firestoreService.sendFriendRequest(
          _currentUserId, widget.user.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم إرسال طلب الصداقة 🚀')));
      }
    } catch (e) {
      if (mounted) setState(() => _hasPendingRequest = false);
    }
  }

  void _subscribeToIncomingRequests() {
    if (_currentUserId.isEmpty || widget.user.uid == _currentUserId) return;
    try {
      _incomingRequestSub = FirebaseFirestore.instance
          .collection('friendRequests')
          .where('receiverId', isEqualTo: _currentUserId)
          .where('senderId', isEqualTo: widget.user.uid)
          .where('status', isEqualTo: 'pending')
          .snapshots()
          .listen((snap) {
        if (mounted) {
          setState(() {
            _incomingFriendRequest = snap.docs.isNotEmpty;
          });
        }
      });
    } catch (e) {
      debugPrint("Error subscribing to incoming requests: $e");
    }
  }

  Future<void> _playVoiceBio() async {
    if (_liveUser.voiceBioUrl == null || _liveUser.voiceBioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا يوجد تسجيل صوتی لهذا المستخدم')));
      return;
    }
    HapticFeedback.selectionClick();
    if (_isPlayingVoice) {
      await _audioPlayer.pause();
    } else {
      await _audioPlayer.play(UrlSource(_liveUser.voiceBioUrl!));
    }
  }

  Future<void> _navigateToUserRoom() async {
    HapticFeedback.heavyImpact();
    try {
      final roomSnap = await FirebaseFirestore.instance
          .collection('rooms')
          .where('ownerId', isEqualTo: widget.user.uid)
          .limit(1)
          .get();
      if (roomSnap.docs.isNotEmpty) {
        final roomData = roomSnap.docs.first.data();
        if (mounted) {
          RoomNavigationService.joinRoom(context, {
            ...roomData,
            'id': roomSnap.docs.first.id,
          });
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('المستخدم لا يملك غرفة نشطة حالياً 🏠')));
        }
      }
    } catch (e) {
      debugPrint("Error: $e");
    }
  }

  Future<void> _togglePostLike(PostModel post) async {
    if (_currentUserId.isEmpty) return;
    HapticFeedback.lightImpact();
    final postRef = FirebaseFirestore.instance.collection('posts').doc(post.id);
    final isLiked = post.likes.contains(_currentUserId);
    try {
      if (isLiked) {
        await postRef.update({
          'likes': FieldValue.arrayRemove([_currentUserId])
        });
      } else {
        await postRef.update({
          'likes': FieldValue.arrayUnion([_currentUserId])
        });
      }
    } catch (e) {
      debugPrint("Error: $e");
    }
  }

  void _showProfileOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 25),
        decoration: const BoxDecoration(
            color: Color(0xFF1E293B),
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 8),
            ListTile(
                leading: Icon(
                    _blockedByMe ? Icons.lock_open : Icons.block,
                    color: Colors.redAccent),
                title: Text(
                    _blockedByMe ? 'إلغاء حظر المستخدم' : 'حظر المستخدم',
                    style: const TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(context);
                  try {
                    if (_blockedByMe) {
                      await _firestoreService.unblockUser(
                          _currentUserId, widget.user.uid);
                    } else {
                      await _firestoreService.blockUser(
                          _currentUserId, widget.user.uid);
                    }
                    await BlockedUsersService.instance.refresh();
                    if (mounted) {
                      setState(() => _blockedByMe = !_blockedByMe);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(_blockedByMe
                              ? 'تم حظر المستخدم — لن يظهر محتواه لك بعد الآن 🚫'
                              : 'تم إلغاء حظر المستخدم')));
                    }
                  } catch (e) {
                    debugPrint('Block toggle error: $e');
                  }
                }),
            ListTile(
                leading: const Icon(Icons.report_problem,
                    color: Colors.orangeAccent),
                title: const Text('إبلاغ عن الحساب',
                    style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(context);
                  await _firestoreService.reportEntity(
                    reporterId: _currentUserId,
                    targetId: widget.user.uid,
                    type: 'user',
                    reason: 'Account reporting from profile',
                    content: 'User: ${_liveUser.name}',
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم إرسال البلاغ للإدارة للمراجعة 🛡️')));
                  }
                }),
            ListTile(
                leading: const Icon(Icons.share, color: AppTheme.royalGold),
                title: const Text('مشاركة البروفايل',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _shareProfile();
                }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _shareProfile() {
    HapticFeedback.mediumImpact();
    final message =
        'شاهد هذا البروفايل الملكي على رويال دور: ${_liveUser.name}\nID: ${_liveUser.royalId}\nhttps://royaldoor.app';

    Share.share(message, subject: 'بروفايل ${_liveUser.name} في رويال دور');
  }

  /// مشاركة لحظة مع نصها واسم صاحبها
  void _sharePost(PostModel post) {
    HapticFeedback.mediumImpact();
    final buffer = StringBuffer()
      ..writeln('💫 لحظة من ${post.authorName} على رويال دور')
      ..writeln()
      ..writeln(post.content);
    if (post.imageUrl != null && post.imageUrl!.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(post.imageUrl);
    }
    buffer
      ..writeln()
      ..writeln('https://royaldoor.app');
    Share.share(buffer.toString(), subject: 'لحظة من رويال دور');
  }

  /// هل امتياز ما مفعّل للمستخدم المعروض؟ (يعتمد على مستوى رويال + التحكم اليدوي)
  bool _hasPrivilege(String id) {
    final u = _liveUser;
    return RoyalPrivilegeService.hasPrivilege(
      userLevel: u.userLevel,
      privilegeSettings: u.privilegeSettings,
      privileges: u.privileges,
      id: id,
    );
  }

  String _formatLastSeen(DateTime lastSeen) {
    final now = DateTime.now();
    final difference = now.difference(lastSeen);
    if (difference.inMinutes < 5) return 'نشط الآن';
    if (difference.inHours < 1) return 'منذ ${difference.inMinutes} دقيقة';
    if (difference.inHours < 24) return 'منذ ${difference.inHours} ساعة';
    return intl.DateFormat('yyyy-MM-dd').format(lastSeen);
  }

  int _calculateAge(DateTime? birthDate) {
    if (birthDate == null) return 0;
    DateTime today = DateTime.now();
    int age = today.year - birthDate.year;
    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  @override
  void dispose() {
    BlockedUsersService.instance.removeListener(_onBlockedUsersChanged);
    _tabController.dispose();
    _frameController.dispose();
    _pulseController.dispose();
    _audioPlayer.stop(); // إيقاف البصمة الصوتية عند مغادرة الصفحة
    _audioPlayer.dispose();
    _incomingRequestSub?.cancel();
    _userDataSub?.cancel();
    _friendsCountSub?.cancel();
    _visitorsCountSub?.cancel();
    _visitorRefreshTimer?.cancel();
    super.dispose();
  }

  void _copyRoyalId(String id) {
    HapticFeedback.vibrate();
    Clipboard.setData(ClipboardData(text: id));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تم نسخ الآيدي الملكي: $id ✅'),
        backgroundColor: const Color(0xFF042F2C),
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))));
  }

  Future<void> _handleProfileLike() async {
    if (_currentUserId.isEmpty || _currentUserId == widget.user.uid) return;
    HapticFeedback.mediumImpact();
    try {
      await _firestoreService.toggleProfileLike(
          _currentUserId, widget.user.uid);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تسجيل الإعجاب، حاول مرة أخرى')));
    }
  }

  Future<void> _showChangeHonoraryTitleDialog() async {
    if (_currentUserId != widget.user.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يمكنك تغيير لقب مستخدم آخر')),
      );
      return;
    }

    final TextEditingController titleController = TextEditingController(
      text: _liveUser.honoraryTitle ?? '',
    );

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppTheme.royalGold.withValues(alpha: 0.3)),
        ),
        title: const Text(
          'تغيير اللقب الملكي الشرفي',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: titleController,
          maxLength: 30,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'أدخل اللقب الجديد',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.royalGold, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إلغاء',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final newTitle = titleController.text.trim();
              if (newTitle.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('اللقب لا يمكن أن يكون فارغاً')),
                );
                return;
              }

              try {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(_currentUserId)
                    .update({'honoraryTitle': newTitle});
                if (mounted) {
                  // تحديث البيانات محلياً — البث سيعكسها أيضاً
                  setState(() {
                    _liveUser.honoraryTitle = newTitle;
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('تم تحديث اللقب الملكي بنجاح 👑')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('فشل تحديث اللقب: $e')),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.royalGold,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'حفظ',
              style:
                  TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_profileAccessChecked) {
      return const Scaffold(
        backgroundColor: Color(0xFF020617),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_profileAccessDenied) {
      return _buildRestrictedProfile();
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF020617),
        body: Stack(
          children: [
            _buildHeaderImage(),
            _buildDraggableContent(),
            _buildFloatingInfoBar(),
            _buildTopButtons(),
            _buildBottomActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildRestrictedProfile() {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF020617),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Text(
            'لا يمكنك عرض هذا الملف\nالحساب خاص أو يوجد حظر بينكما',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderImage() {
    double darkness = ((_sheetPosition - 0.4) / 0.55).clamp(0.0, 1.0) * 0.3;
    final coverUrl = _liveUser.profileCover;
    final screenH = MediaQuery.of(context).size.height;
    final screenW = MediaQuery.of(context).size.width;
    final hasDeco = (_liveUser.profileDecoGif ?? '').isNotEmpty;
    // الزخرفة أسفل الصورة الدائرية مباشرة (تقريبها من الصورة)
    final decoTop = screenH * 0.18 + 140;
    final decoBottom = decoTop + screenW * 0.13;
    // صف الشارات ينزل تلقائياً أسفل الزخرفة إن وُجدت
    final badgesTop = (hasDeco && decoBottom + 14 > screenH * 0.44)
        ? decoBottom + 14
        : screenH * 0.44;

    return Stack(
      children: [
        Container(
          height: MediaQuery.of(context).size.height * 0.55,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF0B1424),
            image: coverUrl != null && coverUrl.isNotEmpty
                ? DecorationImage(
                    image: NetworkImage(coverUrl), fit: BoxFit.cover)
                : null,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black
                      .withValues(alpha: (0.18 + darkness).clamp(0.0, 1.0)),
                  Colors.transparent,
                  Colors.black.withValues(
                      alpha: (0.55 + (darkness * 0.35)).clamp(0.0, 1.0)),
                ],
              ),
            ),
          ),
        ),
        if (_liveUser.activeVehicleUrl != null)
          Positioned.fill(
              child: Opacity(
                  opacity: 0.5,
                  child: AnimatedVehiclePreview(
                      url: _liveUser.activeVehicleUrl!,
                      type: _liveUser.activeVehicleType ?? 'gif',
                      fit: BoxFit.cover))),
        // الزخرفة المتحركة — مصغّرة ومتمركزة فوق الصورة الدائرية/إطار النخبة
        if ((_liveUser.animatedProfileGif ?? '').isNotEmpty)
          Positioned(
            // تقريب الزخرفة العلوية من الصورة
            top: MediaQuery.of(context).size.height * 0.18 - 14,
            right: 22,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SmartCachedImage(
                imageUrl: _liveUser.animatedProfileGif!,
                width: MediaQuery.of(context).size.width * 0.26,
                height: MediaQuery.of(context).size.width * 0.13,
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
        Positioned(
          top: MediaQuery.of(context).size.height * 0.18 +
              ((_liveUser.animatedProfileGif ?? '').isNotEmpty ? 30.0 : 0.0),
          right: 20,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                  width: 105,
                  height: 105,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(colors: [
                        Colors.amber,
                        Colors.orange,
                        Colors.red,
                        Colors.purple,
                        Colors.blue,
                        Colors.green,
                        Colors.amber
                      ]))),
              // أولوية الإطار: النخبة ثم العسكري ثم إطار البروفايل المقتنى
              if ((_liveUser.eliteFrameGif ?? '').isNotEmpty ||
                  (_liveUser.militaryFrameGif ?? '').isNotEmpty ||
                  (_liveUser.currentFrame ?? '').isNotEmpty)
                RoyalAnimatedFrame(
                  frameUrl: (_liveUser.eliteFrameGif?.isNotEmpty == true
                      ? _liveUser.eliteFrameGif!
                      : (_liveUser.militaryFrameGif?.isNotEmpty == true
                          ? _liveUser.militaryFrameGif!
                          : _liveUser.currentFrame!)),
                  size: 107,
                  child: CircleAvatar(
                      radius: 40,
                      backgroundImage: _liveUser.profilePic.isNotEmpty
                          ? NetworkImage(_liveUser.profilePic)
                          : const AssetImage(
                                  'assets/images/avatar_placeholder.png')
                              as ImageProvider),
                )
              else
                Container(
                    width: 95,
                    height: 95,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                    child: CircleAvatar(
                        radius: 45,
                        backgroundImage: _liveUser.profilePic.isNotEmpty
                            ? NetworkImage(_liveUser.profilePic)
                            : const AssetImage(
                                    'assets/images/avatar_placeholder.png')
                                as ImageProvider)),
            ],
          ),
        ),
        // الزخارف — أسفل الصورة الدائرية مباشرة وبنفس حجم البروفايل المتحرك
        if (hasDeco)
          Positioned(
            top: decoTop,
            right: 22,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SmartCachedImage(
                imageUrl: _liveUser.profileDecoGif!,
                width: screenW * 0.26,
                height: screenW * 0.13,
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
        Positioned(
          top: badgesTop,
          left: 0,
          right: 0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildNobleBadge(_liveUser.nobleLevel,
                        onTap: () => _showStatInfo('الرتبة النبيلية',
                            'رتبة ${_liveUser.nobleLevel} — ${_nobleTitle(_liveUser.nobleLevel)}. ترتقي بالنجاح والنشاط داخل المجتمع.')),
                    const SizedBox(width: 28),
                    _buildModernMiniBadge('ROYAL ${_liveUser.userLevel}',
                        Colors.amber, Icons.emoji_events,
                        onTap: () => _showStatInfo('المستوى الملكي',
                            'المستوى ${_liveUser.userLevel} — يرتفع مع نقاط ROYAL XP.')),
                    const SizedBox(width: 28),
                    _buildLikeBadge(),
                    const SizedBox(width: 28),
                    _buildModernMiniBadge('${_liveUser.contribution}',
                        Colors.orange, Icons.shield,
                        onTap: () => _showStatInfo('المساهمة',
                            'نقاط المساهمة من المهام والنشاط والإنجازات داخل التطبيق.')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// زر الإعجاب بالبروفايل — مفعّل فعلياً عبر toggleProfileLike
  /// يعرض عدد اللايكات الحقيقي (profileLikes.length)
  Widget _buildLikeBadge() {
    final isLiked = _liveUser.profileLikes.contains(_currentUserId);
    final likeCount = _liveUser.profileLikes.length;
    final canLike =
        _currentUserId.isNotEmpty && _currentUserId != widget.user.uid;
    return GestureDetector(
      onTap: canLike ? _handleProfileLike : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          gradient: isLiked
              ? const LinearGradient(
                  colors: [Color(0xFFFF4081), Color(0xFFFF1744)])
              : null,
          color: isLiked ? null : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: isLiked
                  ? Colors.redAccent.withValues(alpha: 0.7)
                  : Colors.white24,
              width: 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(isLiked ? Icons.favorite : Icons.favorite_border,
              color: isLiked
                  ? Colors.white
                  : (canLike ? Colors.white70 : Colors.white24),
              size: 18),
          const SizedBox(width: 5),
          Text('$likeCount',
              style: TextStyle(
                  color: isLiked ? Colors.white : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  /// يعرض شرحاً مختصراً للإحصائية عند الضغط عليها
  void _showStatInfo(String title, String body) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 4),
              Text(body,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))));
  }

  String _nobleTitle(String? level) {
    const titles = {
      'N1': 'مواطن',
      'N2': 'نبيل',
      'N3': 'فيكونت',
      'N4': 'كونت',
      'N5': 'دوق',
      'N6': 'ملكي',
    };
    return titles[(level ?? 'N1').toUpperCase()] ?? '';
  }

  Widget _buildModernMiniBadge(String label, Color color, IconData icon,
      {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(label,
            style: const TextStyle(
                color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
      ]),
    );
  }

  /// شارة النبالة الملكية N1-N6 — بنفس تدرج الألوان المستخدم في قائمة المتصلين
  Widget _buildNobleBadge(String? level, {VoidCallback? onTap}) {
    final l = (level ?? 'N1').toUpperCase();
    Color color;
    switch (l) {
      case 'N2':
        color = Colors.blue;
        break;
      case 'N3':
        color = Colors.purple;
        break;
      case 'N4':
        color = Colors.orange;
        break;
      case 'N5':
        color = Colors.red;
        break;
      case 'N6':
        color = AppTheme.royalGold;
        break;
      default:
        color = Colors.white38;
    }
    const nobleTitles = {
      'N1': 'مواطن',
      'N2': 'نبيل',
      'N3': 'فيكونت',
      'N4': 'كونت',
      'N5': 'دوق',
      'N6': 'ملكي',
    };
    final title = nobleTitles[l] ?? '';
    return GestureDetector(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.workspace_premium, color: color, size: 20),
        const SizedBox(height: 4),
        Text(title.isNotEmpty ? title : l,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        if (title.isNotEmpty)
          Text(l,
              style:
                  TextStyle(color: color.withValues(alpha: 0.6), fontSize: 8)),
      ]),
    );
  }

  Widget _buildFloatingInfoBar() {
    double bottomOffset = MediaQuery.of(context).size.height * _sheetPosition;
    return Positioned(
      bottom: bottomOffset + 5,
      left: 0,
      right: 0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 45,
            height: 5,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 5)
                ]),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 12),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.1))),
                        child: Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: [
                                    const Icon(Icons.copy_all_outlined,
                                        color: Colors.white70, size: 16),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                        onTap: () =>
                                            _copyRoyalId(_liveUser.royalId),
                                        child: IDAnimatedText(
                                          idValue: _liveUser.royalId,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14),
                                          iconSize: 14,
                                        )),
                                    if (!_hasPrivilege('hide_country')) ...[
                                      const SizedBox(width: 12),
                                      const Text('|',
                                          style:
                                              TextStyle(color: Colors.white24)),
                                      const SizedBox(width: 12),
                                      Text(
                                          _liveUser.country.isNotEmpty
                                              ? _liveUser.country
                                              : 'المملكة',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13)),
                                    ],
                                    const SizedBox(width: 12),
                                    const Text('|',
                                        style:
                                            TextStyle(color: Colors.white24)),
                                    const SizedBox(width: 12),
                                    Text(
                                        'المشجعون: ${_liveUser.followers.length}',
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 13)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                  color:
                                      Colors.greenAccent.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(10)),
                              child: Builder(builder: (context) {
                                if (_hasPrivilege('hide_last_seen') ||
                                    _liveUser.vipIncognito ||
                                    !_liveUser.showOnlineStatus) {
                                  return const Text('مخفي',
                                      style: TextStyle(
                                          color: Colors.white38, fontSize: 11));
                                }
                                if (_liveUser.isCurrentlyOnline) {
                                  return const Text('نشط الآن',
                                      style: TextStyle(
                                          color: Colors.greenAccent,
                                          fontSize: 11));
                                }
                                final lastSeen = _liveUser.lastSeen;
                                return Text(
                                    lastSeen != null
                                        ? _formatLastSeen(lastSeen)
                                        : 'نشط الآن',
                                    style: const TextStyle(
                                        color: Colors.greenAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold));
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                VerifiedIdBadge(
                  isVerified:
                      _liveUser.isVerified || _hasPrivilege('account_verify'),
                  verificationColor: _liveUser.verificationColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// زر "في الغرفة الآن" — يُعرض داخل صفحة البروفايل أسفل إحصائيات الأعضاء
  Widget _buildRoomButton() {
    return GestureDetector(
      onTap: _navigateToUserRoom,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xFFFF0080), Color(0xFFFF4DAB)]),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: const Color(0xFFFF0080).withValues(alpha: 0.4),
                  blurRadius: 12,
                  spreadRadius: 1)
            ]),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.live_tv, color: Colors.white, size: 16),
          SizedBox(width: 6),
          Text('في الغرفة الآن',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12))
        ]),
      ),
    );
  }

  /// صف الاسم + التوثيق + الشارات — متمركز ومرن، أعلى إحصائيات الأعضاء
  Widget _buildProfileTitleRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.55),
              child: Text(
                  '${_hasPrivilege('crowned_title') ? '👑 ' : ''}${_liveUser.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: _hasPrivilege('glowing_name')
                          ? const Color(0xFFFFD700)
                          : Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      shadows: _hasPrivilege('glowing_name')
                          ? const [
                              Shadow(color: Color(0x88FFD700), blurRadius: 8)
                            ]
                          : null)),
            ),
            if (_liveUser.activeBadge != null) ...[
              const SizedBox(width: 5),
              _buildActiveBadgeDisplay(_liveUser.activeBadge!)
            ],
            if (_liveUser.isVerified || _hasPrivilege('account_verify'))
              const Padding(
                  padding: EdgeInsets.only(right: 5),
                  child: Icon(Icons.verified, color: Colors.blue, size: 20)),
            if (_liveUser.isVipActive)
              Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _buildRoleChip(
                      'VIP', const Color(0xFFE91E63), Icons.diamond)),
            if (_liveUser.isOwner)
              Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _buildRoleChip('مالك', const Color(0xFFFFD700),
                      Icons.workspace_premium)),
            if (_liveUser.isAgent)
              Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _buildRoleChip('وكيل', Colors.teal, Icons.badge)),
            if (_liveUser.activeTitleName?.isNotEmpty == true)
              ActiveTitleDisplay(
                titleId: _liveUser.activeTitleId,
                imageUrl: _liveUser.activeTitleImageUrl,
                imageWidth: 66,
                imageHeight: 38,
              ),
          ]),
        ),
      ),
    );
  }

  Widget _buildTopButtons() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
                icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
                onPressed: () => Navigator.pop(context)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.user.uid == _currentUserId)
                  IconButton(
                      icon: const Icon(Icons.edit_note,
                          color: Colors.white, size: 30),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EditProfilePage()));
                      }),
                IconButton(
                    icon: const Icon(Icons.more_vert,
                        color: Colors.white, size: 25),
                    onPressed: _showProfileOptions),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveBadgeDisplay(String activeBadge) {
    if (activeBadge.startsWith('http')) {
      return SmartCachedImage(
          imageUrl: activeBadge, width: 22, height: 22, fit: BoxFit.contain);
    }
    return Text(activeBadge, style: const TextStyle(fontSize: 18));
  }

  /// شارة صغيرة بجانب الاسم لدور المستخدم (VIP / مالك / وكيل)
  Widget _buildRoleChip(String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 12),
        const SizedBox(width: 3),
        Text(label,
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.bold)),
      ]),
    );
  }

  Widget _buildDraggableContent() {
    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (notification) {
        setState(() => _sheetPosition = notification.extent);
        return true;
      },
      child: DraggableScrollableSheet(
        initialChildSize: 0.4,
        minChildSize: 0.38,
        maxChildSize: 0.95,
        snap: true,
        builder: (context, scrollController) {
          return Container(
            decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
            child: CustomScrollView(
              controller: scrollController,
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      const SizedBox(height: 25),
                      _buildProfileTitleRow(),
                      const SizedBox(height: 10),
                      _buildStatsBar(),
                      _buildBioHeader(),
                      _buildTabBar(),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 150),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      if (_tabController.index == 0)
                        _buildProfileTab()
                      else if (_tabController.index == 1)
                        _buildRadianceTab()
                      else
                        _buildMomentsTab(),
                    ]),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatsBar() {
    // إخفاء الإحصائيات من الزوار (تظهر فقط لصاحب البروفايل)
    final isOwnProfile = _currentUserId == widget.user.uid;

    if (!isOwnProfile) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(
              child: _statItem(
                  'الزوار',
                  '$_visitorsCount',
                  () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const VisitorsPage())))),
          Expanded(
              child: _statItem(
                  'الأصدقاء',
                  '$_friendsCount',
                  () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FriendsListsPage())))),
          Expanded(
              child: _statItem(
                  'المتابعة',
                  '$_followingCount',
                  () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FriendsListsPage(
                              initialIndex: 1))))),
          Expanded(
              child: _statItem(
                  'المعجبون',
                  '$_followersCount',
                  () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FriendsListsPage(
                              initialIndex: 2))))),
        ],
      ),
    );
  }

  Widget _statItem(String label, String value, VoidCallback onTap) {
    return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white),
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(fontSize: 12, color: Colors.white38),
              overflow: TextOverflow.ellipsis)
        ]));
  }

  /// العمر المعروض: من تاريخ الميلاد (ملفك) أو حقل age المحسوب في الملف العام
  int _displayAge() {
    if (_liveUser.birthDate != null) return _calculateAge(_liveUser.birthDate);
    return _liveUser.age ?? 0;
  }

  Widget _buildBioHeader() {
    final currentLevel =
        _liveUser.userLevel.clamp(1, _levelThresholds.length).toInt();
    final currentXp = _liveUser.royalXP.clamp(0, _levelThresholds.last).toInt();
    final currentLevelXp = _levelThresholds[currentLevel - 1];
    final nextLevelXp = currentLevel < _levelThresholds.length
        ? _levelThresholds[currentLevel]
        : currentLevelXp;
    final levelRange = nextLevelXp - currentLevelXp;
    final progress = levelRange > 0
        ? ((currentXp - currentLevelXp) / levelRange).clamp(0.0, 1.0)
        : 1.0;
    final age = _displayAge();
    final hasGender = _liveUser.gender == 'ذكر' || _liveUser.gender == 'أنثى';
    final isMale = _liveUser.gender == 'ذكر';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // محفظة النجوم والنقاط — بيانات حقيقية من الملف
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(children: [
            _buildCurrencyChip(Icons.stars_rounded, '${_liveUser.stars}',
                const Color(0xFFFFC107)),
            if (_hasActiveRoom) ...[
              const SizedBox(width: 8),
              _buildRoomButton(),
            ],
            const SizedBox(width: 8),
            _buildCurrencyChip(Icons.circle_outlined, '${_liveUser.points}',
                const Color(0xFF26C6DA)),
            if (_liveUser.isVipActive && _liveUser.vipExpiryDate != null) ...[
              const SizedBox(width: 8),
              _buildCurrencyChip(
                  Icons.diamond_outlined,
                  'VIP حتى ${intl.DateFormat('yyyy-MM-dd').format(_liveUser.vipExpiryDate!.toLocal())}',
                  const Color(0xFFE91E63)),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
              child: Text(
                  _liveUser.bio.isNotEmpty
                      ? _liveUser.bio
                      : "لا يوجد توقيع حالياً لمواطن رويال دور",
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 14, height: 1.5))),
          if (hasGender || age > 0) ...[
            const SizedBox(width: 12),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                    color: isMale
                        ? Colors.blue.withValues(alpha: 0.3)
                        : Colors.pink.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(15)),
                child: Row(children: [
                  if (hasGender)
                    Icon(isMale ? Icons.male : Icons.female,
                        color: Colors.white, size: 14),
                  if (hasGender && age > 0) const SizedBox(width: 6),
                  if (age > 0)
                    Text('$age',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold))
                ])),
          ],
        ]),
        if (_liveUser.zodiac.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('البرج الفلكي: ${_liveUser.zodiac}',
                  style: const TextStyle(
                      color: AppTheme.royalGold,
                      fontSize: 12,
                      fontWeight: FontWeight.bold))),
        const SizedBox(height: 15),
        Row(children: [
          const Text('ROYAL LV.',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.amber,
                  fontSize: 12)),
          Text('$currentLevel',
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontSize: 12)),
          const SizedBox(width: 12),
          Expanded(
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.white10,
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(Colors.amber),
                      minHeight: 8))),
          const SizedBox(width: 12),
          Text('${(progress * 100).round()}%',
              style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                  fontWeight: FontWeight.bold)),
        ]),
      ]),
    );
  }

  /// شارة عملة صغيرة (نجوم / نقاط / اشتراك)
  Widget _buildCurrencyChip(IconData icon, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 5),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold)),
      ]),
    );
  }

  TabBar _buildTabBar() {
    return TabBar(
        controller: _tabController,
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white38,
        indicatorColor: AppTheme.royalGold,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorWeight: 4,
        tabs: const [
          Tab(text: 'ملف التعريف'),
          Tab(text: 'تألق'),
          Tab(text: 'لحظات')
        ]);
  }

  Widget _buildProfileTab() {
    return Column(
      children: [
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader('العائلة الملكية', '')),
        _buildFamilyBanner(),
        if (_currentUserId == widget.user.uid) ...[
          Padding(
              padding: const EdgeInsets.all(20),
              child: _buildSectionHeader('آخر الزوار', '')),
          _buildRecentVisitors(),
        ],
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader('معلومات واهتمامات', '')),
        Center(
            child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _liveUser.tags.isNotEmpty
                    ? _liveUser.tags.map((tag) => _buildTagChip(tag)).toList()
                    : [_buildTagChip('لم يتم اختيار اهتمامات ⚖️')])),
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader('البصمة الصوتية', '')),
        _buildVoiceBioWidget(),
        const SizedBox(height: 25),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _buildSectionHeader('شركائي المقربون',
                _currentUserId == widget.user.uid ? 'تعديل' : '',
                onTap: _currentUserId == widget.user.uid
                    ? _showPartnerPicker
                    : null)),
        _buildPartnersWidget(),
      ],
    );
  }

  Widget _buildVoiceBioWidget() {
    final hasVoiceBio = (_liveUser.voiceBioUrl ?? '').isNotEmpty;
    return GestureDetector(
      onTap: hasVoiceBio ? _playVoiceBio : null,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
        child: Row(children: [
          Icon(
              _isPlayingVoice
                  ? Icons.pause_circle_filled
                  : Icons.play_circle_fill,
              color: hasVoiceBio ? AppTheme.royalGold : Colors.white24,
              size: 35),
          const SizedBox(width: 12),
          Expanded(
              child: hasVoiceBio
                  ? _VoiceEqualizer(active: _isPlayingVoice)
                  : const Center(
                      child: Text('لا توجد بصمة صوتية',
                          style:
                              TextStyle(color: Colors.white24, fontSize: 12)))),
          const SizedBox(width: 10),
          Text(hasVoiceBio ? 'استمع' : '—',
              style: TextStyle(
                  color: hasVoiceBio ? AppTheme.royalGold : Colors.white24,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  Widget _buildPartnersWidget() {
    if (_partners.isEmpty) {
      final isOwn = _currentUserId == widget.user.uid;
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(20),
              child: isOwn
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('لم تختر شركاء مقربين بعد',
                          style:
                              TextStyle(color: Colors.white38, fontSize: 13)),
                      const SizedBox(height: 10),
                      TextButton.icon(
                          onPressed: _showPartnerPicker,
                          icon: const Icon(Icons.favorite_border,
                              color: AppTheme.royalGold, size: 18),
                          label: const Text('اختيار الشركاء',
                              style: TextStyle(color: AppTheme.royalGold))),
                    ])
                  : const Text('لم يختر شركاء مقربين بعد',
                      style: TextStyle(color: Colors.white38, fontSize: 13))));
    }
    return SizedBox(
        height: 120,
        child: Stack(children: [
          CustomPaint(
              size: const Size(double.infinity, 120),
              painter: RelationshipLinesPainter(itemCount: _partners.length)),
          // تمرير أفقي: حتى 6 شركاء لا يتسعوا في سطر واحد
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: _partners
                    .map((p) =>
                        SizedBox(width: 92, child: PartnerItem(partner: p)))
                    .toList()),
          ),
        ]));
  }

  Widget _buildRadianceTab() {
    final isOwn = _currentUserId == widget.user.uid;
    return Column(
      children: [
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader(
                'اللقب الملكي الشرفي', isOwn ? 'تغيير' : '',
                onTap: isOwn ? _showChangeHonoraryTitleDialog : null)),
        Center(
            child: RankBadge(
                label: _liveUser.honoraryTitle ??
                    _liveUser.familyRole ??
                    'عضو ملكي',
                color: Colors.white12,
                icon: Icons.military_tech_rounded)),
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader(
                'أوسمة الاستحقاق (${_userBadges.length})',
                isOwn ? 'رؤية الكل' : '',
                onTap: isOwn
                    ? () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const BadgesPage()))
                    : null)),
        if (_userBadges.isEmpty)
          const Center(
              child: Text('لا توجد أوسمة مكتسبة حتى الآن',
                  style: TextStyle(color: Colors.white38, fontSize: 13)))
        else
          GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.72),
              itemCount: _userBadges.length,
              itemBuilder: (context, index) =>
                  _buildBadgeTile(_userBadges[index], index)),
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader('سجل المعارك', '')),
        _buildBattleStats(),
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader(
                'المركبات الخاصة (${_userVehicles.length})', 'عرض الكل',
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            UserVehiclesPage(userId: widget.user.uid))))),
        if (_userVehicles.isEmpty)
          const Center(
              child: Text('لا توجد مركبات خاصة حتى الآن',
                  style: TextStyle(color: Colors.white38, fontSize: 13)))
        else
          GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12),
              itemCount: _userVehicles.length,
              itemBuilder: (context, index) {
                final vehicle = _userVehicles[index];
                return GestureDetector(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              UserVehiclesPage(userId: widget.user.uid))),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.royalGold.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 80,
                          width: double.infinity,
                          child: vehicle['imageUrl'] != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: (vehicle['vehicleType'] ?? 'gif') ==
                                          'gif'
                                      ? AnimatedVehiclePreview(
                                          url: vehicle['imageUrl'],
                                          type: 'gif',
                                          width: double.infinity,
                                          height: 80,
                                          fit: BoxFit.cover,
                                        )
                                      : SmartNetworkImage(
                                          vehicle['imageUrl'],
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error,
                                                  stackTrace) =>
                                              const Icon(Icons.directions_car,
                                                  color: AppTheme.royalGold,
                                                  size: 40),
                                        ),
                                )
                              : const Center(
                                  child: Icon(Icons.directions_car,
                                      color: AppTheme.royalGold, size: 40)),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            vehicle['name'] ?? 'مركبة',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
        Padding(
            padding: const EdgeInsets.all(20),
            child: _buildSectionHeader(
                'هدايا الغرف (${_userGifts.length})', 'رؤية الكل',
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            UserGiftsPage(userId: widget.user.uid))))),
        if (_userGifts.isEmpty)
          const Center(
              child: Text('لا توجد هدايا مستلمة حتى الآن',
                  style: TextStyle(color: Colors.white38, fontSize: 13)))
        else
          GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78),
              itemCount: _userGifts.length > 8 ? 8 : _userGifts.length,
              itemBuilder: (context, index) {
                final gift = _userGifts[index];
                return GiftItem(
                    index: index,
                    icon: Icons.card_giftcard,
                    color: Colors.pinkAccent,
                    name: gift['name'] ?? 'هدية ملكية',
                    imageUrl: gift['imageUrl'],
                    count: gift['count'] ?? 1,
                    onTap: () => _showGiftDetails(gift));
              }),
      ],
    );
  }

  /// استعلام لحظات الملف: الملف الشخصي يعرض كل منشوراته، والزائر يرى العامة
  /// بالإضافة إلى ما أتاحه صاحب الملف له صراحةً (visibleTo)
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _momentsStream() {
    final authorId = widget.user.uid;
    if (_currentUserId == authorId) {
      return FirebaseFirestore.instance
          .collection('posts')
          .where('authorId', isEqualTo: authorId)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map((snap) => snap.docs);
    }
    final publicStream = FirebaseFirestore.instance
        .collection('posts')
        .where('authorId', isEqualTo: authorId)
        .where('privacy', isEqualTo: 'public')
        .snapshots()
        .map((snap) => snap.docs);
    // بلا orderBy/authorId في الاستعلام لتفادي الحاجة لفهرس مركّب —
    // نرشّح الكاتب في الكود (نفس نهج _mergeVisibleToMePosts)
    final visibleStream = _currentUserId.isEmpty
        ? Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>.value(
            const [])
        : FirebaseFirestore.instance
            .collection('posts')
            .where('visibleTo', arrayContains: _currentUserId)
            .limit(300)
            .snapshots()
            .map((snap) => snap.docs
                .where((d) => d.data()['authorId'] == authorId)
                .toList());

    late final StreamController<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
        controller;
    StreamSubscription<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? subA;
    StreamSubscription<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? subB;
    List<QueryDocumentSnapshot<Map<String, dynamic>>> lastA = const [];
    List<QueryDocumentSnapshot<Map<String, dynamic>>> lastB = const [];

    int timeOf(QueryDocumentSnapshot<Map<String, dynamic>> d) {
      final v = d.data()['createdAt'];
      if (v is Timestamp) return v.millisecondsSinceEpoch;
      return PostModel.fromMap(d.data(), d.id).createdAt.millisecondsSinceEpoch;
    }

    void emit() {
      final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final d in lastA) {
        byId[d.id] = d;
      }
      for (final d in lastB) {
        byId[d.id] = d;
      }
      final docs = byId.values.toList()
        ..sort((a, b) => timeOf(b).compareTo(timeOf(a)));
      if (!controller.isClosed) controller.add(docs);
    }

    controller = StreamController.broadcast(
      onListen: () {
        subA = publicStream.listen((d) {
          lastA = d;
          emit();
        }, onError: controller.addError);
        subB = visibleStream.listen((d) {
          lastB = d;
          emit();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return controller.stream;
  }

  Widget _buildMomentsTab() {
    // اللحظات مرئية فقط لأصحابها أو من هم في شبكة علاقاتهم
    // (متابع أو صديق) — لا تظهر لأي زائر آخر حتى لو كان الحساب عاماً
    final isOwn = _currentUserId == widget.user.uid;
    final isConnected = isOwn || _isFriend || _isFollowing;
    if (!isConnected) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, color: Colors.white38, size: 40),
            SizedBox(height: 8),
            Text(
              'اللحظات متاحة للمتابعين والأصدقاء فقط',
              style: TextStyle(color: Colors.white38, fontSize: 13),
            ),
          ],
        ),
      );
    }
    return StableStreamBuilder<
        List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: _momentsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: AppTheme.royalGold));
        }
        if (snapshot.hasError) {
          return const Center(
              child: Text('تعذر تحميل اللحظات حالياً',
                  style: TextStyle(color: Colors.white38, fontSize: 13)));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(
              child: Text('لا توجد لحظات ملكية مسجلة',
                  style: TextStyle(color: Colors.white38, fontSize: 13)));
        }
        final posts = snapshot.data!
            .map((doc) =>
                PostModel.fromMap(doc.data(), doc.id))
            .toList();
        return Column(
            children: posts
                .map((post) => Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                    child: _buildMomentCard(post)))
                .toList());
      },
    );
  }

  Widget _buildRecentVisitors() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(widget.user.uid)
          .collection('visitors')
          .orderBy('timestamp', descending: true)
          .limit(6)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text('لا يوجد زوار مؤخراً',
                  style: TextStyle(color: Colors.white38, fontSize: 12)));
        }
        final idsKey = docs.map((d) => d.id).join(',');
        // كاش بسيط: لا نعيد جلب البروفايلات إلا عند تغيّر قائمة الزوار
        if (_visitorProfilesKey != idsKey) {
          _visitorProfilesKey = idsKey;
          _visitorProfilesFuture = _firestoreService
              .getPublicUserProfiles(docs.map((d) => d.id).toList());
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: FutureBuilder<Map<String, UserModel>>(
              future: _visitorProfilesFuture,
              builder: (context, profilesSnap) {
                final profiles = profilesSnap.data ?? {};
                return Row(
                    children: docs.map((doc) {
                  final pic = profiles[doc.id]?.profilePic ?? '';
                  return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: CircleAvatar(
                          radius: 22,
                          backgroundColor: Colors.white10,
                          backgroundImage:
                              pic.isNotEmpty ? NetworkImage(pic) : null,
                          child: pic.isEmpty
                              ? const Icon(Icons.person,
                                  size: 20, color: Colors.white38)
                              : null));
                }).toList());
              }),
        );
      },
    );
  }

  Widget _buildFamilyBanner() {
    if (_userFamily == null) {
      return Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05))),
          child: const Center(
              child: Text('لم ينضم لعائلة ملكية بعد',
                  style: TextStyle(color: Colors.white38, fontSize: 13))));
    }
    return Container(
        height: 110,
        margin: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10)],
            gradient: const LinearGradient(
                colors: [Color(0xFF4C1D95), Color(0xFF1E293B)])),
        child: Stack(children: [
          Positioned(
              right: 20,
              top: 0,
              bottom: 0,
              child: Row(children: [
                Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_userFamily!.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18)),
                      const Text('عائلة رويال المعتمدة',
                          style: TextStyle(color: Colors.white70, fontSize: 10))
                    ]),
                const SizedBox(width: 20),
                Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                        color: Colors.white10, shape: BoxShape.circle),
                    child: CircleAvatar(
                        radius: 38,
                        backgroundImage: _userFamily!.logoUrl.isNotEmpty
                            ? NetworkImage(_userFamily!.logoUrl)
                            : const AssetImage(
                                    'assets/images/avatar_placeholder.png')
                                as ImageProvider))
              ])),
          Positioned(
              left: 20,
              top: 0,
              bottom: 0,
              child: Center(
                  child: Row(children: [
                const Icon(Icons.group, color: Colors.white, size: 18),
                const SizedBox(width: 5),
                Text('${_userFamily!.memberCount}/${_userFamily!.maxMembers}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold))
              ])))
        ]));
  }

  /// عرض تفاصيل هدية مستلمة ببياناتها الحقيقية (صورة/عدد/آخر مرسل/تاريخ)
  void _showGiftDetails(Map<String, dynamic> gift) {
    final name = gift['name']?.toString() ?? 'هدية ملكية';
    final imageUrl = gift['imageUrl']?.toString() ?? '';
    final count = (gift['count'] as num?)?.toInt() ?? 1;
    final senderName = gift['senderName']?.toString();
    final sentAt = gift['sentAt'];
    final dateText = sentAt is Timestamp
        ? intl.DateFormat('yyyy-MM-dd').format(sentAt.toDate())
        : null;

    showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
            padding: const EdgeInsets.all(25),
            decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  height: 5,
                  width: 40,
                  decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(5))),
              const SizedBox(height: 25),
              if (imageUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SmartCachedImage(
                    imageUrl: imageUrl,
                    width: 120,
                    height: 120,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => const Icon(Icons.card_giftcard,
                        color: Colors.pinkAccent, size: 90),
                  ),
                )
              else
                const Icon(Icons.card_giftcard,
                    color: Colors.pinkAccent, size: 90),
              const SizedBox(height: 20),
              Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _detailChip('العدد', 'x$count', Colors.pinkAccent),
                  if (senderName != null && senderName.isNotEmpty)
                    _detailChip('آخر مرسل', senderName, Colors.amber),
                  if (dateText != null)
                    _detailChip('آخر هدية', dateText, Colors.white70),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                  'هدايا الغرف الملكية تعكس مكانة العضو داخل مجتمع رويال دور.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.5)),
              const SizedBox(height: 30),
              ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.pinkAccent,
                      minimumSize: const Size(double.infinity, 55),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30))),
                  child: const Text('إغلاق التفاصيل',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)))
            ]))));
  }

  Widget _detailChip(String label, String value, Color color) {
    return ConstrainedBox(
      constraints:
          BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('$label: ',
              style: const TextStyle(color: Colors.white38, fontSize: 11)),
          Flexible(
            child: Text(value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
    );
  }

  /// بطاقة وسام في شبكة الأوسمة — يدعم أيقونة صورة أو إيموجي
  Widget _buildBadgeTile(Map<String, dynamic> badge, int index) {
    final name = badge['name']?.toString() ?? 'وسام رويال';
    final icon = badge['icon']?.toString() ?? '';
    final isImage = badge['isImage'] == true || icon.startsWith('http');
    final acquiredAt = badge['acquiredAt'];

    return GestureDetector(
      onTap: () => _showBadgeDetails(badge),
      child: LayoutBuilder(builder: (context, constraints) {
        // حجم ديناميكي: لا يتجاوز عرض الخلية في الشبكة
        final size = constraints.maxWidth < 75 ? constraints.maxWidth : 75.0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: size,
              width: size,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white,
                    Colors.amber.withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.1), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.amber.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: isImage && icon.isNotEmpty
                    ? SmartCachedImage(
                        imageUrl: icon,
                        width: size * 0.55,
                        height: size * 0.55,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) => Icon(
                            Icons.workspace_premium,
                            color: Colors.amber,
                            size: size * 0.5),
                      )
                    : Text(icon.isNotEmpty ? icon : '🏅',
                        style: TextStyle(fontSize: size * 0.45)),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: size,
              child: Text(name,
                  style: const TextStyle(
                      fontSize: 8,
                      color: Colors.amber,
                      fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center),
            ),
            if (acquiredAt is Timestamp)
              Text(intl.DateFormat('yyyy-MM-dd').format(acquiredAt.toDate()),
                  style: const TextStyle(color: Colors.white24, fontSize: 7)),
          ],
        );
      }),
    );
  }

  /// عرض تفاصيل وسام حقيقي (اسم/فئة/تاريخ acquisition)
  void _showBadgeDetails(Map<String, dynamic> badge) {
    final name = badge['name']?.toString() ?? 'وسام رويال';
    final icon = badge['icon']?.toString() ?? '';
    final isImage = badge['isImage'] == true || icon.startsWith('http');
    final category = badge['category']?.toString() ?? '';
    final acquiredAt = badge['acquiredAt'];
    final dateText = acquiredAt is Timestamp
        ? intl.DateFormat('yyyy-MM-dd').format(acquiredAt.toDate())
        : null;
    const categoryLabels = {
      'achievement': 'إنجاز',
      'badge': 'وسام ملكي',
      'activity': 'نشاط',
    };

    showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
            padding: const EdgeInsets.all(25),
            decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  height: 5,
                  width: 40,
                  decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(5))),
              const SizedBox(height: 25),
              if (isImage && icon.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SmartCachedImage(
                    imageUrl: icon,
                    width: 100,
                    height: 100,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => const Icon(
                        Icons.workspace_premium,
                        color: Colors.amber,
                        size: 80),
                  ),
                )
              else
                Text(icon.isNotEmpty ? icon : '🏅',
                    style: const TextStyle(fontSize: 80)),
              const SizedBox(height: 20),
              Text(name,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (categoryLabels.containsKey(category))
                    _detailChip(
                        'الفئة', categoryLabels[category]!, Colors.amber),
                  if (dateText != null)
                    _detailChip('حصل عليه', dateText, Colors.white70),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                  'الأوسمة تُمنح تلقائياً عند تحقيق الإنجازات أو تُقتنى من المتجر الملكي.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.5)),
              const SizedBox(height: 30),
              ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber,
                      minimumSize: const Size(double.infinity, 55),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30))),
                  child: const Text('إغلاق التفاصيل',
                      style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)))
            ]))));
  }

  Widget _buildSectionHeader(String title, String trailing,
      {VoidCallback? onTap}) {
    return SectionHeader(title: title, trailing: trailing, onTap: onTap);
  }

  Widget _buildMomentCard(PostModel post) {
    final bool isLiked = post.likes.contains(_currentUserId);
    return Card(
      margin: const EdgeInsets.only(bottom: 18),
      elevation: 0,
      color: Colors.white.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
            leading: CircleAvatar(
                backgroundImage: post.authorPic.isNotEmpty
                    ? NetworkImage(post.authorPic)
                    : null),
            title: Row(children: [
              Text(post.authorName,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.white)),
              const SizedBox(width: 10),
              RankBadge(
                  label: '${_liveUser.charm}',
                  color: Colors.pink,
                  icon: Icons.favorite)
            ]),
            subtitle: Text(
                intl.DateFormat('yyyy-MM-dd HH:mm').format(post.createdAt),
                style: const TextStyle(fontSize: 11, color: Colors.white38))),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
            child: MentionTagText(post.content,
                style: const TextStyle(color: Colors.white70, height: 1.4))),
        if (post.imageUrl != null)
          Padding(
              padding: const EdgeInsets.all(12),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: SmartNetworkImage(post.imageUrl!,
                      width: double.infinity, fit: BoxFit.cover))),
        Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              GestureDetector(
                  onTap: () => _togglePostLike(post),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                          color: isLiked
                              ? Colors.red.withValues(alpha: 0.1)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(15)),
                      child: Row(children: [
                        Icon(isLiked ? Icons.favorite : Icons.favorite_border,
                            size: 20,
                            color: isLiked ? Colors.red : Colors.white38),
                        const SizedBox(width: 6),
                        Text('${post.likes.length}',
                            style: TextStyle(
                                color: isLiked ? Colors.red : Colors.white38,
                                fontWeight: FontWeight.bold))
                      ]))),
              const SizedBox(width: 15),
              GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    openCommentsSheet(context, post);
                  },
                  child: Row(children: [
                    const Icon(Icons.chat_bubble_outline,
                        size: 20, color: Colors.white38),
                    const SizedBox(width: 6),
                    Text('${post.commentCount}',
                        style: const TextStyle(
                            color: Colors.white38, fontWeight: FontWeight.bold))
                  ])),
              const Spacer(),
              IconButton(
                  icon: const Icon(Icons.report_gmailerrorred_rounded,
                      size: 20, color: Colors.white38),
                  onPressed: () async {
                    await _firestoreService.reportEntity(
                      reporterId: _currentUserId,
                      targetId: post.id,
                      type: 'post',
                      reason: 'Inappropriate content in Moments',
                      content: post.content,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('تم إرسال بلاغ عن هذا المنشور 🛡️')));
                    }
                  }),
              IconButton(
                  icon: const Icon(Icons.share_outlined,
                      size: 20, color: Colors.white38),
                  onPressed: () => _sharePost(post))
            ]))
      ]),
    );
  }

  Widget _buildTagChip(String label) {
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
        child: Text(label,
            style: const TextStyle(
                fontSize: 13,
                color: Colors.white70,
                fontWeight: FontWeight.w500)));
  }

  Widget _buildBattleStats() {
    return BattleStatsWidget(
      battleWins: _liveUser.battleWins,
      battleLosses: _liveUser.battleLosses,
      voiceRoomWins: _liveUser.voiceRoomWins,
      voiceRoomLosses: _liveUser.voiceRoomLosses,
    );
  }

  Widget _buildBottomActionButtons() {
    if (widget.user.uid == _currentUserId) return const SizedBox.shrink();
    return Positioned(
      bottom: 40,
      left: 20,
      right: 20,
      child: Row(children: [
        if (_isFriend) ...[
          Expanded(
              child: ElevatedButton.icon(
                  onPressed: () async {
                    if (_currentUserId.isEmpty) return;
                    try {
                      final roomId =
                          await _firestoreService.ensureChatRoomExists(
                              _currentUserId, widget.user.uid);
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => IndividualChatPage(
                                  otherUser: _liveUser, roomId: roomId)));
                    } catch (e) {
                      debugPrint('Error opening chat from profile: $e');
                    }
                  },
                  icon: const Icon(Icons.chat, color: Colors.white),
                  label: const Text('مراسلة',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4C1D95),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30))))),
          const SizedBox(width: 12),
        ],
        Expanded(
            child: ElevatedButton.icon(
                onPressed: _handleFriendAction,
                icon: Icon(
                    _isFriend
                        ? Icons.people
                        : (_hasPendingRequest
                            ? Icons.hourglass_top
                            : Icons.person_add_alt_1),
                    color: Colors.white),
                label: Text(
                    _isFriend
                        ? 'صديق ملكي'
                        : (_hasPendingRequest ? 'قيد الطلب' : 'إضافة صديق'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                style: ElevatedButton.styleFrom(
                    backgroundColor: _isFriend
                        ? Colors.blueGrey.withValues(alpha: 0.5)
                        : (_hasPendingRequest
                            ? Colors.orange
                            : const Color(0xFF00C853)),
                    elevation: 5,
                    shadowColor: Colors.black26,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30))))),
        const SizedBox(width: 15),
        Expanded(
            child: ElevatedButton.icon(
                onPressed: _toggleFollow,
                icon: Icon(_isFollowing ? Icons.check : Icons.add,
                    color: Colors.white),
                label: Text(_isFollowing ? 'متابع' : 'متابعة',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                style: ElevatedButton.styleFrom(
                    backgroundColor: _isFollowing
                        ? Colors.grey.withValues(alpha: 0.5)
                        : const Color(0xFF03A9F4),
                    elevation: 5,
                    shadowColor: Colors.black26,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30))))),
      ]),
    );
  }
}

/// مؤشر صوتي متحرك يعكس حالة تشغيل البصمة الصوتية
class _VoiceEqualizer extends StatefulWidget {
  final bool active;
  const _VoiceEqualizer({required this.active});

  @override
  State<_VoiceEqualizer> createState() => _VoiceEqualizerState();
}

class _VoiceEqualizerState extends State<_VoiceEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          children: List.generate(25, (index) {
            // ارتفاع متحرك بترددات مختلفة لكل شريط عند التشغيل
            final wave = widget.active
                ? (0.35 +
                    0.65 *
                        (0.5 +
                            0.5 *
                                (index.isEven
                                    ? _controller.value
                                    : 1 - _controller.value)))
                : 0.25;
            final idle = 0.3 + 0.15 * ((index % 5) / 5);
            final height =
                (widget.active ? 4 + wave * 20 : 3 + idle * 8).clamp(3.0, 26.0);
            return Expanded(
              child: Container(
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(
                    color: AppTheme.royalGold
                        .withValues(alpha: widget.active ? 0.85 : 0.2),
                    borderRadius: BorderRadius.circular(2)),
              ),
            );
          }),
        );
      },
    );
  }
}

class RelationshipLinesPainter extends CustomPainter {
  final int itemCount;
  const RelationshipLinesPainter({this.itemCount = 0});

  @override
  void paint(Canvas canvas, Size size) {
    if (itemCount <= 0) return;
    final paint = Paint()
      ..color = Colors.pinkAccent.withValues(alpha: 0.2)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final heartPaint = Paint()
      ..color = Colors.pinkAccent.withValues(alpha: 0.5);

    // خطوط ناعمة من المنتصف السفلي نحو كل شريك حسب موقعه الفعلي في الصف
    final count = itemCount.clamp(1, 8);
    for (var i = 0; i < count; i++) {
      final t = count == 1 ? 0.5 : i / (count - 1);
      final x = size.width * (0.08 + t * 0.84);
      final path = Path();
      path.moveTo(size.width * 0.5, size.height * 0.95);
      path.quadraticBezierTo(
          size.width * 0.5, size.height * 0.45, x, size.height * 0.12);
      canvas.drawPath(path, paint);
      canvas.drawCircle(Offset(x, size.height * 0.1), 3, heartPaint);
    }
  }

  @override
  bool shouldRepaint(covariant RelationshipLinesPainter oldDelegate) =>
      oldDelegate.itemCount != itemCount;
}
