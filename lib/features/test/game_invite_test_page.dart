import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/friends_service.dart';
import '../../services/game_invite_service.dart';
import '../../features/profile/game_invites_page.dart';

/// صفحة اختبار شاملة لنظام دعوات اللعب
/// Comprehensive test page for game invite system
class GameInviteTestPage extends StatefulWidget {
  const GameInviteTestPage({super.key});

  @override
  State<GameInviteTestPage> createState() => _GameInviteTestPageState();
}

class _GameInviteTestPageState extends State<GameInviteTestPage> {
  final FriendsService _friendsService = FriendsService();
  final GameInviteService _gameInviteService = GameInviteService();

  final _testReceiverIdController = TextEditingController();
  final _testRoomNameController = TextEditingController();
  
  String _currentUser = 'غير مسجل';
  List<String> _testLogs = [];
  bool _isTestRunning = false;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  void _checkAuth() {
    final user = FirebaseAuth.instance.currentUser;
    setState(() {
      _currentUser = user?.uid ?? 'غير مسجل';
    });
  }

  void _addLog(String message) {
    setState(() {
      _testLogs.add('[${DateTime.now().toIso8601String().split('T')[1].split('.')[0]}] $message');
    });
    debugPrint(message);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        title: const Text(
          'اختبار دعوات اللعب',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E293B),
        iconTheme: const IconThemeData(color: Colors.amber),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildUserInfo(),
          const SizedBox(height: 20),
          _buildTestSection1(),
          const SizedBox(height: 20),
          _buildTestSection2(),
          const SizedBox(height: 20),
          _buildTestSection3(),
          const SizedBox(height: 20),
          _buildTestSection4(),
          const SizedBox(height: 20),
          _buildLogsSection(),
        ],
      ),
    );
  }

  Widget _buildUserInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person, color: Colors.amber),
              const SizedBox(width: 8),
              Text(
                'المستخدم الحالي',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _currentUser,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _checkAuth,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('تحديث'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTestSection1() {
    return _buildTestSection(
      'الاختبار 1: إنشاء دعوة',
      [
        _buildTestButton(
          'إنشاء دعوة يدوية',
          () => _testManualInvite(),
          Colors.green,
        ),
        _buildTestButton(
          'اختبار إنشاء غرفة Photon',
          () => _testPhotonRoomCreation(),
          Colors.blue,
        ),
        _buildTestButton(
          'اختبار FriendsService',
          () => _testFriendsService(),
          Colors.purple,
        ),
      ],
    );
  }

  Widget _buildTestSection2() {
    return _buildTestSection(
      'الاختبار 2: استلام الدعوة',
      [
        _buildTestButton(
          'عرض الدعوات المستلمة',
          () => _navigateToInvitesPage(),
          Colors.orange,
        ),
        _buildTestButton(
          'الاستماع للدعوات (Stream)',
          () => _testInviteStream(),
          Colors.teal,
        ),
        _buildTestButton(
          'التحقق من صلاحية الدعوة',
          () => _testInviteValidity(),
          Colors.indigo,
        ),
      ],
    );
  }

  Widget _buildTestSection3() {
    return _buildTestSection(
      'الاختبار 3: قبول/رفض الدعوة',
      [
        _buildTestButton(
          'محاكاة قبول دعوة',
          () => _testAcceptInvite(),
          Colors.green,
        ),
        _buildTestButton(
          'محاكاة رفض دعوة',
          () => _testRejectInvite(),
          Colors.red,
        ),
        // _buildTestButton(
        //   'اختبار Unity Bridge',
        //   () => _testUnityBridge(),
        //   Colors.amber,
        // ),
      ],
    );
  }

  Widget _buildTestSection4() {
    return _buildTestSection(
      'الاختبار 4: حالات الخطأ',
      [
        _buildTestButton(
          'اختبار الدعوة المنتهية',
          () => _testExpiredInvite(),
          Colors.grey,
        ),
        _buildTestButton(
          'اختبار الدعوة غير الموجودة',
          () => _testNonExistentInvite(),
          Colors.brown,
        ),
        _buildTestButton(
          'اختبار الضغط المتكرر',
          () => _testMultipleAccepts(),
          Colors.pink,
        ),
        _buildTestButton(
          'تنظيف السجلات',
          () => _clearLogs(),
          Colors.grey,
        ),
      ],
    );
  }

  Widget _buildTestSection(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTestButton(String label, VoidCallback onPressed, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ElevatedButton(
        onPressed: _isTestRunning ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 44),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _buildLogsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'سجل الاختبارات',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.clear, color: Colors.white54),
                onPressed: _clearLogs,
                iconSize: 20,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(maxHeight: 300),
            child: _testLogs.isEmpty
                ? const Center(
                    child: Text(
                      'لا توجد سجلات',
                      style: TextStyle(color: Colors.white38),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _testLogs.length,
                    itemBuilder: (context, index) {
                      final log = _testLogs[index];
                      final isError = log.contains('خطأ') || log.contains('فشل');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          log,
                          style: TextStyle(
                            color: isError ? Colors.red : Colors.white70,
                            fontSize: 12,
                            fontFamily: 'monospace',
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // --- اختبارات الحساب الأول ---

  Future<void> _testManualInvite() async {
    setState(() => _isTestRunning = true);
    _addLog('🚀 بدء اختبار إنشاء دعوة يدوية...');

    try {
      final receiverId = _testReceiverIdController.text.trim();
      if (receiverId.isEmpty) {
        _addLog('❌ خطأ: يرجى إدخال معرف المستقبل');
        return;
      }

      _addLog('📤 إنشاء دعوة إلى: $receiverId');
      
      final inviteId = await _gameInviteService.createGameInvite(
        receiverId: receiverId,
        gameType: 'royal_xo',
      );

      if (inviteId != null) {
        _addLog('✅ تم إنشاء الدعوة بنجاح: $inviteId');
      } else {
        _addLog('❌ فشل إنشاء الدعوة');
      }
    } catch (e) {
      _addLog('❌ خطأ في إنشاء الدعوة: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testPhotonRoomCreation() async {
    setState(() => _isTestRunning = true);
    _addLog('🎮 بدء اختبار إنشاء غرفة Photon...');

    try {
      _addLog('⚠️ Unity integration temporarily disabled for this build.');
      _addLog('📌 تم تخطي اختبار إنشاء الغرفة لأن الوحدة غير مفعلة حالياً.');
    } catch (e) {
      _addLog('❌ خطأ في اختبار Photon: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testFriendsService() async {
    setState(() => _isTestRunning = true);
    _addLog('👥 بدء اختبار FriendsService...');

    try {
      _addLog('📥 جلب قائمة الأصدقاء...');
      
      final friends = await _friendsService.getFriendsStream().first.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          _addLog('⏰ انتهت المهلة في جلب الأصدقاء');
          throw TimeoutException('Friends fetch timeout');
        },
      );

      _addLog('✅ عدد الأصدقاء: ${friends.length}');
      
      if (friends.isNotEmpty) {
        _addLog('📋 أول صديق: ${friends.first['name']}');
      }
    } catch (e) {
      _addLog('❌ خطأ في FriendsService: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  // --- اختبارات الحساب الثاني ---

  void _navigateToInvitesPage() {
    _addLog('📱 التنقل إلى صفحة الدعوات...');
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const GameInvitesPage()),
    );
  }

  Future<void> _testInviteStream() async {
    setState(() => _isTestRunning = true);
    _addLog('📡 بدء اختبار Stream الدعوات...');

    try {
      _addLog('⏳ الاستماع للدعوات المستلمة...');
      
      final invites = await _gameInviteService.getReceivedInvitesStream().first.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          _addLog('⏰ انتهت المهلة في استلام الدعوات');
          throw TimeoutException('Invites stream timeout');
        },
      );

      _addLog('✅ عدد الدعوات المستلمة: ${invites.length}');
      
      if (invites.isNotEmpty) {
        final firstInvite = invites.first;
        _addLog('📋 أول دعوة:');
        _addLog('   - المرسل: ${firstInvite['senderName']}');
        _addLog('   - الغرفة: ${firstInvite['roomName']}');
        _addLog('   - اللاعبون: ${firstInvite['playerCount']}');
        _addLog('   - النقاط: ${firstInvite['entryPoints']}');
      }
    } catch (e) {
      _addLog('❌ خطأ في Stream الدعوات: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testInviteValidity() async {
    setState(() => _isTestRunning = true);
    _addLog('✅ بدء اختبار صلاحية الدعوة...');

    try {
      final invites = await _gameInviteService.getReceivedInvitesStream().first;
      
      if (invites.isEmpty) {
        _addLog('⚠️ لا توجد دعوات للاختبار');
        return;
      }

      final firstInviteId = invites.first['id'] as String;
      _addLog('🔍 التحقق من صلاحية الدعوة: $firstInviteId');
      
      final isValid = await _gameInviteService.isInviteValid(firstInviteId);
      
      _addLog(isValid ? '✅ الدعوة صالحة' : '❌ الدعوة منتهية');
    } catch (e) {
      _addLog('❌ خطأ في اختبار الصلاحية: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  // --- اختبارات القبول/الرفض ---

  Future<void> _testAcceptInvite() async {
    setState(() => _isTestRunning = true);
    _addLog('✅ بدء اختبار قبول الدعوة...');

    try {
      final invites = await _gameInviteService.getReceivedInvitesStream().first;
      
      if (invites.isEmpty) {
        _addLog('⚠️ لا توجد دعوات للاختبار');
        return;
      }

      final firstInviteId = invites.first['id'] as String;
      _addLog('📤 قبول الدعوة: $firstInviteId');
      
      await _gameInviteService.acceptGameInvite(firstInviteId);
      
      _addLog('✅ تم قبول الدعوة بنجاح');
    } catch (e) {
      _addLog('❌ خطأ في قبول الدعوة: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testRejectInvite() async {
    setState(() => _isTestRunning = true);
    _addLog('❌ بدء اختبار رفض الدعوة...');

    try {
      final invites = await _gameInviteService.getReceivedInvitesStream().first;
      
      if (invites.isEmpty) {
        _addLog('⚠️ لا توجد دعوات للاختبار');
        return;
      }

      final firstInviteId = invites.first['id'] as String;
      _addLog('📤 رفض الدعوة: $firstInviteId');
      
      await _gameInviteService.rejectGameInvite(firstInviteId);
      
      _addLog('✅ تم رفض الدعوة بنجاح');
    } catch (e) {
      _addLog('❌ خطأ في رفض الدعوة: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  // Future<void> _testUnityBridge() async {
  //   setState(() => _isTestRunning = true);
  //   _addLog('🎮 بدء اختبار Unity Bridge...');

  //   try {
  //     _addLog('📡 إرسال رسالة اختبار إلى Unity');
      
  //     await _unityBridge.sendMessageToUnity(
  //       action: 'test_message',
  //       data: {'test': 'data'},
  //     );
      
  //     _addLog('✅ تم إرسال الرسالة بنجاح');
  //   } catch (e) {
  //     _addLog('❌ خطأ في Unity Bridge: $e');
  //   } finally {
  //     setState(() => _isTestRunning = false);
  //   }
  // }

  // --- اختبارات حالات الخطأ ---

  Future<void> _testExpiredInvite() async {
    setState(() => _isTestRunning = true);
    _addLog('⏰ بدء اختبار الدعوة المنتهية...');

    try {
      // إنشاء دعوة منتهية يدوياً
      final expiredInvite = await FirebaseFirestore.instance.collection('gameInvites').add({
        'senderId': FirebaseAuth.instance.currentUser?.uid,
        'senderName': 'Test Sender',
        'senderPhoto': '',
        'receiverId': _testReceiverIdController.text.trim(),
        'roomName': 'test_expired_room',
        'playerCount': 2,
        'entryPoints': 250,
        'status': 'pending',
        'gameType': 'test',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 1))),
      });

      _addLog('📝 تم إنشاء دعوة منتهية: ${expiredInvite.id}');
      
      final isValid = await _gameInviteService.isInviteValid(expiredInvite.id);
      
      _addLog(isValid ? '❌ خطأ: الدعوة المنتهية تعتبر صالحة' : '✅ صحيح: الدعوة المنتهية غير صالحة');
      
      // تنظيف
      await expiredInvite.delete();
      _addLog('🧹 تم حذف الدعوة التجريبية');
    } catch (e) {
      _addLog('❌ خطأ في اختبار الدعوة المنتهية: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testNonExistentInvite() async {
    setState(() => _isTestRunning = true);
    _addLog('❓ بدء اختبار الدعوة غير الموجودة...');

    try {
      const fakeInviteId = 'non_existent_invite_id';
      _addLog('🔍 التحقق من دعوة غير موجودة: $fakeInviteId');
      
      final isValid = await _gameInviteService.isInviteValid(fakeInviteId);
      
      _addLog(isValid ? '❌ خطأ: الدعوة غير الموجودة تعتبر صالحة' : '✅ صحيح: الدعوة غير الموجودة غير صالحة');
    } catch (e) {
      _addLog('❌ خطأ في اختبار الدعوة غير الموجودة: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  Future<void> _testMultipleAccepts() async {
    setState(() => _isTestRunning = true);
    _addLog('🔄 بدء اختبار الضغط المتكرر...');

    try {
      final invites = await _gameInviteService.getReceivedInvitesStream().first;
      
      if (invites.isEmpty) {
        _addLog('⚠️ لا توجد دعوات للاختبار');
        return;
      }

      final firstInviteId = invites.first['id'] as String;
      _addLog('📤 محاولة قبول الدعوة 3 مرات: $firstInviteId');
      
      for (int i = 1; i <= 3; i++) {
        try {
          await _gameInviteService.acceptGameInvite(firstInviteId);
          _addLog('   المحاولة $i: تم');
        } catch (e) {
          _addLog('   المحاولة $i: فشلت - $e');
        }
      }
      
      _addLog('✅ انتهى اختبار الضغط المتكرر');
    } catch (e) {
      _addLog('❌ خطأ في اختبار الضغط المتكرر: $e');
    } finally {
      setState(() => _isTestRunning = false);
    }
  }

  void _clearLogs() {
    setState(() {
      _testLogs.clear();
    });
  }

  @override
  void dispose() {
    _testReceiverIdController.dispose();
    _testRoomNameController.dispose();
    super.dispose();
  }
}
