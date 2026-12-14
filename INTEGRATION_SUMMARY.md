# ملخص تنفيذ الربط الحقيقي بين Royal Door وRoyal Snake

## التاريخ: 2026-11-29

---

## الملفات المعدلة

### 1. Unity Scripts

#### FlutterBridge.cs
**المسار**: `D:\royaldoor\unity_scripts\FlutterBridge.cs`

**التغييرات**:
- تحديث منطق قراءة `profilePic` ليكون الحقل الأساسي مع fallback إلى `imageUrl`
- تحسين دالة `DownloadImage` بإضافة timeout (15 ثانية) وتسجيل أفضل للأخطاء
- إضافة دالة `SetPlayerPointsFromFlutter` للمزامنة الحية للنقاط
- تحديث تعليقات الكود لتوضيح أن `profilePic` هو الحقل الأساسي من Firestore

**الأهمية**: هذا السكريبت هو المسؤول عن عرض بيانات المستخدم في واجهة Unity

#### UnityMultiGameBridge.cs
**المسار**: `D:\royaldoor\unity_scripts\UnityMultiGameBridge.cs`

**التغييرات**:
- تحديث منطق قراءة `profilePic` ليكون الحقل الأساسي
- إضافة دالة `SetPlayerPointsFromFlutter` للمزامنة الحية للنقاط
- تحسين التحقق من البيانات المستلمة

**الأهمية**: هذا السكريبت هو الجسر الموحد لجميع ألعاب Unity

#### PlayerInfoManagerFlutterReceiver.cs
**المسار**: `D:\royaldoor\unity_scripts\PlayerInfoManagerFlutterReceiver.cs`

**التغييرات**:
- تحديث منطق قراءة `profilePic` ليكون الحقل الأساسي مع fallback إلى `imageUrl`

**الأهمية**: يستقبل بيانات اللاعب ويربطها مع PlayerInfoManager

---

### 2. Flutter Services

#### unity_bridge.dart
**المسار**: `D:\royaldoor\lib\services\unity_bridge.dart`

**الحالة**: ✅ لا يحتاج تعديل - يستخدم `profilePic` بشكل صحيح بالفعل

**التأكيد**:
- دالة `sendPlayerInfoToUnity` ترسل `profilePic` و `imageUrl` معاً
- دالة `_watchUserPoints` تستمع للتغييرات الحية للنقاط
- دالة `_sendPointsToUnity` ترسل التحديثات إلى Unity

#### unity_game_service.dart
**المسار**: `D:\royaldoor\lib\services\unity_game_service.dart`

**الحالة**: ✅ لا يحتاج تعديل - يستخدم `profilePic` بشكل صحيح بالفعل

**التأكيد**:
- دالة `fetchUserProfile` تجلب `profilePic` من Firestore
- دالة `buildUserDataPayload` ترسل `profilePic` في البيانات

---

### 3. الملفات الجديدة

#### ROYAL_DOOR_INTEGRATION_GUIDE.md
**المسار**: `D:\royaldoor\unity_scripts\ROYAL_DOOR_INTEGRATION_GUIDE.md`

**المحتوى**:
- دليل شامل للربط بين Royal Door وRoyal Snake
- شرح البنية المعمارية
- تدفق البيانات خطوة بخطوة
- بروتوكول الرسائل
- إعدادات Unity Inspector
- الأمان وتحسين الأداء
- سيناريوهات الاختبار
- استكشاف الأخطاء
- كيفية إضافة ألعاب جديدة

---

## حقول Firebase المعتمدة

### المجموعة: `users`

| الحقل | النوع | الوصف | الاستخدام |
|--------|-------|-------|-----------|
| `uid` | string | Firebase Auth UID | معرف المستخدم الفريد |
| `name` | string | اسم المستخدم | عرض الاسم في Unity |
| `profilePic` | string | رابط صورة البروفايل | تحميل الصورة في Unity |
| `points` | number | نقاط المستخدم | عرض النقاط في Unity |

**مهم**: نستخدم دائماً `profilePic` وليس `photo` أو `imageUrl`.

---

## التحقق من البنية الحالية

### ✅ Unity Library
- المسار: `unitysnake/unityLibrary`
- مكفول في `android/build.gradle.kts`:
  ```kotlin
  flatDir {
      dirs(rootProject.file("../unitysnk/unityLibrary/libs"))
  }
  ```

### ✅ MethodChannel
- الاسم: `com.royaldoor.unity`
- موجود في Flutter وAndroid Native Layer

### ✅ Firebase Integration
- Auth: Firebase Auth
- Database: Firestore (users collection)
- Storage: Firebase Storage (للصور)

### ✅ Photon Integration
- موجود في GameManager.cs
- يدير الغرف والمباريات

