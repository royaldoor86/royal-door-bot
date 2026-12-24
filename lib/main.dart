import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'app_theme.dart';
import 'services/localization_service.dart';
import 'widgets/profile_with_frame.dart';
import 'services/fcm_service.dart';
import 'services/notifications_service.dart';
import 'services/notification_router_service.dart';
import 'services/daily_login_service.dart';
import 'services/session_tracking_service.dart';
import 'services/room_navigation_service.dart';
import 'services/user_settings_service.dart';
import 'widgets/daily_reward_popup.dart';
import 'widgets/id_change_request_dialog.dart';
import 'features/games/royal_xo/royal_xo_invite_dialog.dart';

// Features
import 'features/profile/profile_page.dart';
import 'features/games/games_page.dart';
import 'features/chat/chat_page.dart';
import 'features/rooms/rooms_page.dart';
import 'features/diaries/diaries_page.dart';
import 'features/auth/welcome_screen.dart';
import 'features/auth/auth_page.dart';
import 'features/auth/age_gate_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/signup_page.dart';
import 'features/auth/forgot_password_page.dart';
import 'features/store_page.dart';
import 'features/agent_dashboard_page.dart';
import 'features/admin/royal_admin_panel_entry.dart';
import 'widgets/web_banner_ad.dart';

// Services
import 'services/auth_service.dart';
import 'services/rewards_service.dart';
import 'services/task_tracking_service.dart';
import 'services/effects/effects_preload_service.dart';
import 'services/vip_expiry_service.dart';
import 'services/family_service.dart';
import 'services/ad_manager.dart';
// import 'widgets/banned_user_wrapper.dart'; // File not found

import 'package:firebase_database/firebase_database.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'dart:io' show Platform;
import 'debug_facebook_keyhash.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'firebase_bootstrap.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // الحد من ذاكرة كاش الصور لتجنب قتل التطبيق بسبب نفاد الذاكرة
  PaintingBinding.instance.imageCache
    ..maximumSize = 150
    ..maximumSizeBytes = 40 * 1024 * 1024;

  // لا ننتظر تهيئة Firebase قبل runApp — firebaseInit تعمل في الخلفية
  // منذ الاستيراد، وشاشة الترحيب تنتظرها بنفسها. هذا يجعل أول فريم
  // (شاشة الترحيب) يظهر مباشرة بدون شاشة سبلاش وسيطة.
  unawaited(firebaseInit.catchError((Object _) {}));

  runApp(const MyApp());
  unawaited(_loadEnvironmentInBackground());
  unawaited(_initializeBackendServices());
}

Future<void> _loadEnvironmentInBackground() async {
  try {
    await dotenv.load(fileName: 'assets/.env');
  } catch (_) {
    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {}
  }
}

