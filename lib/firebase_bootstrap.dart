import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';

/// مهمة التهيئة الوحيدة لـ Firebase — تبدأ فور استيراد الملف
/// ولا تحجب runApp، حتى تظهر شاشة الترحيب مباشرة بدون سبلاش إضافي.
/// أي شاشة/خدمة تحتاج Firebase تنتظر هذه المهمة فقط.
Future<void> firebaseInit = Firebase.apps.isEmpty
    ? Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
    : Future<void>.value();
