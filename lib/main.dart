import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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
import 'services/vip_expiry_service.dart';
import 'services/family_service.dart';
// import 'widgets/banned_user_wrapper.dart'; // File not found

import 'package:firebase_database/firebase_database.dart';
import 'firebase_options.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'dart:io' show Platform;
import 'debug_facebook_keyhash.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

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
    if (!kIsWeb && Platform.isAndroid) {
      printFacebookKeyHash();
    }

    if (kIsWeb) {
      try {
        await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
      } catch (_) {}
    }

    if (kReleaseMode) {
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
            androidProvider: AndroidProvider.playIntegrity,
            appleProvider: AppleProvider.appAttest,
          );
        }
      } catch (e) {
        debugPrint('App Check activation error: $e');
      }
    }

    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    if (!kIsWeb) {
      FirebaseDatabase.instance.setPersistenceEnabled(true);
      FirebaseDatabase.instance
          .setPersistenceCacheSizeBytes(100 * 1024 * 1024);
    }

    await initializeDateFormatting('ar', null);

    unawaited(FcmService.initialize());
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Ads remain opt-in and never block startup or render a fullscreen activity.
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
    ThemeMode? themeMode,
    String? theme,
  }) {
    context.findAncestorStateOfType<_MyAppState>()?._updateConfigInternal(
          newLocale: newLocale,
          useRoyalTheme: useRoyalTheme,
          useLargeFont: useLargeFont,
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
  ThemeMode _themeMode = ThemeMode.dark;
  String _theme = 'royal';

  void _updateConfigInternal(
      {Locale? newLocale,
      bool? useRoyalTheme,
      bool? useLargeFont,
      ThemeMode? themeMode,
      String? theme}) {
    setState(() {
      if (newLocale != null) _locale = newLocale;
      if (useRoyalTheme != null) _useRoyalTheme = useRoyalTheme;
      if (useLargeFont != null) _useLargeFont = useLargeFont;
      if (themeMode != null) _themeMode = themeMode;
      if (theme != null) _theme = theme;
    });
  }

  @override
  void initState() {
    super.initState();
    TaskTrackingService().startTracking();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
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

      // بدء التحميل المسبق للأصول في الخلفية فور تشغيل التطبيق
      // تعطيل مؤقت لتجنب crash
      // if (mounted) PreloadService().init(context);

      await NotificationsService.initLocalNotifications();
      if (!mounted) return;
      await NotificationsService.setupInteractedMessage(context);
      await FcmService.registerTokenForCurrentUser();

      try {
        await RewardsService().cleanupExpiredRewards();
      } catch (e) {
        debugPrint('Error cleaning up expired rewards: $e');
      }

      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        try {
          // التحقق من انتهاء اشتراك VIP
          await VIPExpiryService.scheduleExpiryCheck();

          // حذف الدعوات المنتهية تلقائياً
          await FamilyService().cleanupExpiredInvitations();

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

            _updateConfigInternal(
              themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
              useLargeFont: fontSize > 16.0,
              useRoyalTheme: theme == 'royal',
              theme: theme,
            );
          }

          // المعالجة عند تشغيل التطبيق تكون تلقائية فقط لحساب الأيام الفائتة
          await RewardsService().processDueDailyRewardsForUser(currentUser.uid,
              isManualActivation: false);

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
        themeMode: _locale.languageCode == 'ar' ? ThemeMode.dark : _themeMode,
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
              textScaler: TextScaler.linear(_useLargeFont ? 1.12 : 1.0),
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

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('system_settings')
          .doc('global')
          .snapshots(),
      builder: (context, snapshot) {
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .snapshots(),
          builder: (context, userSnap) {
            if (userSnap.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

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

  static final List<Widget> _pages = <Widget>[
    const ProfilePage(),
    const RoyaleMatchPage(),
    const ChatsPage(),
    const VoiceRoomsPage(),
    const DiariesPage(),
  ];

  @override
  void initState() {
    super.initState();
    _checkDailyReward();
    _listenForIdRequests();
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
        }
      }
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
          {'day': '1', 'val': '500', 'type': 'star'},
          {'day': '2', 'val': '800', 'type': 'star'},
          {'day': '3', 'val': '5', 'type': 'point'},
          {'day': '4', 'val': '1000', 'type': 'star'},
          {'day': '5', 'val': '1500', 'type': 'star'},
          {'day': '6', 'val': '2000', 'type': 'star'},
          {'day': '7', 'val': '2000 نجوم 🪙 + 10 نقاط', 'type': 'mixed'},
        ];

        if (mounted) {
          DailyRewardPopup.show(context, rewards[streak]);
        }
      }
    }
  }

  @override
  void dispose() {
    _idRequestSub?.cancel();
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
        children: _pages,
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
