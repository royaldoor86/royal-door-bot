import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../services/notifications_service.dart';
import '../../../services/social_service.dart';
import '../../../services/wallet_service.dart';
import '../../profile/user_details_view_page.dart';
import '../../../models/user_model.dart';
import 'package:flutter/services.dart';
import '../../../models/chat_model.dart';
import '../../../services/firestore_service.dart';
import '../royal_quest/theme/app_theme.dart';
import '../royal_quest/providers/game_provider.dart';
import 'royal_xo_provider.dart';
import 'royal_xo_game.dart';
import 'royal_xo_screen.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class RoyalXoPrivateRoomPage extends StatefulWidget {
  final String currency;
  final int entryCost;
  final int rewardAmount;

  const RoyalXoPrivateRoomPage({
    super.key,
    required this.currency,
    required this.entryCost,
    required this.rewardAmount,
  });

  @override
  State<RoyalXoPrivateRoomPage> createState() => _RoyalXoPrivateRoomPageState();
}

class _RoyalXoPrivateRoomPageState extends State<RoyalXoPrivateRoomPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirestoreService _firestoreService = FirestoreService();
  String? _roomId;
  bool _isCreating = true;
  RoyalXoProvider? _xoProvider;
  GameProvider? _gameProvider;

  @override
  void initState() {
    super.initState();
    _createRoom();
    
    // إضافة مستمع لمراقبة حالة الغرفة والانتقال للعبة عند دخول الخصم
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<RoyalXoProvider>(context, listen: false);
      _xoProvider = provider;
      provider.addListener(_handleStatusChange);
      _gameProvider = Provider.of<GameProvider>(context, listen: false);
    });
  }

  @override
  void dispose() {
    // إزالة المستمع عند إغلاق الصفحة
    _xoProvider?.removeListener(_handleStatusChange);
    super.dispose();
  }

  void _handleStatusChange() {
    final provider = _xoProvider;
    final gameProvider = _gameProvider;
    if (provider == null || gameProvider == null) return;
    if (provider.status == GameStatus.playing && mounted) {
      // إزالة المستمع قبل الانتقال لتجنب التكرار
      provider.removeListener(_handleStatusChange);
      
      // الانتقال لشاشة اللعبة الملكية
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: provider),
              ChangeNotifierProvider.value(value: gameProvider),
            ],
            child: const RoyalXoScreen(),
          ),
        ),
      );
    }
  }

  Future<void> _createRoom() async {
    final provider = Provider.of<RoyalXoProvider>(context, listen: false);
    final success = await provider.createOnlineRoom(
      cost: widget.entryCost,
      currency: widget.currency,
    );
    
    if (success) {
      setState(() {
        _roomId = provider.roomId;
        _isCreating = false;
      });
      // تم نقل listenToOnlineRoom إلى داخل createOnlineRoom في الـ Provider
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('فشل إنشاء الغرفة الملكية')),
        );
        Navigator.pop(context);
      }
    }
  }

  void _copyRoomCode() {
    if (_roomId == null) return;
    Clipboard.setData(ClipboardData(text: _roomId!));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ رمز الغرفة! 📋')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    final provider = Provider.of<RoyalXoProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.primaryNavy,
      appBar: AppBar(
        title: const Text('غرفة ملكية خاصة', style: TextStyle(color: AppTheme.goldLight, fontSize: 18)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.goldLight),
          onPressed: () {
            provider.leaveOnlineRoom();
            Navigator.pop(context);
          },
        ),
      ),
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppTheme.primaryNavy, AppTheme.primaryDark],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                      const SizedBox(height: 20),
                      
                      // Profile Section
                      _buildProfile(user),

                      const SizedBox(height: 30),

                      // Waiting Status
                      if (_isCreating)
                        const CircularProgressIndicator(color: AppTheme.goldAccent)
                      else ...[
                        Text(
                          'بانتظار انضمام منافس...',
                          style: TextStyle(color: AppTheme.silverAccent, fontSize: 16),
                        ).animate(onPlay: (c) => c.repeat(reverse: true)).fadeIn(duration: 1.seconds),
                        
                        const SizedBox(height: 20),
                        
                        if (_roomId != null) _buildRoomCodeArea(),
                      ],

                      SizedBox(height: constraints.maxHeight * 0.06),

                      // Add Friend Button
                      Transform.translate(
                        offset: const Offset(0, -14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          child: ElevatedButton.icon(
                          onPressed: () => _showFriendsList(context),
                          icon: const Icon(Icons.person_add, size: 24),
                          label: const Text('دعوة صديق ملكي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.goldAccent,
                            foregroundColor: Colors.black,
                              minimumSize: const Size.fromHeight(60),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            elevation: 8,
                            ),
                          ),
                        ),
                      ).animate().slideY(begin: 0.5, duration: 500.ms),
                  ],
                ),
              ),
            );
          }
        ),
      ),
    );
  }

  Widget _buildProfile(User? user) {
    return Column(
      children: [
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.goldAccent, width: 3),
            boxShadow: [
              BoxShadow(color: AppTheme.goldAccent.withValues(alpha: 0.3), blurRadius: 20),
            ],
          ),
          child: CircleAvatar(
            backgroundImage: user?.photoURL != null 
                ? NetworkImage(user!.photoURL!) 
                : const AssetImage('assets/images/default_avatar.png') as ImageProvider,
          ),
        ).animate().scale(duration: 600.ms, curve: Curves.elasticOut),
        
        const SizedBox(height: 12),
        
        Text(
          user?.displayName ?? 'الملك',
          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildRoomCodeArea() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppTheme.goldAccent.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.vpn_key, color: AppTheme.goldAccent, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'رمز الغرفة: $_roomId',
                style: const TextStyle(color: AppTheme.goldLight, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.5),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _copyRoomCode,
            child: const Icon(Icons.copy, color: AppTheme.goldLight, size: 18),
          ),
        ],
      ),
    );
  }

  void _showFriendsList(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
          color: AppTheme.primaryNavy,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 15),
            Container(width: 50, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 20),
            const Text('دعوة الأصدقاء للمبارزة', style: TextStyle(color: AppTheme.goldLight, fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Expanded(
              child: StableStreamBuilder<List<UserModel>>(
                stream: _firestoreService.streamFriends(_auth.currentUser?.uid ?? ''),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: AppTheme.goldAccent));
                  }
                  
                  final users = snapshot.data ?? [];
                  
                  if (users.isEmpty) {
                    return const Center(child: Text('لا يوجد أصدقاء متصلون حالياً', style: TextStyle(color: Colors.white38)));
                  }
                  
                  return ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final userData = users[index];
                      final userId = users[index].uid;
                      
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundImage: userData.profilePic.isNotEmpty 
                              ? NetworkImage(userData.profilePic) 
                              : const AssetImage('assets/images/default_avatar.png') as ImageProvider,
                        ),
                        title: Text(userData.name, style: const TextStyle(color: Colors.white)),
                        subtitle: Text('@${userData.royalId}', style: TextStyle(color: AppTheme.silverAccent)),
                        trailing: ElevatedButton(
                          onPressed: () => _inviteFriend(userId, userData.name),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.secondaryNavy,
                            foregroundColor: AppTheme.goldLight,
                            side: const BorderSide(color: AppTheme.goldAccent),
                          ),
                          child: const Text('دعوة'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _inviteFriend(String targetUid, String name) async {
    if (_roomId == null) return;
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    // 1. Send Notification (Existing logic)
    await NotificationsService.sendRoyalXoInvite(
      userId: targetUid,
      senderName: currentUser.displayName ?? 'الملك',
      roomId: _roomId!,
      currency: widget.currency,
      entryCost: widget.entryCost,
      rewardAmount: widget.rewardAmount,
    );

    // 2. Send Chat Message Invitation
    try {
      final chatRoomId = await _firestoreService.ensureChatRoomExists(currentUser.uid, targetUid);
      
      final inviteMessage = MessageModel(
        id: '',
        senderId: currentUser.uid,
        text: 'دعوة لمبارزة XO ملكية ⚔️',
        type: MessageType.gameInvite,
        timestamp: DateTime.now(),
        contactData: {
          'type': 'royal_xo_invite',
          'roomId': _roomId,
          'currency': widget.currency,
          'entryCost': widget.entryCost,
          'rewardAmount': widget.rewardAmount,
          'senderName': currentUser.displayName,
          'senderPhoto': currentUser.photoURL,
        },
      );
      
      await _firestoreService.sendMessage(chatRoomId, inviteMessage);
    } catch (e) {
      debugPrint('Error sending chat invite: $e');
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إرسال دعوة ملكية لـ $name ⚔️'),
          backgroundColor: AppTheme.goldAccent,
        ),
      );
    }
  }
}