Future<void> _initializeBackendServices() async {
  try {
    // انتظر جاهزية Firebase قبل لمس أي خدمة Firebase
    await firebaseInit;
    if (!kIsWeb && Platform.isAndroid) {
      printFacebookKeyHash();
    }

    if (kIsWeb) {
      try {
        await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
      } catch (_) {}
    }

    try {
      if (kIsWeb) {
        final siteKey = dotenv.env['RECAPTCHA_SITE_KEY']?.trim() ??
            dotenv.env['RECAPTCHA_V3_SITE_KEY']?.trim();
        if (siteKey != null && siteKey.isNotEmpty && siteKey != 'YOUR_SITE_KEY') {
          await FirebaseAppCheck.instance.activate(
            webProvider: ReCaptchaV3Provider(siteKey),
          );
        }
      } else {
        await FirebaseAppCheck.instance.activate(
          androidProvider: kDebugMode
              ? AndroidProvider.debug
              : AndroidProvider.playIntegrity,
          appleProvider:
              kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
        );
      }
    } catch (e) {
      debugPrint('App Check activation error: $e');
    }

    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 40 * 1024 * 1024,
    );

    if (!kIsWeb) {
      FirebaseDatabase.instance.setPersistenceEnabled(true);
      FirebaseDatabase.instance
          .setPersistenceCacheSizeBytes(20 * 1024 * 1024);
    }

    await initializeDateFormatting('ar', null);

    unawaited(Future<void>.delayed(
      const Duration(seconds: 2),
      () async => FcmService.initialize(),
    ).catchError((Object _) {}));
  } catch (e) {
    debugPrint('Backend initialization error: $e');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  static bool isRoyal(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>()?._useRoyalTheme ?? false;
  static bool isLargeFont(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>()?._useLargeFont ?? false;
  static String getTheme(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>()?._theme ?? 'royal';

  static void updateConfig(
    BuildContext context, {
    Locale? newLocale,
    bool? useRoyalTheme,
    bool? useLargeFont,
    double? fontSize,
    ThemeMode? themeMode,
    String? theme,
  }) {
    context.findAncestorStateOfType<_MyAppState>()?._updateConfigInternal(
          newLocale: newLocale,
          useRoyalTheme: useRoyalTheme,
          useLargeFont: useLargeFont,
          fontSize: fontSize,
          themeMode: themeMode,
          theme: theme,
        );
  }

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Locale _locale = const Locale('ar');
  bool _useRoyalTheme = false;
  bool _useLargeFont = false;
  double _fontSize = 16.0;
  ThemeMode _themeMode = ThemeMode.dark;
  String _theme = 'royal';

  void _updateConfigInternal(
      {Locale? newLocale,
      bool? useRoyalTheme,
      bool? useLargeFont,
      double? fontSize,
      ThemeMode? themeMode,
      String? theme}) {
    setState(() {
      if (newLocale != null) _locale = newLocale;
      if (useRoyalTheme != null) _useRoyalTheme = useRoyalTheme;
      if (fontSize != null) {
        _fontSize = fontSize.clamp(12.0, 24.0);
        _useLargeFont = _fontSize > 16.0;
      } else if (useLargeFont != null) {
        _useLargeFont = useLargeFont;
        _fontSize = useLargeFont ? 18.0 : 16.0;
      }
      if (themeMode != null) _themeMode = themeMode;
      if (theme != null) _theme = theme;
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.delayed(
      const Duration(seconds: 3),
      () {
        if (!mounted) return;
        TaskTrackingService().startTracking();
      },
    ).catchError((Object _) {}));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // انتظر جاهزية Firebase قبل أي استخدام لها في مهام ما بعد الإقلاع
      try {
        await firebaseInit;
      } catch (_) {
        return;
      }
      // Handle OAuth redirect result on app startup for web
      if (kIsWeb) {
        try {
          final auth = FirebaseAuth.instance;
          final result = await auth.getRedirectResult();
          if (result.user != null) {
            debugPrint('✅ OAuth redirect result found on startup: ${result.user?.email}');
            // User is already signed in from redirect, no action needed
          }
        } catch (e) {
          debugPrint('⚠️ No OAuth redirect result on startup: $e');
        }
      }

      // بدء التحميل المسبق للمؤثرات في الخلفية بعد جاهزية Firebase
      unawaited(firebaseInit.then((_) => EffectsPreloadService.instance.init()));

      unawaited(Future<void>.delayed(
        const Duration(seconds: 2),
        () async {
          await NotificationsService.initLocalNotifications();
          if (!mounted) return;
          await NotificationsService.setupInteractedMessage(context);
        },
      ).catchError((Object _) {}));

      // عرض إعلان فتح التطبيق (App Open) بعد استقرار الواجهة
      unawaited(Future<void>.delayed(
        const Duration(seconds: 4),
        () async {
          await AdManager().init();
          if (!mounted) return;
          AdManager().showAppOpenAdIfAvailable();
        },
      ).catchError((Object _) {}));

      try {
        await RewardsService().cleanupExpiredRewards();
      } catch (e) {
        debugPrint('Error cleaning up expired rewards: $e');
      }

      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        // تحميل كاش إعدادات الصوت/الإشعارات فوراً ليفحصها مشغّل الصوت وFCM
        unawaited(UserSettingsService.refreshCachedFlags()
            .catchError((Object _) {}));
        try {
          // التحقق من انتهاء اشتراك VIP
          await VIPExpiryService.scheduleExpiryCheck();

          // حذف الدعوات المنتهية تلقائياً
          try {
            await FamilyService()
                .cleanupExpiredInvitations(userId: currentUser.uid);
          } catch (e) {
            debugPrint('Error cleaning up expired invitations: $e');
          }

          // تحميل إعدادات المظهر من Firestore
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .get();
          if (userDoc.exists && mounted) {
            final data = userDoc.data() as Map<String, dynamic>;
            final darkMode = data['darkMode'] ?? true;
            final fontSize = (data['fontSize'] ?? 16.0).toDouble();
            final theme = data['theme'] ?? 'royal';
            final language = data['language']?.toString();

            _updateConfigInternal(
              themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
              fontSize: fontSize,
              useRoyalTheme: theme == 'royal',
              theme: theme,
              newLocale: language == 'en'
                  ? const Locale('en')
                  : const Locale('ar'),
            );
          }

          // المعالجة عند تشغيل التطبيق تكون تلقائية فقط لحساب الأيام الفائتة
          try {
            await RewardsService().processDueDailyRewardsForUser(currentUser.uid,
                isManualActivation: false);
          } catch (e) {
            debugPrint('Error processing due daily rewards: $e');
          }

          // Show Web Banner Ad on web startup
          if (kIsWeb && mounted) {
            await Future.delayed(const Duration(seconds: 3));
            if (mounted) {
              showWebBannerAdDialog(context);
            }
          }
        } catch (e) {
          debugPrint('Error processing due daily rewards: $e');
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Provider<AuthService>(
      create: (_) => AuthService(),
      child: MaterialApp(
        navigatorKey: NotificationRouterService.navigatorKey,
        title: 'Royale Dur',
        debugShowCheckedModeBanner: false,
        locale: _locale,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        themeMode: _themeMode,
        theme: AppTheme.themeData(
            isRoyal: _useRoyalTheme, mode: ThemeMode.light, theme: _theme),
        darkTheme: AppTheme.themeData(
            isRoyal: _useRoyalTheme, mode: ThemeMode.dark, theme: _theme),
        initialRoute: '/',
        routes: {
          '/': (context) => const WelcomeScreen(),
          '/auth': (context) => const AuthPage(),
          '/age-gate': (context) => const AgeGatePage(),
          '/login': (context) => const LoginPage(),
          '/signup': (context) => const SignupPage(),
          '/forgot-password': (context) => const ForgotPasswordPage(),
          '/home': (context) => const MaintenanceWrapper(child: MainNavigation()),
          '/preview_frame': (context) =>
              const MaintenanceWrapper(
                child: Scaffold(body: Center(child: ProfileWithFrame()))),
          // صفحات إضافية (بدون معاملات)
            '/store': (context) => const MaintenanceWrapper(child: StorePage()),
            '/agent-dashboard': (context) =>
              const MaintenanceWrapper(child: AgentDashboardPage()),
          '/admin-panel': (context) => const RoyalAdminPanelEntry(),
        },
        builder: (context, child) {
          final originalPadding = MediaQuery.of(context).padding;
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                  (_fontSize / 16.0).clamp(0.85, 1.25)),
              padding: EdgeInsets.only(
                top: originalPadding.top,
                bottom: originalPadding.bottom,
                left: originalPadding.left,
                right: (originalPadding.right - 11)
                    .clamp(0.0, originalPadding.right),
              ),
            ),
            child: child!,
          );
        },
      ),
    );
  }
}

class MaintenanceWrapper extends StatelessWidget {
  final Widget child;
  const MaintenanceWrapper({super.key, required this.child});

  bool _isPrivilegedUser(User? user, Map<String, dynamic>? userData) {
    if (user == null) return false;

    const ownerEmails = {
      'royaldoor86@gmail.com',
      'doorty86@gmail.com',
      'amjidhadi96@gmail.com',
      'shahadhadi.h@gmail.com',
    };
    if (ownerEmails.contains(user.email?.toLowerCase())) return true;

    final data = userData ?? const <String, dynamic>{};
    final role = data['role']?.toString().toLowerCase();
    return data['isOwner'] == true || role == 'owner';
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return _adminOnlyScreen();

    return StableStreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('system_settings')
          .doc('global')
          .snapshots(),
      builder: (context, snapshot) {
        return StableStreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .snapshots(),
          builder: (context, userSnap) {
            final userData = userSnap.data?.exists == true
                ? userSnap.data!.data() as Map<String, dynamic>?
                : null;

            if (!snapshot.hasData || !snapshot.data!.exists) return child;
            final settings = snapshot.data!.data() as Map<String, dynamic>?;

            // التحقق من وضع الصيانة فقط
            if (settings == null || !(settings['isMaintenanceMode'] ?? false)) {
              return child;
            }

            // الصيانة متاحة للمالك فقط
            if (!_isPrivilegedUser(currentUser, userData)) {
              final message = settings['maintenanceMessage'] ??
                  "نحن في صيانة دورية، نعود قريباً 👑";
              return _maintenanceScreen(message);
            }

            return child;
          },
        );
      },
    );
  }

  Widget _adminOnlyScreen() {
    return const Scaffold(
      backgroundColor: Color(0xFF0A1F1C),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Text(
            'هذا التطبيق متاح للأدمن والمسؤولين فقط',
            style: TextStyle(color: Colors.white, fontSize: 18),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _maintenanceScreen(String message) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1F1C),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.handyman_rounded,
                  size: 100, color: Color(0xFFD4AF37)),
              const SizedBox(height: 30),
              const Text(
                'عذراً، التطبيق في صيانة',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 15),
              Text(message,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                  textAlign: TextAlign.center),
              const SizedBox(height: 50),
              const CircularProgressIndicator(color: Color(0xFFD4AF37)),
            ],
          ),
        ),
      ),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;
  StreamSubscription? _idRequestSub;
  StreamSubscription? _sessionSub;
  final Map<int, Widget> _pageCache = {};

  Widget _buildLazyPage(int index) {
    return _pageCache.putIfAbsent(index, () {
      switch (index) {
        case 0:
          return const ProfilePage();
        case 1:
          return const RoyaleMatchPage();
        case 2:
          return const ChatsPage();
        case 3:
          return const VoiceRoomsPage();
        case 4:
          return const DiariesPage();
        default:
          return const SizedBox.shrink();
      }
    });
  }

  void _listenForIdRequests() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _idRequestSub =
        NotificationsService.notificationsStream(user.uid).listen((snapshot) {
      for (var doc in snapshot.docs) {
        final data = doc.data();
        if (data['read'] == true) continue;

        if (data['type'] == 'royal_id_request') {
          if (mounted) {
            IdChangeRequestDialog.show(context, data['data'], doc.id);
            doc.reference.update({'read': true});
          }
        } else if (data['type'] == 'royal_xo_invite') {
          if (mounted) {
            RoyalXoInviteDialog.show(context, data['data'] ?? {}, doc.id);
            doc.reference.update({'read': true});
          }
        } else if (data['type'] == 'room_invite' ||
            data['type'] == 'voice_room') {
          // الدخول التلقائي للغرف الصوتية عند تفعيل الإعداد
          unawaited(_maybeAutoJoinRoom(data).then((joined) {
            if (joined && mounted) {
              doc.reference.update({'read': true});
            }
          }).catchError((Object _) {}));
        }
      }
    });
  }

  /// دخول تلقائي للغرفة عند وصول دعوة، إذا كان المستخدم مفعّلاً
  /// إعداد "الدخول التلقائي" (autoJoinEnabled) في إعدادات الغرف الصوتية.
  Future<bool> _maybeAutoJoinRoom(Map<String, dynamic> data) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !mounted) return false;

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (userDoc.data()?['autoJoinEnabled'] != true) return false;

      final nested = data['data'];
      final roomId = (data['roomId'] ??
              data['targetId'] ??
              (nested is Map ? nested['roomId'] : null))
          ?.toString();
      if (roomId == null || roomId.isEmpty) return false;

      final roomDoc = await FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomId)
          .get();
      if (!roomDoc.exists || !mounted) return false;

      final room = <String, dynamic>{...roomDoc.data()!, 'id': roomDoc.id};
      await RoomNavigationService.joinRoom(context, room);
      return true;
    } catch (e) {
      debugPrint('Auto-join room failed: $e');
      return false;
    }
  }

  /// مراقبة جلسة هذا الجهاز: إذا أُلغيت من صفحة إدارة الجلسات
  /// (isActive=false أو حُذفت الوثيقة) يتم تسجيل الخروج فوراً.
  void _watchCurrentSession() {
    final user = FirebaseAuth.instance.currentUser;
    final sessionId = SessionTrackingService().currentSessionId;
    if (user == null || sessionId == null) return;

    _sessionSub?.cancel();
    _sessionSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('sessions')
        .doc(sessionId)
        .snapshots()
        .listen((doc) {
      if (!mounted) return;
      final revoked = !doc.exists || doc.data()?['isActive'] == false;
      if (!revoked) return;
      _sessionSub?.cancel();
      _sessionSub = null;
      FirebaseAuth.instance.signOut();
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    });
  }

  Future<void> _checkDailyReward() async {
    // ننتظر قليلاً حتى تكتمل واجهة المستخدم
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    final isReady = await DailyLoginService.isRewardReady();
    if (isReady && mounted) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final streak = (doc.data()?['rewardStreak'] ?? 0) % 7;

        // جلب بيانات المكافأة التالية
        final List<Map<String, dynamic>> rewards = [
          {'day': '1', 'val': '10', 'type': 'star'},
          {'day': '2', 'val': '5', 'type': 'point'},
          {'day': '3', 'val': '15', 'type': 'star'},
          {'day': '4', 'val': '10', 'type': 'point'},
          {'day': '5', 'val': '20', 'type': 'star'},
          {'day': '6', 'val': '15', 'type': 'point'},
          {'day': '7', 'val': '10+10+1', 'type': 'mixed'},
        ];

        if (mounted) {
          DailyRewardPopup.show(context, rewards[streak]);
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.delayed(
      const Duration(seconds: 3),
      () {
        if (!mounted) return;
        TaskTrackingService().startTracking();
      },
    ).catchError((Object _) {}));
    _checkDailyReward();
    _listenForIdRequests();
    // تسجيل/تحديث جلسة هذا الجهاز (يُنشئ الوثيقة مرة واحدة لكل جهاز)
    unawaited(SessionTrackingService()
        .initialize()
        .then((_) => _watchCurrentSession())
        .catchError((Object _) {}));
    // تسخين الصفحات الثقيلة (محادثات + يوميات) في الخلفية بعد الإقلاع
    // حتى تفتح فوراً عند أول تنقل — IndexedStack يُبقيها حيّة بعد بنائها
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        setState(() => _buildLazyPage(2)); // المحادثات
      });
      Future<void>.delayed(const Duration(milliseconds: 3000), () {
        if (!mounted) return;
        setState(() => _buildLazyPage(4)); // اليوميات
      });
    });
  }

  @override
  void dispose() {
    _idRequestSub?.cancel();
    _sessionSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isRoyal = MyApp.isRoyal(context);
    bool isLight = Theme.of(context).brightness == Brightness.light;
    final trans = Translations.of(context);

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: List<Widget>.generate(5, (index) {
          return _pageCache.containsKey(index)
              ? _buildLazyPage(index)
              : index == _selectedIndex
                  ? _buildLazyPage(index)
                  : const SizedBox.shrink();
        }),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
              top: BorderSide(
                  color: (isRoyal ? AppTheme.royalPink : AppTheme.royalGold)
                      .withAlpha(26),
                  width: 0.5)),
        ),
        child: BottomNavigationBar(
          backgroundColor: isLight
              ? Colors.white
              : (isRoyal ? const Color(0xFF1A051A) : const Color(0xFF020617)),
          type: BottomNavigationBarType.fixed,
          currentIndex: _selectedIndex,
          selectedItemColor: isRoyal ? AppTheme.royalPink : AppTheme.royalGold,
          unselectedItemColor: isLight ? Colors.black38 : Colors.white24,
          selectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
          unselectedLabelStyle: const TextStyle(fontSize: 10),
          onTap: (i) => setState(() => _selectedIndex = i),
          items: [
            BottomNavigationBarItem(
                icon: const Icon(Icons.person_outline),
                activeIcon: const Icon(Icons.person),
                label: trans.get('profile')),
            BottomNavigationBarItem(
                icon: const Icon(Icons.stars_outlined),
                activeIcon: const Icon(Icons.stars),
                label: trans.get('games')),
            BottomNavigationBarItem(
                icon: const Icon(Icons.chat_bubble_outline),
                activeIcon: const Icon(Icons.chat_bubble),
                label: trans.get('chats')),
            BottomNavigationBarItem(
                icon: const Icon(Icons.explore_outlined),
                activeIcon: const Icon(Icons.explore),
                label: trans.get('rooms')),
            BottomNavigationBarItem(
                icon: const Icon(Icons.home_outlined),
                activeIcon: const Icon(Icons.home),
                label: trans.get('diaries')),
          ],
        ),
      ),
    );
  }
}
