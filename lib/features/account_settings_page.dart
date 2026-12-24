import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_manager.dart';
import '../app_theme.dart';
import '../theme/design_tokens.dart';
import '../theme/reusable_widgets.dart';
import '../services/firestore_service.dart';
import '../services/content_visibility_service.dart';
import '../services/localization_service.dart';
import '../models/user_model.dart';
import 'edit_profile_page.dart';
import 'security_settings_page.dart';
import 'privacy_settings_page.dart';
import 'appearance_settings_page.dart';
import 'language_selection_page.dart';
import 'block_list_page.dart';
import 'auth/login_page.dart';
import 'admin/royal_admin_panel_entry.dart';
import 'about_app_page.dart';
import 'notification_settings_page.dart';
import 'data_settings_page.dart';
import 'voice_room_settings_page.dart';
import 'two_factor_auth_page.dart';
import 'session_management_page.dart';
import 'usage_statistics_page.dart';
import 'social_accounts_page.dart';
import 'advanced_settings_page.dart';
import '../main.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import '../services/effects/effects_cache_service.dart';
import '../services/effects/effects_settings_service.dart';
import '../services/user_settings_service.dart';
import '../services/session_tracking_service.dart';

class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key});

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  // bool _isDataSaverEnabled = false; // Removed unused field
  String _cacheSize = "0.0 MB";
  String _effectsCacheSize = "0.0 MB";
  EffectsSettings _effectsSettings = const EffectsSettings();
  final FirestoreService _firestoreService = FirestoreService();
  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  final List<String> _adminEmails = [
    "royaldoor86@gmail.com",
    "doorty86@gmail.com",
    "amjidhadi96@gmail.com",
    "shahadhadi.h@gmail.com",
  ];

  @override
  void initState() {
    super.initState();
    _getCacheSize();
    _loadEffectsSettings();
    _loadBannerAd();
  }

  void _loadBannerAd() {
    _bannerAd = AdManager().getBannerAd(
      size: AdSize.banner,
      onAdLoaded: () {
        setState(() {
          _isAdLoaded = true;
        });
      },
    );
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  Future<void> _loadEffectsSettings() async {
    await EffectsSettingsService.instance.load();
    final stats = await EffectsCacheService.instance.stats();
    setState(() {
      _effectsSettings = EffectsSettingsService.instance.settings;
      _effectsCacheSize =
          "${(stats.totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB";
    });
  }

  Future<void> _updateEffectsSettings({
    bool? preloadOnWifi,
    bool? preloadOnMobile,
    bool? allowOnDemandMobile,
    bool? preferLowData,
  }) async {
    await EffectsSettingsService.instance.update(
      preloadOnWifi: preloadOnWifi,
      preloadOnMobile: preloadOnMobile,
      allowOnDemandMobile: allowOnDemandMobile,
      preferLowData: preferLowData,
    );
    setState(() => _effectsSettings = EffectsSettingsService.instance.settings);
  }

  Future<void> _handleClearEffectsCache() async {
    await EffectsCacheService.instance.clearAll();
    await _loadEffectsSettings();
  }

  /* // Removed unused method
  Future<void> _saveSetting(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }
  */

  Future<void> _getCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      double totalSize = 0;
      if (tempDir.existsSync()) {
        tempDir.listSync(recursive: true, followLinks: false).forEach((entity) {
          if (entity is File) {
            totalSize += entity.lengthSync();
          }
        });
      }
      setState(() {
        _cacheSize = "${(totalSize / (1024 * 1024)).toStringAsFixed(2)} MB";
      });
    } catch (e) {
      debugPrint("Error calculating cache: $e");
    }
  }

  Future<void> _handleClearCache() async {
    final trans = Translations.of(context);
    showDialog(
      context: context,
      builder: (context) => RoyalConfirmDialog(
        title: trans.get('logout').contains('خروج')
            ? 'مسح ذاكرة التخزين المؤقت'
            : 'Clear Cache',
        message: trans.get('logout').contains('خروج')
            ? 'سيتم حذف الملفات المؤقتة لتسريع التطبيق.'
            : 'Temporary files will be deleted to speed up the app.',
        confirmLabel:
            trans.get('logout').contains('خروج') ? 'مسح الآن' : 'Clear Now',
        cancelLabel: trans.get('logout').contains('خروج') ? 'إلغاء' : 'Cancel',
        icon: Icons.delete_sweep_outlined,
        onConfirm: () async {
          final tempDir = await getTemporaryDirectory();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
          await _getCacheSize();
        },
      ),
    );
  }

  Future<void> _handleLogout() async {
    final trans = Translations.of(context);
    showDialog(
      context: context,
      builder: (context) => RoyalConfirmDialog(
        title: trans.get('logout'),
        message: trans.get('logout').contains('خروج')
            ? 'هل أنت متأكد من المغادرة؟'
            : 'Are you sure you want to leave?',
        confirmLabel: trans.get('logout').contains('خروج') ? 'خروج' : 'Logout',
        cancelLabel: trans.get('logout').contains('خروج') ? 'إلغاء' : 'Cancel',
        onConfirm: () async {
          // تعليم جلسة هذا الجهاز كمنتهية قبل تسجيل الخروج
          await SessionTrackingService().endSession();
          await FirebaseAuth.instance.signOut();
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (ctx) => const LoginPage()),
            (route) => false,
          );
        },
        icon: Icons.logout_rounded,
        iconColor: DesignTokens.semanticError,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Locale currentLocale = Localizations.localeOf(context);
    String languageText =
        currentLocale.languageCode == 'ar' ? 'العربية' : 'English';
    final user = FirebaseAuth.instance.currentUser;
    final trans = Translations.of(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        bottomNavigationBar: _isAdLoaded && _bannerAd != null
            ? Container(
                color: Theme.of(context).scaffoldBackgroundColor,
                height: _bannerAd!.size.height.toDouble(),
                width: _bannerAd!.size.width.toDouble(),
                child: AdWidget(ad: _bannerAd!),
              )
            : null,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text(trans.get('account_settings'),
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: AppTheme.background(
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
                final bool isOwner =
                    _adminEmails.contains(user?.email?.toLowerCase()) ||
                        userData.isOwner;

                return ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: 10,
                    bottom: MediaQuery.of(context).padding.bottom + 120,
                  ),
                  children: [
                    if (isOwner) ...[
                      _buildSectionTitle('السيادة والتحكم الملكي'),
                      _buildSettingCard(
                        icon: Icons.shield_moon_rounded,
                        title: 'لوحة التحكم الملكية',
                        onTap: () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const RoyalAdminPanelEntry()));
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    _buildSectionTitle(trans.get('account_settings')),
                    _buildSettingCard(
                      icon: Icons.person_outline,
                      title: trans.get('edit_profile'),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const EditProfilePage())),
                    ),
                    _buildSettingCard(
                      icon: Icons.security_outlined,
                      title: trans.get('privacy_and_security'),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SecuritySettingsPage())),
                    ),
                    _buildSettingCard(
                        icon: Icons.phonelink_lock,
                        title: 'التحقق بخطوتين (2FA)',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const TwoFactorAuthPage()))),
                    _buildSettingCard(
                        icon: Icons.devices,
                        title: 'إدارة الجلسات النشطة',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const SessionManagementPage()))),
                    _buildSettingCard(
                        icon: Icons.bar_chart,
                        title: 'إحصائيات الاستخدام',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const UsageStatisticsPage()))),
                    _buildSettingCard(
                        icon: Icons.link,
                        title: 'ربط الحسابات الاجتماعية',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SocialAccountsPage()))),
                    _buildSettingCard(
                        icon: Icons.settings_suggest,
                        title: 'الإعدادات المتقدمة',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AdvancedSettingsPage()))),
                    _buildSettingCard(
                      icon: Icons.palette_outlined,
                      title: trans.get('appearance_settings'),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AppearanceSettingsPage())),
                    ),
                    _buildSectionTitle(trans.get('privacy')),
                    _buildSettingCard(
                        icon: Icons.privacy_tip_outlined,
                        title: 'إعدادات الخصوصية المتقدمة',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const PrivacySettingsPage()))),
                    _buildSwitchCard(
                      icon: Icons.lock_outline,
                      title: trans.get('privacy'),
                      value: userData.isPrivate,
                      onChanged: (val) {
                        FirebaseFirestore.instance
                            .collection('users')
                            .doc(userData.uid)
                            .update({'isPrivate': val});
                        ContentVisibilityService.instance.invalidate();
                      },
                    ),
                    _buildSettingCard(
                      icon: Icons.block_flipped,
                      title: 'قائمة المحظورين',
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const BlockListPage())),
                    ),
                    _buildSectionTitle(trans.get('notifications')),
                    _buildSettingCard(
                        icon: Icons.notifications_active_outlined,
                        title: 'إعدادات الإشعارات المخصصة',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const NotificationSettingsPage()))),
                    _buildSwitchCard(
                      icon: Icons.volume_up_outlined,
                      title: 'المؤثرات الصوتية',
                      value: userData.soundEnabled,
                      onChanged: (val) {
                        FirebaseFirestore.instance
                            .collection('users')
                            .doc(userData.uid)
                            .update({'soundEnabled': val})
                          .then((_) => UserSettingsService.refreshCachedFlags());
                      },
                    ),
                    _buildSectionTitle('البيانات والتخزين المؤقت'),
                    _buildSettingCard(
                        icon: Icons.storage_outlined,
                        title: 'إعدادات البيانات',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DataSettingsPage()))),
                    _buildSettingCard(
                      icon: Icons.delete_sweep_outlined,
                      title: 'مسح ذاكرة التخزين المؤقت',
                      trailing: Text(_cacheSize,
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 12)),
                      onTap: _handleClearCache,
                    ),
                    _buildSectionTitle('ذاكرة المؤثرات'),
                    _buildSwitchCard(
                      icon: Icons.wifi_outlined,
                      title: 'تحميل مسبق على Wi-Fi',
                      value: _effectsSettings.preloadOnWifi,
                      onChanged: (v) => _updateEffectsSettings(preloadOnWifi: v),
                    ),
                    _buildSwitchCard(
                      icon: Icons.network_cell_outlined,
                      title: 'تحميل مسبق على بيانات الجوال',
                      value: _effectsSettings.preloadOnMobile,
                      onChanged: (v) => _updateEffectsSettings(preloadOnMobile: v),
                    ),
                    _buildSwitchCard(
                      icon: Icons.download_outlined,
                      title: 'السماح بالتحميل عند الطلب على الجوال',
                      value: _effectsSettings.allowOnDemandMobile,
                      onChanged: (v) => _updateEffectsSettings(allowOnDemandMobile: v),
                    ),
                    _buildSwitchCard(
                      icon: Icons.data_saver_on_outlined,
                      title: 'تفضيل توفير البيانات',
                      value: _effectsSettings.preferLowData,
                      onChanged: (v) => _updateEffectsSettings(preferLowData: v),
                    ),
                    _buildSettingCard(
                      icon: Icons.cleaning_services_outlined,
                      title: 'مسح ذاكرة المؤثرات',
                      trailing: Text(_effectsCacheSize,
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 12)),
                      onTap: _handleClearEffectsCache,
                    ),
                    _buildSectionTitle(trans.get('language')),
                    _buildSettingCard(
                      icon: Icons.language,
                      title: trans.get('language'),
                      trailing: Text(languageText,
                          style: const TextStyle(
                              color: DesignTokens.primaryGold, fontSize: 12)),
                      onTap: () {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => LanguageSelectionPage(
                                      currentLocale: currentLocale,
                                      onLanguageChanged: (Locale newLocale) =>
                                          MyApp.updateConfig(context,
                                              newLocale: newLocale),
                                    )));
                      },
                    ),
                    _buildSettingCard(
                        icon: Icons.info_outline,
                        title: trans.get('about_app'),
                        onTap: () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const AboutAppPage()));
                        }),
                    _buildSettingCard(
                        icon: Icons.mic,
                        title: 'إعدادات الغرف الصوتية',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const VoiceRoomSettingsPage()))),
                    const SizedBox(height: 30),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: RoyalButton(
                        label: trans.get('logout'),
                        onPressed: _handleLogout,
                        icon: Icons.logout_rounded,
                      ),
                    ),
                    const SizedBox(height: 120),
                  ],
                );
              }),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 20, 25, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: DesignTokens.primaryGold,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: DesignTokens.primaryGold.withValues(alpha: 0.7),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          HeadingText(title,
              color: DesignTokens.primaryGoldLight,
              fontWeight: FontWeight.bold,
              fontSize: 13),
        ],
      ),
    );
  }

  Widget _buildSettingCard(
      {required IconData icon,
      required String title,
      Widget? trailing,
      required VoidCallback onTap}) {
    final accent = _settingAccent(icon);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.30),
            const Color(0xFF241A3B).withValues(alpha: 0.78),
            const Color(0xFF120D24).withValues(alpha: 0.92),
          ],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 24,
            spreadRadius: 0,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.38),
            blurRadius: 14,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: GlassCard(
        padding: const EdgeInsets.all(0),
        borderRadius: BorderRadius.circular(20),
        hasBorder: false,
        shadows: [
          BoxShadow(
            color: accent.withValues(alpha: 0.20),
            blurRadius: 20,
            spreadRadius: 0,
          ),
        ],
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          leading: Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                    color: accent.withValues(alpha: 0.72), width: 1.1),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.48),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.24),
                    blurRadius: 5,
                    offset: const Offset(0, 3),
                  ),
                ]),
            child: Icon(icon, color: accent, size: 23),
          ),
          title: Text(title,
              style: const TextStyle(
                  color: DesignTokens.neutralWhite,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  shadows: [
                    Shadow(
                      color: Color(0x8C000000),
                      blurRadius: 5,
                      offset: Offset(0, 1),
                    ),
                  ])),
          trailing: trailing ??
              const Icon(Icons.arrow_forward_ios,
                  size: 14, color: Colors.white24),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _buildSwitchCard(
      {required IconData icon,
      required String title,
      required bool value,
      required Function(bool) onChanged}) {
    final accent = _settingAccent(icon);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.28),
            const Color(0xFF241A3B).withValues(alpha: 0.78),
          ],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.44), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.25),
            blurRadius: 23,
            spreadRadius: 0,
          ),
        ],
      ),
      child: GlassCard(
        padding: const EdgeInsets.all(0),
        borderRadius: BorderRadius.circular(20),
        hasBorder: false,
        shadows: [
          BoxShadow(
            color: accent.withValues(alpha: 0.19),
            blurRadius: 20,
            spreadRadius: 0,
          ),
        ],
        child: SwitchListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          secondary: Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                    color: accent.withValues(alpha: 0.68), width: 1.1),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.42),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ]),
            child: Icon(icon, color: accent, size: 23),
          ),
          title: Text(title,
              style: const TextStyle(
                  color: DesignTokens.neutralWhite,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  shadows: [
                    Shadow(
                      color: Colors.black54,
                      blurRadius: 5,
                      offset: Offset(0, 1),
                    ),
                  ])),
          value: value,
          activeThumbColor: accent,
          inactiveTrackColor: Colors.white10,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Color _settingAccent(IconData icon) {
    if (icon == Icons.security_outlined || icon == Icons.phonelink_lock) {
      return const Color(0xFF4DA3FF);
    }
    if (icon == Icons.notifications_active_outlined ||
        icon == Icons.volume_up_outlined) {
      return const Color(0xFFFF6B9D);
    }
    if (icon == Icons.link || icon == Icons.devices) {
      return const Color(0xFF58D6C5);
    }
    if (icon == Icons.delete_sweep_outlined || icon == Icons.logout_rounded) {
      return const Color(0xFFFF6B6B);
    }
    return DesignTokens.primaryGold;
  }
}
