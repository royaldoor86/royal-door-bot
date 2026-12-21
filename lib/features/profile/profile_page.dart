import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../services/firestore_service.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';
import '../../services/localization_service.dart';
import '../../theme/design_tokens.dart';
import '../../theme/reusable_widgets.dart';
import '../../widgets/royal_frame_widget.dart';
import '../../widgets/royal_frame_widget.dart' show IDAnimatedText;
import '../rewards_page.dart';
import '../user_level_page.dart';
import '../family_page.dart';
import '../badges_page.dart';
import '../appearance_page.dart';
import '../vip_center_page.dart';
import '../vip_subscription_page.dart';
import '../agent_dashboard_page.dart';
import '../agent_control_panel.dart';
import '../points_page.dart';
import '../invites_page.dart';
import '../store_page.dart';
import '../account_settings_page.dart';
import '../support_center_page.dart';
import '../notifications_page.dart';
import 'daily_rewards_page.dart';
import 'daily_tasks_page.dart';
import 'widgets/verified_id_badge.dart';
import '../rewards/royal_task_center_page.dart';
import 'royal_level_page.dart';
import 'user_details_view_page.dart';
import 'widgets/active_title_display.dart';
import '../games/royal_quest/royal_quest_game.dart';
import '../games/royal_quest/providers/game_provider.dart';
import '../../widgets/point_apple_icon.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final FirestoreService _firestoreService = FirestoreService();

  void _copyToClipboard(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content:
              Text('$message ✅', style: const TextStyle(color: Colors.black)),
          backgroundColor: DesignTokens.primaryGold),
    );
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final trans = Translations.of(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: AppTheme.background(
          child: SafeArea(
            child: StableStreamBuilder<UserModel>(
              stream: user != null
                  ? _firestoreService.streamUserData(user.uid)
                  : null,
              builder: (context, snapshot) {
                final userData = snapshot.data;
                if (snapshot.connectionState == ConnectionState.waiting ||
                    userData == null) {
                  return const RoyalLoadingIndicator();
                }

                // مستوى الديوان هو المصدر الموحد لعرض مستوى المستخدم.
                final int realLevel = userData.userLevel.clamp(1, 20).toInt();

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    children: [
                      _buildHeader(userData, trans),
                      _buildVipBanner(userData, trans),
                      const SizedBox(height: 20),
                      _buildBalanceSection(userData, trans),
                      const SizedBox(height: 20),
                      _buildQuickActionsGrid(userData, trans, realLevel),
                      const SizedBox(height: 20),
                      _buildMainOptionsList(userData, trans),
                      const SizedBox(height: 120),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(UserModel userData, Translations trans) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StableStreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('notifications')
                    .doc(FirebaseAuth.instance.currentUser?.uid)
                    .collection('items')
                    .where('read', isEqualTo: false)
                    .snapshots(),
                builder: (context, snapshot) {
                  final unreadCount = snapshot.data?.docs.length ?? 0;
                  return Stack(
                    children: [
                      IconButton(
                          icon: const Icon(Icons.notifications_outlined,
                              color: Colors.white70),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const NotificationsPage()))),
                      if (unreadCount > 0)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 18,
                              minHeight: 18,
                            ),
                            child: Text(
                              unreadCount > 99 ? '99+' : unreadCount.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              // البروفايل المتحرك — بانر كبير بين أيقونتي الإشعارات والإعدادات
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, right: 8, top: 20),
                  child: (userData.animatedProfileGif ?? '').isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SmartNetworkImage(
                            userData.animatedProfileGif!,
                            height: 64,
                            width: double.infinity,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              IconButton(
                  icon: const Icon(Icons.settings_outlined,
                      color: Colors.white70),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AccountSettingsPage()))),
            ],
          ),
          const SizedBox(height: 22),
          GestureDetector(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => UserDetailsViewPage(user: userData))),
            child: RoyalFrameWidget(
              frameUrl: userData.currentFrame,
              size: 250,
              fillChild: false,
              child: CircleAvatar(
                radius: 80,
                backgroundColor: Colors.white10,
                backgroundImage: userData.profilePic.isNotEmpty
                    ? NetworkImage(userData.profilePic)
                    : null,
                child: userData.profilePic.isEmpty
                    ? const Icon(Icons.person, size: 48, color: Colors.white24)
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(userData.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900)),
          if (userData.activeTitleName?.isNotEmpty == true) ...[
            const SizedBox(height: 0),
            ActiveTitleDisplay(
              titleId: userData.activeTitleId,
              imageUrl: userData.activeTitleImageUrl,
              imageWidth: 200,
              imageHeight: 64,
            ),
          ],
          const SizedBox(height: 0),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () =>
                    _copyToClipboard(userData.royalId, 'تم نسخ الآيدي الملكي'),
                child: IDAnimatedText(
                  idValue: userData.royalId ?? '---',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      fontSize: 16),
                  iconSize: 20,
                ),
              ),
              const SizedBox(width: 6),
              VerifiedIdBadge(
                isVerified: userData.isVerified,
                verificationColor: userData.verificationColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVipBanner(UserModel userData, Translations trans) {
    return GestureDetector(
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => const RoyalLevelPage())),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        height: 65,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: const LinearGradient(
              colors: [Color(0xFF0B0620), Color(0xFF101B4D), Color(0xFF1A0533)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft),
          border: Border.all(
              color: DesignTokens.primaryGold.withValues(alpha: 0.65),
              width: 1.4),
          boxShadow: [
            BoxShadow(
                color: DesignTokens.primaryGold.withValues(alpha: 0.35),
                blurRadius: 18,
                spreadRadius: 1),
            BoxShadow(
                color: const Color(0xFF9B59B6).withValues(alpha: 0.35),
                blurRadius: 22,
                spreadRadius: 2),
            BoxShadow(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.18),
                blurRadius: 16,
                spreadRadius: 1),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              // توهجات نيون ملونة في الخلفية
              Positioned(
                  top: -25,
                  right: 40,
                  child: _neonOrb(const Color(0xFF9B59B6), 70)),
              Positioned(
                  bottom: -30,
                  left: 50,
                  child: _neonOrb(const Color(0xFF00E5FF), 80)),
              Positioned(
                  top: -15,
                  left: 120,
                  child: _neonOrb(DesignTokens.primaryGold, 55)),
              // خط علوي لامع لإحساس ثلاثي الأبعاد
              Positioned(
                top: 0,
                right: 0,
                left: 0,
                child: Container(
                  height: 1.5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.transparent,
                      DesignTokens.primaryGold.withValues(alpha: 0.8),
                      Colors.transparent,
                    ]),
                  ),
                ),
              ),
              StableStreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('badges_templates')
                    .where('name', whereIn: const ['فينيق', 'king'])
                    .snapshots(),
                builder: (context, snap) {
                  final badges = <String, Map<String, dynamic>>{};
                  for (final d
                      in snap.data?.docs ?? const <QueryDocumentSnapshot>[]) {
                    final data = d.data() as Map<String, dynamic>;
                    badges[data['name']?.toString() ?? ''] = data;
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        _VipBadgeEmblem(
                            badge: badges['فينيق'],
                            fallbackIcon: '🐦‍🔥'),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Center(
                            child: _goldMembershipText(
                                trans.get('royal_membership')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _VipBadgeEmblem(
                            badge: badges['king'],
                            fallbackIcon: '👑',
                            reverse: true),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _neonOrb(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [
          color.withValues(alpha: 0.45),
          color.withValues(alpha: 0.0),
        ]),
      ),
    );
  }

  Widget _goldMembershipText(String text) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
              colors: [
                Color(0xFFFFF3B0),
                DesignTokens.primaryGold,
                Color(0xFFB8860B),
              ],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft)
          .createShader(bounds),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.8,
          shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
        ),
      ),
    );
  }

  Widget _buildBalanceSection(UserModel userData, Translations trans) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
              child: _buildBalanceCard(
                  userData.points.toString(),
                  trans.get('points_title'),
                  null,
                  Colors.blue,
                  () {})), // No navigation - just display balance
          const SizedBox(width: 15),
          Expanded(
              child: _buildBalanceCard(
                  userData.stars.toString(),
                  trans.get('stars_title'),
                  Icons.stars_rounded,
                  DesignTokens.primaryGold,
                  () {})), // No navigation - just display balance
        ],
      ),
    );
  }

  Widget _buildBalanceCard(String val, String label, IconData? icon,
      Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.16),
              blurRadius: 18,
              spreadRadius: 1,
            ),
          ],
        ),
        child: AppTheme.glassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          opacity: 0.08,
          borderGlow: true,
          child: Row(
            children: [
              icon == null
                  ? const PointAppleIcon(size: 24)
                  : Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 9)),
                    Text(val,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis)
                  ]))
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionsGrid(
      UserModel userData, Translations trans, int realLevel) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.fromLTRB(10, 18, 10, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.06),
            Colors.white.withValues(alpha: 0.015),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: DesignTokens.primaryGold.withValues(alpha: 0.10),
            blurRadius: 26,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _quickAction(
                trans.get('level'),
                Icons.flag_circle_outlined,
                Colors.pinkAccent,
                () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const UserLevelPage())),
                badge: '$realLevel'),
          ),
          Expanded(
            child: _quickAction(
                trans.get('family'),
                Icons.shield_outlined,
                Colors.purpleAccent,
                () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const FamilyPage()))),
          ),
          Expanded(
            child: _quickAction(
                trans.get('badges'),
                Icons.workspace_premium_outlined,
                Colors.orangeAccent,
                () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const BadgesPage()))),
          ),
          Expanded(
            child: _quickAction(
                trans.get('my_appearance'),
                Icons.auto_fix_high_outlined,
                Colors.cyanAccent,
                () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AppearancePage()))),
          ),
        ],
      ),
    );
  }

  Widget _quickAction(
      String label, IconData icon, Color color, VoidCallback onTap,
      {String? badge}) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: 86,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                            color: color.withValues(alpha: 0.38), width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.24),
                            blurRadius: 15,
                            spreadRadius: 1,
                          ),
                        ]),
                    child: Icon(icon, color: color, size: 28)),
                if (badge != null)
                  Positioned(
                    top: -8,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                          color: DesignTokens.primaryGold,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: DesignTokens.primaryGold
                                  .withValues(alpha: 0.5),
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ]),
                      child: Text(badge,
                          style: const TextStyle(
                              color: Colors.black,
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildMainOptionsList(UserModel userData, Translations trans) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          _listOption(
              1,
              trans.get('daily_tasks'),
              Icons.task_alt,
              Colors.greenAccent,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const DailyTasksPage())),
              info: 'احصل على مكافآت 🏆'),
          _listOption(
              2,
              trans.get('daily_rewards'),
              Icons.event_available,
              Colors.orange,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const DailyRewardsPage())),
              info: 'استلم جائزتك 🎁'),
          _listOption(
              3,
              'مكافآت الولاء الملكية',
              Icons.stars_rounded,
              const Color(0xFF00F2FE),
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const RewardsPage())),
              onInfoTap: _showRoyalRewardsNotice),
          _listOption(
              4,
              trans.get('vip_center'),
              Icons.military_tech_outlined,
              Colors.amber,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const VipCenterPage()))),
          _listOption(
              5,
              trans.get('vip_subscription'),
              Icons.stars_rounded,
              DesignTokens.primaryGold,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const VipSubscriptionPage())),
              info: 'كن ملكياً 🔥'),
          if (userData.isAgent)
            _listOption(
                6,
                trans.get('agent_panel'),
                Icons.admin_panel_settings_outlined,
                Colors.cyan,
                () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AgentControlPanel())),
                info: '⚡'),
          _listOption(
              7,
              trans.get('agency_create'),
              Icons.castle_outlined,
              Colors.blueAccent,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const AgentDashboardPage()))),
          _listOption(
              8,
              trans.get('friendly_points'),
              Icons.favorite_outline,
              Colors.orange,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PointsPage()))),
          _listOption(
              9,
              trans.get('invite_center'),
              Icons.mail_outline,
              Colors.purpleAccent,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const InvitesPage())),
              info: 'ادعُ واحصل على مكافأة 🚀'),
          _listOption(
              10,
              trans.get('store'),
              Icons.store_mall_directory_outlined,
              Colors.pink,
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const StorePage()))),
          _listOption(
              11,
              'مركز المهام الملكي',
              Icons.stars_rounded,
              DesignTokens.primaryGold,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const RoyalTaskCenterPage())),
              info: 'احصل على نجوم ذهبية ⭐'),
          _listOption(
              12,
              trans.get('support'),
              Icons.help_outline,
              Colors.deepPurpleAccent,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const SupportCenterPage()))),
        ],
      ),
    );
  }

  Widget _listOption(
      int index, String title, IconData icon, Color color, VoidCallback onTap,
      {String? info, VoidCallback? onInfoTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.055),
            Colors.white.withValues(alpha: 0.018),
          ],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.10),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: color.withValues(alpha: 0.14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text('$index',
                      style: const TextStyle(
                          color: Colors.white24,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 12),
                Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: color.withValues(alpha: 0.22)),
                        boxShadow: [
                          BoxShadow(
                              color: color.withValues(alpha: 0.20),
                              blurRadius: 12)
                        ]),
                    child: Icon(icon, color: color, size: 24)),
                const SizedBox(width: 14),
                Expanded(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    if (info != null)
                      Text(info,
                          style: const TextStyle(
                              color: DesignTokens.primaryGold,
                              fontSize: 10,
                              fontWeight: FontWeight.bold)),
                  ],
                )),
                if (onInfoTap != null)
                  IconButton(
                    tooltip: 'معلومات مكافآت الولاء الملكية',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.info_outline,
                        color: Colors.white54, size: 19),
                    onPressed: onInfoTap,
                  ),
                const Icon(Icons.arrow_forward_ios,
                    color: Colors.white38, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showRoyalRewardsNotice() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تنبيه مكافآت الولاء الملكية'),
        content: const Text(
          'النقاط والعملات وهدايا الولاء الملكية مجانية وافتراضية داخل التطبيق فقط. يحصل المستخدم عليها من نشاطه داخل التطبيق، مثل تسجيل الدخول وتوثيق البريد الإلكتروني ورقم الهاتف، ويمكن استخدامها لاستلام هدايا وموضوعات داخل التطبيق فقط. لا تملك أي قيمة نقدية خارج التطبيق، ولا يمكن سحبها أو استبدالها بأموال.',
          textAlign: TextAlign.right,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('فهمت'),
          ),
        ],
      ),
    );
  }
}