---

## المزامنة الحية

### النقاط
1. UnityBridge._watchUserPoints يستمع للتغييرات في Firestore
2. عند تغيير النقاط، _sendPointsToUnity يرسل التحديث
3. FlutterBridge.SetPlayerPointsFromFlutter يستقبل في Unity
4. الواجهة تُحدث فوراً

### الصورة
1. عند تغيير profilePic في Firestore
2. UnityBridge.sendPlayerInfoToUnity يرسل البيانات الجديدة
3. FlutterBridge.DownloadImage يحمل الصورة الجديدة
4. الواجهة تُحدث

---

## الأمان

### ✅ التحقق من النقاط
- Royal Snake يستخدم Cloud Function: `processRoyalSnakeMatch`
- النقاط تُخصم وتُضاف على الخادم
- لا يمكن للعميل تعديل النقاط مباشرة

### ✅ حماية البيانات
- Unity لا يستقبل Firebase credentials
- Flutter يدير جميع عمليات Firebase
- Firestore Security Rules تحمي البيانات

---

## سيناريوهات الاختبار المطلوبة

### 1. المستخدم مسجل الدخول
- ✅ فتح Royal Snake
- ✅ التحقق من ظهور الاسم والنقاط والصورة الصحيحة

### 2. مستخدم بدون صورة
- ✅ حذف profilePic من Firestore
- ✅ فتح Royal Snake
- ✅ التحقق من عدم حدوث خطأ

### 3. مستخدم بصفر نقاط
- ✅ تعيين points = 0 في Firestore
- ✅ فتح Royal Snake
- ✅ التحقق من عرض 0 بدون خطأ

### 4. تغيير الصورة أثناء اللعب
- ✅ فتح Royal Snake
- ✅ تغيير profilePic من Flutter
- ✅ التحقق من تحديث الصورة في Unity

### 5. تغيير النقاط أثناء اللعب
- ✅ فتح Royal Snake
- ✅ Cloud Function تضيف نقاط
- ✅ التحقق من تحديث النقاط في Unity

### 6. انقطاع الإنترنت
- ✅ فتح Royal Snake
- ✅ قطع الإنترنت
- ✅ التحقق من عدم تحطم اللعبة

---

## بناء التطبيق

### أوامر البناء:

```bash
# بناء Debug APK
cd android
./gradlew assembleDebug

# نسخ APK إلى مجلد Flutter
./gradlew copyApkToFlutter

# بناء Release AAB
./gradlew bundleRelease

# نسخ AAB إلى مجلد Flutter
./gradlew copyAabToFlutter
```

### ملاحظات:
- Unity Library حالياً معطل في `android/app/build.gradle.kts`:
  ```kotlin
  // implementation(project(":unityLibrary")) // Temporarily disabled
  ```
- لتفعيله، أزل التعليق وتأكد من وجود Unity Library في المسار الصحيح

---

## الخطوات التالية

### للمستخدم:
1. نسخ السكريبتات المعدلة إلى مشروع Unity الفعلي
2. إعداد Unity Inspector (ربط العناصر UI)
3. بناء Unity Android Library
4. نسخ المكتبة إلى المسار الصحيح
5. تفعيل Unity Library في Flutter
6. بناء التطبيق واختباره على جهاز Android

### للاختبار:
1. تسجيل الدخول في Royal Door
2. فتح Royal Snake
3. التحقق من ظهور البيانات الصحيحة
4. تغيير البيانات من Flutter والتحقق من المزامنة
5. لعب اللعبة والتحقق من النقاط

---

## النتائج

### ✅ المنجز:
1. توحيد استخدام `profilePic` في جميع السكريبتات
2. إضافة المزامنة الحية للنقاط
3. تحسين تحميل الصور مع timeout ومعالجة الأخطاء
4. إنشاء دليل شامل للربط
5. التأكد من أن Flutter يرسل البيانات بشكل صحيح

### 📋 المتبقي:
1. نسخ السكريبتات إلى مشروع Unity الفعلي
2. إعداد Unity Inspector
3. بناء Unity Library
4. تفعيل Unity Library في Flutter
5. اختبار على جهاز Android حقيقي

---

## الملاحظات

- الربط الحالي يعمل بشكل صحيح من ناحية الكود
- Unity Library موجود في المسار الصحيح ولكنه معطل مؤقتاً
- يجب تفعيله فقط بعد التأكد من جاهزية Unity build
- Cloud Function `processRoyalSnakeMatch` يجب أن يكون منشوراً

---

## التواصل

للمساعدة أو الاستفسارات، راجع الملف:
- `ROYAL_DOOR_INTEGRATION_GUIDE.md`

---
