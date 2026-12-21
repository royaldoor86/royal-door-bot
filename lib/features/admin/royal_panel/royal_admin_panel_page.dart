import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import 'package:royaldoor/services/presence_service.dart';

import 'package:royaldoor/features/admin/admin_users_page.dart';
import 'package:royaldoor/features/admin/admin_rooms_page.dart';
import 'package:royaldoor/features/admin/admin_gifts_page.dart';
import 'package:royaldoor/features/admin/manage_agents_page.dart';
import 'package:royaldoor/features/admin/points_xp_system_page.dart';
import 'package:royaldoor/features/admin/admin_daily_tasks_page.dart';
import 'package:royaldoor/features/admin/admin_roles_permissions_page.dart';
import 'package:royaldoor/features/admin/texts_languages_system_page.dart';
import 'package:royaldoor/features/admin/admin_achievements_stats_page.dart';
import 'package:royaldoor/features/admin/admin_logs_page.dart';
import 'package:royaldoor/features/admin/admin_uid_page.dart';

import 'sub_pages/admin_families_page.dart';
import 'sub_pages/admin_frames_page.dart';
import 'sub_pages/admin_entry_effects_page.dart';
import 'sub_pages/admin_economy_grid.dart';
import 'sub_pages/admin_diaries_page.dart';
import 'sub_pages/admin_reports_page.dart';
import 'sub_pages/admin_marquee_page.dart';
import 'sub_pages/admin_system_settings_page.dart';
import 'sub_pages/admin_levels_mgmt_page.dart';
import 'sub_pages/admin_verification_mgmt_page.dart';
import 'sub_pages/admin_badges_mgmt_page.dart';
import 'sub_pages/admin_titles_page.dart';
import 'sub_pages/admin_vehicles_mgmt_page.dart';
import 'sub_pages/admin_covers_bubbles_page.dart';
// import 'sub_pages/admin_advanced_security_page.dart'; // File not found
// import 'sub_pages/admin_notifications_page.dart'; // File not found
// import 'sub_pages/admin_support_page.dart'; // File not found
// import 'sub_pages/admin_backup_page.dart'; // File not found
// import 'sub_pages/admin_automation_page.dart'; // File not found
import 'sub_pages/admin_room_themes_page.dart';
import 'sub_pages/admin_room_pinning_page.dart';
import 'sub_pages/admin_voice_items_page.dart';
import 'sub_pages/admin_privileges_page.dart';
import 'sub_pages/admin_profile_gifs_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class RoyalAdminPanelPage extends StatefulWidget {
  const RoyalAdminPanelPage({super.key});

  @override
  State<RoyalAdminPanelPage> createState() => _RoyalAdminPanelPageState();
}

class _RoyalAdminPanelPageState extends State<RoyalAdminPanelPage> {
  final Color primaryEmerald = const Color(0xFF042F2C);
  final Color secondaryDark = const Color(0xFF021412);
  final Color royalGold = const Color(0xFFC5A059);
  Timer? _statsRefreshTimer;
  final PresenceService _presenceService = PresenceService();