/// شارةية متحركة صغيرة — تُستخدم في بانر عضوية رويال
class _VipBadgeEmblem extends StatefulWidget {
  final Map<String, dynamic>? badge;
  final String fallbackIcon;
  final bool reverse;

  const _VipBadgeEmblem({
    required this.badge,
    required this.fallbackIcon,
    this.reverse = false,
  });

  @override
  State<_VipBadgeEmblem> createState() => _VipBadgeEmblemState();
}

class _VipBadgeEmblemState extends State<_VipBadgeEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _badgeIcon() {
    final badge = widget.badge;
    if (badge != null) {
      final icon = badge['icon']?.toString() ?? '';
      if (badge['isImage'] == true &&
          icon.startsWith('http')) {
        return SmartCachedImage(
            imageUrl: icon, width: 38, height: 38, fit: BoxFit.contain);
      }
      if (icon.isNotEmpty) {
        return Text(icon,
            style: const TextStyle(
                fontSize: 34,
                shadows: [
                  Shadow(
                      color: Color(0xAAFFD700), blurRadius: 14),
                  Shadow(color: Colors.black54, blurRadius: 4),
                ]));
      }
    }
    return Text(widget.fallbackIcon,
        style: const TextStyle(
            fontSize: 34,
            shadows: [
              Shadow(color: Color(0xAAFFD700), blurRadius: 14),
              Shadow(color: Colors.black54, blurRadius: 4),
            ]));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = widget.reverse ? 1 - _controller.value : _controller.value;
        final floatY = -5 * t;
        final scale = 1 + 0.18 * t;
        return Transform.translate(
          offset: Offset(0, floatY),
          child: Transform.scale(scale: scale, child: _badgeIcon()),
        );
      },
    );
  }
}