  @override
  void initState() {
    super.initState();
    _statsRefreshTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _statsRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _showGlobalPushDialog() async {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    var confirmed = false;
    var sending = false;
    String? errorText;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF051211),
            title: Text('إرسال إشعار لجميع الأجهزة',
                style: TextStyle(color: royalGold)),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'سيصل الإشعار إلى الأجهزة التي سجلت رمز إشعارات صالحًا عند فتح التطبيق. الإرسال Push فقط ولا ينشئ رسالة داخل صندوق الإشعارات.',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      maxLength: 100,
                      onChanged: (_) => setDialogState(() {}),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'عنوان الإشعار',
                        labelStyle: TextStyle(color: Colors.white54),
                        counterStyle: TextStyle(color: Colors.white38),
                      ),
                    ),
                    TextField(
                      controller: bodyController,
                      maxLength: 1000,
                      maxLines: 4,
                      onChanged: (_) => setDialogState(() {}),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'محتوى الإشعار',
                        alignLabelWithHint: true,
                        labelStyle: TextStyle(color: Colors.white54),
                        counterStyle: TextStyle(color: Colors.white38),
                      ),
                    ),
                    CheckboxListTile(
                      value: confirmed,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: royalGold,
                      title: const Text(
                        'أؤكد إرسال هذا الإشعار لجميع الأجهزة المسجلة',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      onChanged: sending
                          ? null
                          : (value) =>
                              setDialogState(() => confirmed = value == true),
                    ),
                    if (errorText != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(errorText!,
                            style: const TextStyle(color: Colors.redAccent)),
                      ),
                    if (sending) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton.icon(
                onPressed: sending ||
                        !confirmed ||
                        titleController.text.trim().isEmpty ||
                        bodyController.text.trim().isEmpty
                    ? null
                    : () async {
                        setDialogState(() {
                          sending = true;
                          errorText = null;
                        });
                        try {
                          final response = await FirebaseFunctions.instanceFor(
                                  region: 'us-central1')
                              .httpsCallable('sendGlobalAppNotification')
                              .call(<String, dynamic>{
                            'title': titleController.text.trim(),
                            'body': bodyController.text.trim(),
                            'confirmAll': true,
                          });
                          final result =
                              Map<String, dynamic>.from(response.data as Map);
                          if (!mounted || !dialogContext.mounted) return;
                          Navigator.pop(dialogContext);
                          final accepted = result['acceptedCount'] ?? 0;
                          final targeted = result['targetDeviceCount'] ?? 0;
                          final failed = result['failedCount'] ?? 0;
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                              content: Text(
                                'اكتمل البث: قُبل لدى FCM $accepted من $targeted جهاز، وفشل $failed.',
                              ),
                              backgroundColor: Colors.green.shade800,
                              duration: const Duration(seconds: 6),
                            ),
                          );
                        } on FirebaseFunctionsException catch (error) {
                          setDialogState(() {
                            sending = false;
                            errorText = error.message ?? error.code;
                          });
                        } catch (error) {
                          setDialogState(() {
                            sending = false;
                            errorText = 'تعذر إرسال الإشعار: $error';
                          });
                        }
                      },
                icon: sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.campaign_outlined),
                label: const Text('إرسال للجميع'),
              ),
            ],
          ),
        ),
      );
    } finally {
      titleController.dispose();
      bodyController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: secondaryDark,
        body: Stack(
          children: [
            _buildLuxuryBackdrop(),
            CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                _buildGlobalHeader(),
                _buildSystemOverview(),
                _buildCategory('الرعية والمجتمعات', Icons.people_outline),
                _buildGridSection([
                  _adminTile('إدارة المستخدمين', Icons.group_add_rounded,
                      Colors.blueAccent, const AdminUsersPage()),
                  _adminTile('UID', Icons.fingerprint_rounded,
                      Colors.purpleAccent, const AdminUidPage()),
                  _adminTile('بيوت التفعيل', Icons.castle_rounded,
                      Colors.tealAccent, const ManageAgentsPage()),
                  _adminTile('العائلات الملكية', Icons.shield_rounded,
                      Colors.amberAccent, const AdminFamiliesPage()),
                  _adminTile('الرتب والصلاحيات', Icons.gavel_rounded,
                      Colors.orangeAccent, const AdminRolesPermissionsPage()),
                ]),
                _buildCategory(
                    'الخزينة والاقتصاد', Icons.account_balance_outlined),
                _buildGridSection([
                  _adminTile('اقتصاد التطبيق', Icons.grid_view_rounded,
                      Colors.greenAccent, const AdminEconomyGrid()),
                  _adminTile('إدارة المستويات', Icons.upgrade_rounded,
                      Colors.purpleAccent, const AdminLevelsMgmtPage()),
                  _adminTile('الامتيازات الملكية', Icons.workspace_premium_rounded,
                      Colors.amberAccent, const AdminPrivilegesPage()),
                  _adminTile('نظام الخبرة XP', Icons.auto_awesome_rounded,
                      Colors.yellowAccent, const PointsXPSystemPage()),
                ]),
                _buildCategory(
                    'المتجر والجماليات', Icons.shopping_bag_outlined),
                _buildGridSection([
                  _adminTile(
                      'إرسال إشعار لجميع الأجهزة',
                      Icons.campaign_rounded,
                      Colors.orangeAccent,
                      const SizedBox.shrink(),
                      onTap: _showGlobalPushDialog),
                  _adminTile(
                      'الإطارات الملكية',
                      Icons.person_pin_circle_rounded,
                      Colors.amber,
                      const AdminFramesPage()),
                  _adminTile(
                      'المركبات الفاخرة',
                      Icons.directions_car_filled_rounded,
                      Colors.cyanAccent,
                      const AdminVehiclesMgmtPage()),
                  _adminTile('تأثيرات الدخول', Icons.auto_fix_high_rounded,
                      Colors.pinkAccent, const AdminEntryEffectsPage()),
                  _adminTile(
                      'إدارة الأغلفة',
                      Icons.wallpaper_rounded,
                      Colors.purpleAccent,
                      const AdminCoversBubblesPage(type: 'covers')),
                  _adminTile(
                      'إدارة الفقاعات',
                      Icons.chat_bubble_outline_rounded,
                      Colors.tealAccent,
                      const AdminCoversBubblesPage(type: 'bubbles')),
                  _adminTile(
                      'عناصر المايك والمقاعد',
                      Icons.mic_external_on_rounded,
                      Colors.lightBlueAccent,
                      const AdminVoiceItemsPage()),
                  _adminTile(
                      'زخارف البروفايل GIF',
                      Icons.gif_rounded,
                      Colors.pinkAccent,
                      const AdminProfileGifsPage()),
                  _adminTile('توثيق الحسابات', Icons.verified_rounded,
                      Colors.blueAccent, const AdminVerificationMgmtPage()),
                  _adminTile('إدارة الشارات', Icons.shield_rounded,
                      Colors.orangeAccent, const AdminBadgesMgmtPage()),
                  _adminTile('الألقاب', Icons.military_tech_rounded,
                      Colors.amber, const AdminTitlesPage()),
                  _adminTile('المتجر والهدايا', Icons.card_giftcard_rounded,
                      Colors.redAccent, const AdminGiftsPage()),
                  _adminTile('موضوعات الغرف', Icons.brush_rounded, Colors.brown,
                      const AdminRoomThemesPage()),
                  _adminTile('تثبيت الغرف', Icons.push_pin_rounded,
                      Colors.purpleAccent, const AdminRoomPinningPage()),
                ]),
                _buildCategory('الأنشطة والرقابة', Icons.security_rounded),
                _buildGridSection([
                  _adminTile('الغرف الصوتية', Icons.mic_external_on_rounded,
                      Colors.lightBlueAccent, const AdminRoomsPage()),
                  _adminTile('إدارة اليوميات', Icons.auto_stories_rounded,
                      Colors.green, const AdminDiariesPage()),
                  _adminTile('البلاغات والحظر', Icons.report_problem_rounded,
                      Colors.red, const AdminReportsPage()),
                  _adminTile('المهام اليومية', Icons.emoji_events_rounded,
                      Colors.deepOrangeAccent, const AdminDailyTasksPage()),
                ]),
                _buildCategory(
                    'إعدادات السيادة', Icons.settings_suggest_outlined),
                _buildGridSection([
                  _adminTile(
                      'إعدادات اللوحة',
                      Icons.settings_applications_rounded,
                      Colors.grey,
                      const AdminSystemSettingsPage()),
                  _adminTile('سجل الإدارة', Icons.history_edu_rounded,
                      Colors.cyanAccent, const AdminLogsPage()),
                  _adminTile('الشريط الإعلاني', Icons.view_carousel_rounded,
                      Colors.white70, const AdminMarqueePage()),
                  _adminTile('اللغات والنصوص', Icons.translate_rounded,
                      Colors.blueGrey, const TextsLanguagesSystemPage()),
                  _adminTile('إحصائيات', Icons.analytics_rounded, Colors.cyan,
                      const AdminAchievementsStatsPage()),
                ]),
                // _buildCategory('الأمان المتقدم', Icons.security_rounded),
                // _buildGridSection([
                //   _adminTile('إدارة الأمان المتقدمة', Icons.shield_rounded,
                //       Colors.redAccent, AdminAdvancedSecurityPage()),
                // ]),
                // _buildCategory('إدارة الإشعارات', Icons.notifications_rounded),
                // _buildGridSection([
                //   _adminTile('إدارة الإشعارات', Icons.send_rounded,
                //       Colors.purpleAccent, AdminNotificationsPage()),
                // ]),
                //       'إدارة النسخ الاحتياطي',
                //       Icons.cloud_upload_rounded,
                //       Colors.indigoAccent,
                //       const AdminBackupPage()),
                // ]),
                // _buildCategory('إدارة الأتمتة', Icons.auto_mode_rounded),
                // _buildGridSection([
                //   _adminTile('إدارة الأتمتة', Icons.smart_toy_rounded,
                //       Colors.amberAccent, const AdminAutomationPage()),
                // ]),
                const SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLuxuryBackdrop() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [primaryEmerald, secondaryDark],
        ),
      ),
    );
  }

  Widget _buildGlobalHeader() {
    return SliverAppBar(
      expandedHeight: 240.0,
      pinned: true,
      backgroundColor: primaryEmerald,
      flexibleSpace: FlexibleSpaceBar(
        centerTitle: true,
        title: Text('الديوان الملكي العالمي',
            style: TextStyle(
                color: royalGold,
                fontWeight: FontWeight.bold,
                fontSize: 18,
                letterSpacing: 1.5)),
        background: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.auto_awesome, size: 180, color: Colors.white10),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 40),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: royalGold, width: 2),
                    boxShadow: [
                      BoxShadow(
                          color: royalGold.withValues(alpha: 0.3),
                          blurRadius: 30)
                    ],
                  ),
                  child: Icon(Icons.admin_panel_settings_rounded,
                      size: 60, color: royalGold),
                ),
                const SizedBox(height: 10),
                Text('GLOBAL MASTER CONSOLE',
                    style: TextStyle(
                        color: royalGold.withValues(alpha: 0.5),
                        fontSize: 10,
                        letterSpacing: 3)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemOverview() {
    return _buildSystemOverviewSafe();
    /*
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final newUsersCutoff = now.subtract(const Duration(days: 7));
    final giftCutoff = now.subtract(const Duration(hours: 24));

    return SliverToBoxAdapter(
      child: StableStreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (context, userSnap) {
          return StableStreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('rooms')
                .where('isClosed', isEqualTo: false)
                .snapshots(),
            builder: (context, roomSnap) {
              return StableStreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collectionGroup('online_users')
                    .snapshots(),
                builder: (context, onlineRoomUsersSnap) {
                  return StableStreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collectionGroup('mic_seats')
                        .snapshots(),
                    builder: (context, micSeatsSnap) {
                      return StableStreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                          .collection('gift_logs')
                          .where('timestamp',
                            isGreaterThanOrEqualTo:
                              Timestamp.fromDate(giftCutoff))
                          .snapshots(),
                        builder: (context, giftSnap) {
                      int totalUsers = userSnap.data?.docs.length ?? 0;
                      int onlineUsers = 0;
                      if (userSnap.hasData) {
                        onlineUsers = userSnap.data!.docs.where((d) {
                          final data = d.data() as Map;
                          return data['isOnline'] == true;
                        }).length;
                      }

                      int dailyActive = 0;
                      if (userSnap.hasData) {
                        dailyActive = userSnap.data!.docs.where((d) {
                          final data = d.data() as Map<String, dynamic>;
                          return _isActiveToday(data, startOfToday);
                        }).length;
                      }

                      int newUsersThisWeek = 0;
                      if (userSnap.hasData) {
                        newUsersThisWeek = userSnap.data!.docs.where((d) {
                          final data = d.data() as Map<String, dynamic>;
                          return _isNewUser(data, newUsersCutoff, now);
                        }).length;
                      }

                      final activeRoomIds = <String>{};
                      if (onlineRoomUsersSnap.hasData) {
                        for (final doc in onlineRoomUsersSnap.data!.docs) {
                          final roomId = _parentRoomId(doc);
                          if (roomId != null) activeRoomIds.add(roomId);
                        }
                      }
                      final activeRooms = roomSnap.data?.docs
                              .where((doc) => activeRoomIds.contains(doc.id))
                              .length ??
                          0;

                      final usersOnMic = <String>{};
                      if (micSeatsSnap.hasData) {
                        for (final doc in micSeatsSnap.data!.docs) {
                          final roomId = _parentRoomId(doc);
                          final userId = (doc.data()
                              as Map<String, dynamic>)['userId']?.toString();
                          if (roomId != null &&
                              activeRoomIds.contains(roomId) &&
                              userId != null &&
                              userId.isNotEmpty) {
                            usersOnMic.add('$roomId:$userId');
                          }
                        }
                      }
                      final usersInVoice = usersOnMic.length;

                      int giftsToday = giftSnap.data?.docs.length ?? 0;

                      return StableStreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collectionGroup('active_investments')
                            .where('type', isEqualTo: 'harvest')
                            .snapshots(),
                        builder: (context, harvestSnap) {
                          if (harvestSnap.hasError) {
                            debugPrint(
                                'Firestore stream error: ${harvestSnap.error}');
                          }
                          final harvestSubscriberIds = <String>{};
                          if (!harvestSnap.hasError && harvestSnap.hasData) {
                            for (final doc in harvestSnap.data!.docs) {
                              final userId = _investmentUserId(doc);
                              if (userId != null) {
                                harvestSubscriberIds.add(userId);
                              }
                            }
                          }
                          final harvestSubscribers = harvestSubscriberIds.length;

                          return StableStreamBuilder<QuerySnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('users')
                                .where('isBanned', isEqualTo: true)
                                .snapshots(),
                            builder: (context, bannedSnap) {
                              final bannedUsers =
                                  bannedSnap.data?.docs.length ?? 0;

                              return Container(
                                height: 130,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  children: [
                                    _overviewCard(
                                        'المتصلون الآن',
                                        '$onlineUsers',
                                        Icons.bolt,
                                        Colors.greenAccent,
                                        onTap: _showOnlineUsersDialog),
                                    _overviewCard(
                                        'نشط اليوم (DAU)',
                                        '$dailyActive',
                                        Icons.trending_up,
                                        Colors.blueAccent,
                                        onTap: _showActiveTodayDialog),
                                    _overviewCard(
                                        'مستخدمون جدد',
                                      '$newUsersThisWeek',
                                        Icons.person_add,
                                        Colors.cyanAccent,
                                        onTap: _showNewUsersDialog),
                                    _overviewCard(
                                        'الغرف النشطة',
                                        '$activeRooms',
                                        Icons.mic,
                                        Colors.amberAccent,
                                        onTap: _showActiveRoomsDialog),
                                    _overviewCard(
                                        'على المايك',
                                        '$usersInVoice',
                                        Icons.record_voice_over,
                                        Colors.orangeAccent,
                                        onTap: _showOnMicDialog),
                                    _overviewCard('هدايا اليوم', '$giftsToday',
                                        Icons.card_giftcard, Colors.pinkAccent),
                                    _overviewCard(
                                        'المشتركون في باقات المكافآت',
                                        '$harvestSubscribers',
                                        Icons.redeem,
                                        Colors.purpleAccent,
                                        onTap: _showHarvestSubscribersDialog),
                                    _overviewCard('المحظورون', '$bannedUsers',
                                        Icons.block, Colors.redAccent,
                                        onTap: _showBannedUsersDialog),
                                    _overviewCard(
                                        'إجمالي المستخدمين',
                                        '$totalUsers',
                                        Icons.group,
                                        Colors.white70,
                                        onTap: _showTotalUsersDialog),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      );
    */
  }

  Widget _buildSystemOverviewSafe() {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final newUsersCutoff = now.subtract(const Duration(days: 7));

    return SliverToBoxAdapter(
      child: StableStreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (context, userSnap) {
          final users = userSnap.data?.docs ?? [];
          final dailyActive = users
              .where((doc) => _isActiveToday(
                  doc.data() as Map<String, dynamic>, startOfToday))
              .length;
          final newUsers = users
              .where((doc) => _isNewUser(
                  doc.data() as Map<String, dynamic>, newUsersCutoff, now))
              .length;

          return StableStreamBuilder<int>(
            stream: _presenceService.getOnlineUsersCount(),
            builder: (context, onlineSnap) {
              final onlineCount = onlineSnap.data ?? 0;

              return Container(
                height: 130,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _overviewCard('المتصلون الآن', '$onlineCount', Icons.bolt,
                        Colors.greenAccent,
                        onTap: _showOnlineUsersDialog),
                    _overviewCard('نشط اليوم (DAU)', '$dailyActive',
                        Icons.trending_up, Colors.blueAccent,
                        onTap: _showActiveTodayDialog),
                    _overviewCard('مستخدمون جدد', '$newUsers', Icons.person_add,
                        Colors.cyanAccent,
                        onTap: _showNewUsersDialog),
                    _overviewCard('إجمالي المستخدمين', '${users.length}',
                        Icons.group, Colors.white70,
                        onTap: _showTotalUsersDialog),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _overviewCard(String label, String val, IconData icon, Color color,
      {VoidCallback? onTap}) {
    final card = Container(
      width: 150,
      margin: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.15), width: 1),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10,
            top: -10,
            child: Icon(icon, color: color.withValues(alpha: 0.05), size: 60),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(icon, color: color, size: 16),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 10,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  child: Text(val,
                      style: TextStyle(
                          color: color,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1)),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: card,
        ),
      );
    }

    return card;
  }

  Future<Map<String, Map<String, dynamic>>> _fetchUsersData(
      List<String> userIds) async {
    final Map<String, Map<String, dynamic>> usersData = {};

    if (userIds.isEmpty) return usersData;

    try {
      // جلب بيانات المستخدمين على دفعات (10 في كل مرة)
      for (int i = 0; i < userIds.length; i += 10) {
        final batch = userIds.skip(i).take(10).toList();
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .where(FieldPath.documentId, whereIn: batch)
            .get();

        for (final doc in snapshot.docs) {
          usersData[doc.id] = doc.data() as Map<String, dynamic>;
        }
      }

      final incompleteUids = userIds
          .where((uid) {
            final data = usersData[uid];
            if (data == null) return true;
            final name =
                (data['name'] ?? data['displayName'] ?? data['username'] ?? '')
                    .toString()
                    .trim();
            final royalId =
                (data['royalId'] ?? data['shortId'] ?? '').toString().trim();
            return name.isEmpty ||
                name == 'مستخدم' ||
                name == 'مستخدم جديد' ||
                royalId.isEmpty;
          })
          .toSet()
          .toList();

      for (var i = 0; i < incompleteUids.length; i += 50) {
        final batch = incompleteUids.skip(i).take(50).toList();
        final response =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .httpsCallable('adminRepairUserProfiles')
                .call(<String, dynamic>{'uids': batch});
        final repaired =
            Map<String, dynamic>.from(response.data['users'] as Map? ?? {});
        repaired.forEach((uid, data) {
          usersData[uid] = {
            ...?usersData[uid],
            ...Map<String, dynamic>.from(data as Map),
          };
        });
      }
    } catch (e) {
      debugPrint('Error fetching users data: $e');
    }

    return usersData;
  }

  String _userDisplayName(Map<String, dynamic>? data, String uid) {
    for (final key in ['name', 'displayName', 'username']) {
      final value = data?[key]?.toString().trim();
      if (value != null && value.isNotEmpty && value != 'مستخدم جديد')
        return value;
    }
    final email = data?['email']?.toString().trim();
    if (email != null && email.contains('@')) return email.split('@').first;
    return 'مستخدم ${uid.length > 6 ? uid.substring(0, 6) : uid}';
  }

  String _userShortId(Map<String, dynamic>? data, String uid) {
    final value = (data?['shortId'] ?? data?['royalId'])?.toString().trim();
    return value != null && value.isNotEmpty ? value : uid;
  }

  void _showUserDetails(String uid, Map<String, dynamic>? data) {
    final user = data ?? <String, dynamic>{};
    final createdAt = _userCreatedDate(user);
    final lastLoginAt = _asDateTime(
        user['lastLoginAt'] ?? user['lastActive'] ?? user['lastSeen']);
    final details = <String, String>{
      'الاسم': _userDisplayName(user, uid),
      'الآيدي القصير': _userShortId(user, uid),
      'UID': uid,
      'البريد الإلكتروني': user['email']?.toString().trim().isNotEmpty == true
          ? user['email'].toString()
          : 'غير متوفر',
      'رقم الهاتف': user['phoneNumber']?.toString().trim().isNotEmpty == true
          ? user['phoneNumber'].toString()
          : 'غير متوفر',
      'مزود الدخول':
          (user['authProvider'] ?? user['lastAuthProvider'] ?? 'غير متوفر')
              .toString(),
      'تاريخ الإنشاء': createdAt == null
          ? 'غير متوفر'
          : DateFormat('yyyy-MM-dd HH:mm').format(createdAt),
      'آخر نشاط': lastLoginAt == null
          ? 'غير متوفر'
          : DateFormat('yyyy-MM-dd HH:mm').format(lastLoginAt),
      'النقاط': (user['points'] ?? 0).toString(),
      'النجوم': (user['stars'] ?? 0).toString(),
      'الخبرة': (user['royalXP'] ?? user['xp'] ?? 0).toString(),
      'المستوى': (user['userLevel'] ?? user['level'] ?? 1).toString(),
      'الدولة': (user['country'] ?? 'غير متوفر').toString(),
      'الحالة':
          user['isBanned'] == true || user['banned'] == true ? 'محظور' : 'نشط',
    };
    final profileData = user['profileData'];
    if (profileData is Map) {
      const hiddenKeys = {
        'password',
        'token',
        'secret',
        'credential',
        'privateKey'
      };
      for (final entry in profileData.entries) {
        final key = entry.key.toString();
        if (hiddenKeys
            .any((hidden) => key.toLowerCase().contains(hidden.toLowerCase())))
          continue;
        final value = entry.value;
        details.putIfAbsent(
          key,
          () => value is Map || value is List
              ? jsonEncode(value)
              : value?.toString() ?? 'غير متوفر',
        );
      }
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF051211),
        title: Text('تفاصيل المستخدم', style: TextStyle(color: royalGold)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: details.entries
                  .map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                                width: 105,
                                child: Text(entry.key,
                                    style: const TextStyle(
                                        color: Colors.white54))),
                            Expanded(
                                child: SelectableText(entry.value,
                                    textAlign: TextAlign.left,
                                    style:
                                        const TextStyle(color: Colors.white))),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إغلاق')),
        ],
      ),
    );
  }

  Widget _buildAdminUserRows(List<QueryDocumentSnapshot> documents,
      {bool includeCreatedAt = false}) {
    final userIds = documents.map((document) => document.id).toList();
    return FutureBuilder<Map<String, Map<String, dynamic>>>(
      future: _fetchUsersData(userIds),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final usersData = snapshot.data ?? {};
        return SizedBox(
          height: 320,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 460 ? 3 : 2;
              return GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 0.95,
                ),
                itemCount: documents.length,
                itemBuilder: (context, index) {
                  final document = documents[index];
                  final userData = usersData[document.id] ??
                      document.data() as Map<String, dynamic>;
                  final name = _userDisplayName(userData, document.id);
                  final shortId = _userShortId(userData, document.id);
                  final createdAt = _userCreatedDate(userData);
                  final photo = userData['profilePic'] ??
                      userData['photoURL'] ??
                      userData['avatarUrl'];
                  final email = userData['email']?.toString().trim();
                  return InkWell(
                    onTap: () => _showUserDetails(document.id, userData),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: Colors.white12,
                            backgroundImage: photo is String &&
                                    photo.isNotEmpty
                                ? NetworkImage(photo)
                                : null,
                            child: photo is! String || photo.isEmpty
                                ? const Icon(Icons.person,
                                    color: Colors.white54, size: 20)
                                : null,
                          ),
                          const SizedBox(height: 6),
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                          Text('ID: $shortId',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 9)),
                          if (includeCreatedAt)
                            Text(
                                createdAt == null
                                    ? 'انضم: غير متوفر'
                                    : 'انضم: ${DateFormat('yyyy-MM-dd').format(createdAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white24, fontSize: 8)),
                          if (email != null && email.isNotEmpty)
                            Text(email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white24, fontSize: 8)),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  void _showOnlineUsersDialog() {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF051211),
          title: Text('المتصلون الآن', style: TextStyle(color: royalGold)),
          content: SizedBox(
            width: double.maxFinite,
            child: StableStreamBuilder<List<Map<String, dynamic>>>(
              stream: _presenceService.getOnlineUsers(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final onlineUsers = snapshot.data!;
                if (onlineUsers.isEmpty) {
                  return const SizedBox(
                    height: 120,
                    child: Center(
                      child: Text('لا يوجد متصلون حالياً',
                          style: TextStyle(color: Colors.white70)),
                    ),
                  );
                }

                return FutureBuilder<Map<String, Map<String, dynamic>>>(
                  future: _fetchUsersData(
                      onlineUsers.map((u) => u['user_id'] as String).toList()),
                  builder: (context, usersDataSnapshot) {
                    if (!usersDataSnapshot.hasData) {
                      return const SizedBox(
                        height: 120,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final usersData = usersDataSnapshot.data!;

                    return SizedBox(
                      height: 300,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final columns =
                              constraints.maxWidth > 460 ? 3 : 2;
                          return GridView.builder(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 0.95,
                            ),
                            itemCount: onlineUsers.length,
                            itemBuilder: (context, index) {
                              final presenceData = onlineUsers[index];
                              final userId =
                                  presenceData['user_id'] as String;
                              final userData = usersData[userId];
                              final pic = userData?['profilePic']
                                  ?.toString();
                              final hasPic = pic != null &&
                                  pic.isNotEmpty &&
                                  Uri.tryParse(pic)?.hasAbsolutePath ==
                                      true;

                              return InkWell(
                                onTap: () =>
                                    _showUserDetails(userId, userData),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color:
                                        Colors.white.withValues(alpha: 0.04),
                                    borderRadius:
                                        BorderRadius.circular(12),
                                    border:
                                        Border.all(color: Colors.white10),
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Stack(
                                        children: [
                                          CircleAvatar(
                                            radius: 20,
                                            backgroundColor:
                                                Colors.white12,
                                            backgroundImage: hasPic
                                                ? NetworkImage(pic)
                                                : null,
                                            child: !hasPic
                                                ? const Icon(Icons.person,
                                                    color: Colors.white54,
                                                    size: 20)
                                                : null,
                                          ),
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: Icon(
                                              Icons.circle,
                                              color:
                                                  presenceData['online'] ==
                                                          true
                                                      ? Colors.green
                                                      : Colors.orange,
                                              size: 10,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _userDisplayName(userData, userId),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight:
                                                FontWeight.bold),
                                      ),
                                      Text(
                                        'ID: ${_userShortId(userData, userId)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 9),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white70)),
            ),
          ],
        );
      },
    );
  }

  void _showStreamDialog({
    required String title,
    required Stream<QuerySnapshot> stream,
    required Widget Function(BuildContext, AsyncSnapshot<QuerySnapshot>)
        builder,
  }) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF051211),
          title: Text(title, style: TextStyle(color: royalGold)),
          content: SizedBox(
            width: double.maxFinite,
            child: StableStreamBuilder<QuerySnapshot>(
              stream: stream,
              builder: builder,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white70)),
            ),
          ],
        );
      },
    );
  }

  void _showActiveTodayDialog() {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);

    _showStreamDialog(
      title: 'نشط اليوم',
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final activeUsers = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          return _isActiveToday(data, startOfToday);
        }).toList();

        if (activeUsers.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مستخدمين نشطين اليوم',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return _buildAdminUserRows(activeUsers);
      },
    );
  }

  void _showNewUsersDialog() {
    final now = DateTime.now();
    final newUsersCutoff = now.subtract(const Duration(days: 7));

    _showStreamDialog(
      title: 'مستخدمون جدد (آخر 7 أيام)',
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final newUsers = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          return _isNewUser(data, newUsersCutoff, now);
        }).toList();

        if (newUsers.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مستخدمين جدد اليوم',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return _buildAdminUserRows(newUsers, includeCreatedAt: true);
      },
    );
  }

  void _showActiveRoomsDialog() {
    _showStreamDialog(
      title: 'الغرف النشطة',
      stream: FirebaseFirestore.instance
          .collectionGroup('online_users')
          .snapshots(),
      builder: (context, onlineUsersSnapshot) {
        if (!onlineUsersSnapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final onlineRoomIds = onlineUsersSnapshot.data!.docs
            .map(_parentRoomId)
            .whereType<String>()
            .toSet();

        return StableStreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('rooms')
              .where('isClosed', isEqualTo: false)
              .snapshots(),
          builder: (context, roomsSnapshot) {
            if (!roomsSnapshot.hasData) {
              return const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final rooms = roomsSnapshot.data!.docs
                .where((doc) => onlineRoomIds.contains(doc.id))
                .toList();
            if (rooms.isEmpty) {
              return const SizedBox(
                height: 120,
                child: Center(
                  child: Text('لا توجد غرف بها مستخدمون حالياً',
                      style: TextStyle(color: Colors.white70)),
                ),
              );
            }

            return SizedBox(
              height: 300,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth > 460 ? 3 : 2;
                  return GridView.builder(
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.9,
                    ),
                    itemCount: rooms.length,
                    itemBuilder: (context, index) {
                      final room = rooms[index];
                      final data = room.data() as Map<String, dynamic>;
                      final title =
                          data['title'] ?? data['name'] ?? 'غرفة صوتية';
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CircleAvatar(
                              radius: 20,
                              backgroundColor: Colors.white12,
                              child: Icon(Icons.mic,
                                  color: Colors.white54, size: 20),
                            ),
                            const SizedBox(height: 6),
                            Text(title.toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold)),
                            Text('UID: ${room.id}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 9)),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  /*
  void _showOnMicDialog() {
    _showStreamDialog(
      title: 'المستخدمون على المايك',
      stream: FirebaseFirestore.instance
          .collection('rooms')
          .where('isClosed', isEqualTo: false)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final rooms = snapshot.data!.docs;
        if (rooms.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا توجد غرف نشطة حالياً',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return SizedBox(
          height: 300,
          child: ListView.builder(
            itemCount: rooms.length,
            itemBuilder: (context, index) {
              final data = rooms[index].data() as Map<String, dynamic>;
              final title = data['title'] ?? 'غرفة صوتية';
              final roomId = rooms[index].id;
              final participants = data['participants'] is List
                  ? (data['participants'] as List).length
                  : data['participants'] is Map
                      ? (data['participants'] as Map).length
                      : 0;

              return ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
                leading: const CircleAvatar(
                  backgroundColor: Colors.white12,
                  child: Icon(Icons.mic, color: Colors.white54),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'آيدي الغرفة: $roomId • المشاركون: $participants',
                  style: const TextStyle(color: Colors.white70),
                ),
              );
            },
          ),
        );
      },
    );
  }
  */

  void _showOnMicDialogLegacy() {
    _showStreamDialog(
      title: 'المستخدمون على المايك',
      stream: FirebaseFirestore.instance
          .collection('rooms')
          .where('isClosed', isEqualTo: false)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final activeRooms = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final mics = data['activeMics'];
          if (mics is List) {
            return mics.isNotEmpty;
          }
          if (mics is Map) {
            return mics.isNotEmpty;
          }
          return false;
        }).toList();

        if (activeRooms.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مستخدمون على المايك حالياً',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return SizedBox(
          height: 300,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 460 ? 3 : 2;
              return GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 0.9,
                ),
                itemCount: activeRooms.length,
                itemBuilder: (context, index) {
                  final data =
                      activeRooms[index].data() as Map<String, dynamic>;
                  final roomTitle = data['title'] ?? 'غرفة صوتية';
                  final mics = data['activeMics'];
                  final micCount = mics is List
                      ? mics.length
                      : mics is Map
                          ? mics.length
                          : 0;

                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircleAvatar(
                          radius: 20,
                          backgroundColor: Colors.white12,
                          child: Icon(Icons.mic_none,
                              color: Colors.white54, size: 20),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          roomTitle.toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'على المايك: $micCount',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 10),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  void _showHarvestSubscribersDialog() {
    _showStreamDialog(
      title: 'المشتركون في باقات المكافآت',
      stream: FirebaseFirestore.instance
          .collectionGroup('active_investments')
          .where('type', isEqualTo: 'harvest')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('Firestore stream error: ${snapshot.error}');
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('حدث خطأ في تحميل البيانات',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final subscriberIds = snapshot.data!.docs
            .map(_investmentUserId)
            .whereType<String>()
            .toSet();
        if (subscriberIds.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مشتركين في باقات المكافآت حالياً',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return StableStreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, usersSnapshot) {
            if (!usersSnapshot.hasData) {
              return const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final usersById = <String, Map<String, dynamic>>{
              for (final doc in usersSnapshot.data!.docs)
                doc.id: doc.data() as Map<String, dynamic>,
            };
            final users = subscriberIds
                .map((id) => MapEntry(id, usersById[id]))
                .where((entry) => entry.value != null)
                .toList();

            if (users.isEmpty) {
              return const SizedBox(
                height: 120,
                child: Center(
                  child: Text('لا توجد بيانات للمشتركين حالياً',
                      style: TextStyle(color: Colors.white70)),
                ),
              );
            }

            return SizedBox(
              height: 300,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth > 460 ? 3 : 2;
                  return GridView.builder(
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.95,
                    ),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final userId = users[index].key;
                      final data = users[index].value!;
                      final profilePic =
                          data['profilePic']?.toString() ?? '';

                      return Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: Colors.white12,
                              backgroundImage: profilePic.isNotEmpty
                                  ? NetworkImage(profilePic)
                                  : null,
                              child: profilePic.isEmpty
                                  ? const Icon(Icons.person,
                                      color: Colors.white54, size: 20)
                                  : null,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              data['name']?.toString() ?? 'مستخدم',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'ID: ${data['royalId'] ?? data['shortId'] ?? userId}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 9),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  void _showBannedUsersDialog() {
    _showStreamDialog(
      title: 'المستخدمون المحظورون',
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('isBanned', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final bannedUsers = snapshot.data!.docs;
        if (bannedUsers.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مستخدمون محظورون حالياً',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return SizedBox(
          height: 300,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 460 ? 3 : 2;
              return GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 0.95,
                ),
                itemCount: bannedUsers.length,
                itemBuilder: (context, index) {
                  final data =
                      bannedUsers[index].data() as Map<String, dynamic>;
                  final name = data['name'] ?? 'مستخدم';
                  final royalId = data['royalId'] ?? bannedUsers[index].id;
                  final email = data['email'] ?? 'غير متوفر';
                  final createdAt = data['createdAt'];
                  final createdText = createdAt is Timestamp
                      ? DateFormat('yyyy-MM-dd').format(createdAt.toDate())
                      : 'غير متوفر';

                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.redAccent
                          .withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircleAvatar(
                          radius: 20,
                          backgroundColor: Colors.white12,
                          child: Icon(Icons.block,
                              color: Colors.redAccent, size: 20),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name.toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'ID: $royalId',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 9),
                        ),
                        Text(
                          'انضم: $createdText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white24, fontSize: 8),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => _unbanUserFromDialog(
                              bannedUsers[index].id, name.toString()),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: Colors.green
                                      .withValues(alpha: 0.3)),
                            ),
                            child: const Text('فك الحظر',
                                style: TextStyle(
                                    color: Colors.green,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _unbanUserFromDialog(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF051211),
        title: Text('تأكيد فك الحظر', style: TextStyle(color: royalGold)),
        content: Text('هل أنت متأكد من فك حظر $name؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white70))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('فك الحظر')),
        ],
      ),
    );
    if (confirm == true) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'isBanned': false, 'isActive': true});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفع الحظر بنجاح ✅')));
      }
    }
  }

  void _showTotalUsersDialog() {
    _showStreamDialog(
      title: 'إجمالي المستخدمين',
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final users = snapshot.data!.docs;
        if (users.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('لا يوجد مستخدمين',
                  style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return _buildAdminUserRows(users);
      },
    );
  }

  Widget _buildCategory(String title, IconData icon) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 15),
        child: Row(
          children: [
            Icon(icon, color: royalGold, size: 20),
            const SizedBox(width: 10),
            Text(title,
                style: TextStyle(
                    color: royalGold,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1)),
            const Spacer(),
            Container(
                width: 80,
                height: 1,
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                  royalGold.withValues(alpha: 0.3),
                  Colors.transparent
                ]))),
          ],
        ),
      ),
    );
  }

  Widget _buildGridSection(List<Widget> children) {
    return SliverToBoxAdapter(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth < 420 ? 2 : 3;
          final tileWidth = (constraints.maxWidth - 32 - (15 * (columns - 1))) / columns;
          final tileHeight = tileWidth / 1.35;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 15,
              runSpacing: 15,
              children: children
                  .map((child) => SizedBox(
                        width: tileWidth,
                        height: tileHeight,
                        child: child,
                      ))
                  .toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _adminTile(String title, IconData icon, Color color, Widget page,
      {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap ??
          () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF071A18),
            border: Border.all(color: Colors.white10),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color.withValues(alpha: 0.15), Colors.transparent],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                  right: -15,
                  bottom: -15,
                  child: Icon(icon,
                      size: 80, color: color.withValues(alpha: 0.05))),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          shape: BoxShape.circle),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              height: 1.1,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _parentRoomId(DocumentSnapshot doc) {
    return doc.reference.parent.parent?.id;
  }

  String? _investmentUserId(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    final explicitId = data?['userId'] ?? data?['uid'];
    if (explicitId != null && explicitId.toString().isNotEmpty) {
      return explicitId.toString();
    }
    return doc.reference.parent.parent?.id;
  }

  DateTime? _asDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
    return null;
  }

  DateTime? _userActivityDate(Map<String, dynamic> data) {
    return _asDateTime(data['lastSeen']) ??
        _asDateTime(data['lastLoginAt']) ??
        _asDateTime(data['lastActive']) ??
        _asDateTime(data['lastLoginDate']);
  }

  DateTime? _userCreatedDate(Map<String, dynamic> data) {
    return _asDateTime(data['createdAt']) ?? _asDateTime(data['joinDate']);
  }

  bool _isActiveToday(Map<String, dynamic> data, DateTime startOfToday) {
    final activityDate = _userActivityDate(data);
    return activityDate != null && !activityDate.isBefore(startOfToday);
  }

  bool _isNewUser(
      Map<String, dynamic> data, DateTime cutoff, DateTime currentTime) {
    final createdDate = _userCreatedDate(data);
    return createdDate != null &&
        !createdDate.isBefore(cutoff) &&
        !createdDate.isAfter(currentTime);
  }

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value.replaceAll('%', '')) ?? 0.0;
    }
    return 0.0;
  }
}
