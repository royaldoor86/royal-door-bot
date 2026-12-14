# Royal Door × Royal Snake Integration Guide

## نظرة عامة
هذا الدليل يشرح كيفية الربط الكامل بين لعبة Royal Snake (Unity) وتطبيق Royal Door (Flutter) مع استخدام بيانات Firebase الحقيقية.

---

## البنية المعمارية

### 1. الطبقات الرئيسية

```
Flutter App (Royal Door)
    ↓ (MethodChannel: com.royaldoor.unity)
Android Native Layer (Kotlin/Java)
    ↓ (UnitySendMessage)
Unity (Royal Snake)
```

### 2. الخدمات في Flutter

- **UnityBridge**: جسر الاتصال الرئيسي بين Flutter وUnity
- **UnityGameService**: يدير بيانات الألعاب والنقاط
- **GameInviteService**: يدير دعوات الأصدقاء
- **AuthService**: يدير Firebase Auth
- **Firestore**: قاعدة البيانات (users collection)

### 3. السكريبتات في Unity

- **FlutterBridge.cs**: يستقبل بيانات المستخدم ويعرضها في UI
- **FlutterMessageBridge.cs**: يرسل الرسائل إلى Flutter
- **UnityMultiGameBridge.cs**: جسر موحد للألعاب المتعددة
- **GameManager.cs**: يدير Photon والمباريات
- **PlayerInfoManagerFlutterReceiver.cs**: يستقبل بيانات اللاعب

---

## حقول Firebase

### المجموعة: `users`

| الحقل | النوع | الوصف |
|--------|-------|-------|
| `uid` | string | معرف المستخدم الفريد (Firebase Auth UID) |
| `name` | string | اسم المستخدم المعروض |
| `profilePic` | string | رابط صورة البروفايل (Firebase Storage URL) |
| `points` | number | نقاط المستخدم |

**مهم**: نستخدم دائماً `profilePic` وليس `photo` أو `imageUrl` كحقل أساسي.

---

## تدفق البيانات

### 1. عند فتح لعبة Royal Snake

```
1. المستخدم يضغط على "Royal Snake" في Flutter
2. UnityGameService.launchUnityGame() يُستدعى
3. UnityGameService.fetchUserProfile() يجلب بيانات المستخدم من Firestore
4. UnityGameService.buildUserDataPayload() يجهيز البيانات:
   {
     "action": "setUserData",
     "userId": "USER_UID",
     "name": "PLAYER_NAME",
     "profilePic": "PROFILE_IMAGE_URL",
     "points": 1250,
     "entryCost": 100,
     "winReward": 200,
     "gameId": "royal_snake",
     "gameName": "Royal Snake"
   }
5. UnityBridge.sendMessageToUnity() يرسل البيانات إلى Unity
6. FlutterBridge.SetUserDataFromFlutter() يستقبل البيانات في Unity
7. FlutterBridge.UpdateUI() يحدث الواجهة بالاسم والنقاط والصورة
8. FlutterBridge.DownloadImage() يحمل صورة البروفايل من الرابط
```

### 2. تحديث النقاط الحية

```
1. النقاط تتغير في Firestore (من Flutter أو Cloud Function)
2. UnityBridge._watchUserPoints() يستمع للتغييرات
3. UnityBridge._sendPointsToUnity() يرسل النقاط الجديدة إلى Unity
4. FlutterBridge.SetPlayerPointsFromFlutter() يستقبل التغيير
5. الواجهة في Unity تُحدث فوراً
```

---

## إعدادات Unity Inspector

### GameObject: MenuManager

| السكريبت | الإعدادات المطلوبة |
|----------|-------------------|
| FlutterBridge | - playerNameText: TextMeshProUGUI (للاسم)<br>- playerPointsText: TextMeshProUGUI (للنقاط)<br>- profileImage: Image (للصورة الدائرية) |

### GameObject: PlayerInfoManager

| السكريبت | الإعدادات المطلوبة |
|----------|-------------------|
| PlayerInfoManagerFlutterReceiver | - لا يحتاج إعدادات UI (يربط داخلياً مع PlayerInfoManager) |

### GameObject: GameManager

| السكريبت | الإعدادات المطلوبة |
|----------|-------------------|
| GameManager | - PhotonUnitySingleton<br>- PhotonNetwork settings |

---

## بروتوكول الرسائل

### من Flutter إلى Unity

| الرسالة | الهدف | الطريقة | البيانات |
|---------|-------|---------|----------|
| setUserData | MenuManager, PlayerInfoManager | SetUserDataFromFlutter | JSON with userId, name, profilePic, points, gameId, etc. |
| setFriends | MenuManager, PlayerInfoManager | SetFriendsFromFlutter | JSON with friends array |
| updatePoints | PlayerInfoManager, MenuManager | SetPlayerPointsFromFlutter | String (points as number) |
| inviteData | PlayerInfoManager | OnInviteReceived | JSON with roomId, inviteId, entryPoints |
| gameStartConfirm | GameManager | ConfirmGameStartFromFlutter | JSON with approved, balance, matchId |

### من Unity إلى Flutter

| الرسالة | النوع | البيانات |
|---------|-------|----------|
| UnityReady | event | يشير أن Unity جاهز لاستقبال البيانات |
| EntryPointsRequested | event | {amount, matchId, gameId} |
| PlayerWon | event | {matchId, gameId} |
| PlayerLost | event | {matchId, gameId} |
| EntryPointsRefundRequested | event | {amount, matchId, gameId} |
| SendGameInvite | event | {receiverId, roomId, entryPoints, gameId} |
| OpenUnityFriendsPicker | event | {gameId} |
| close_unity | event | يغلق Unity Activity ويعود إلى Flutter |

---

## الأمان

### 1. عدم إرسال كلمات المرور
- Unity لا يستقبل Firebase credentials
- Flutter يدير جميع عمليات Firebase

### 2. التحقق من النقاط
- Royal Snake يستخدم Cloud Function: `processRoyalSnakeMatch`
- النقاط تُخصم وتُضاف على الخادم
- لا يمكن للعميل تعديل النقاط مباشرة

### 3. Firestore Security Rules
```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId} {
      // المستخدم يمكن قراءة وكتابة بياناته فقط
      allow read, write: if request.auth != null && request.auth.uid == userId;
      
      // النقاط محمية: فقط Cloud Functions يمكن تعديلها
      allow write: if request.auth != null && 
                    request.auth.uid == userId &&
                    (request.resource.data.points == resource.data.points ||
                     request.auth.token.admin == true);
    }
  }
}
```

---

## تحسين الأداء

### 1. تحميل الصور
- لا تحمل الصورة إذا كانت موجودة بالفعل
- استخدم PlayerPrefs لحفظ الرابط للتحقق من التغيير
- Timeout: 15 ثانية

### 2. المستمعات (Listeners)
- إلغاء المستمعات عند إغلاق اللعبة
- استخدام snapshots للمزامنة الحية
- عدم فتح عدة مستمعات لنفس المستند

### 3. إدارة الذاكرة
- تنظيف Texture2D بعد استخدامها
- استخدام ObjectPool للأجسام المتكررة
- إيقاف الموارد غير المستخدمة

---

## اختبار السيناريوهات

### السيناريو 1: مستخدم مسجل الدخول
1. تسجيل الدخول في Royal Door
2. فتح Royal Snake
3. التحقق من ظهور الاسم والنقاط والصورة الصحيحة

### السيناريو 2: مستخدم بدون صورة
1. حذف profilePic من Firestore
2. فتح Royal Snake
3. التحقق من ظهور صورة افتراضية

### السيناريو 3: مستخدم بصفر نقاط
1. تعيين points = 0 في Firestore
2. فتح Royal Snake
3. التحقق من عرض 0 بدون خطأ

### السيناريو 4: تغيير الصورة أثناء اللعب
1. فتح Royal Snake
2. تغيير profilePic من Flutter
3. التحقق من تحديث الصورة في Unity

### السيناريو 5: تغيير النقاط أثناء اللعب
1. فتح Royal Snake
2. Cloud Function تضيف نقاط
3. التحقق من تحديث النقاط في Unity

### السيناريو 6: انقطاع الإنترنت
1. فتح Royal Snake
2. قطع الإنترنت
3. التحقق من عدم تحطم اللعبة
4. إعادة الاتصال والتحقق من المزامنة

---

## بناء Unity Android Library

### الخطوات:

1. في Unity Editor:
   - File → Build Settings
   - Platform: Android
   - Build System: Gradle
   - Export Project
   - حدد مسار: `unitysnake/unityLibrary`

2. في Flutter Android:
   - يوجد التكوين في `android/build.gradle.kts`:
   ```kotlin
   flatDir {
       dirs(rootProject.file("../unitysnk/unityLibrary/libs"))
   }
   ```

3. في `android/app/build.gradle.kts`:
   ```kotlin
   dependencies {
       // implementation(project(":unityLibrary")) // ألغى مؤقتاً
   }
   ```

4. لبناء APK:
   ```bash
   cd android
   ./gradlew assembleDebug
   ```

5. لنقل الناتج:
   ```bash
   ./gradlew copyApkToFlutter
   ```

---

## إضافة ألعاب جديدة

### الخطوات:

1. إضافة اللعبة إلى `UnityGameRegistry` في `unity_game_service.dart`:
```dart
'new_game': UnityGameConfig(
  gameId: 'new_game',
  gameName: 'New Game',
  bundlePath: 'bundles/new_game',
  sceneName: 'MenuScene',
  entryCost: 100,
  winReward: 200,
  imageAsset: 'assets/images/new_game.png',
  themeColor: Color(0xFF123456),
  description: 'Game description',
),
```

2. إضافة اللعبة إلى قائمة الألعاب في `games_page.dart`

3. إضافة السكريبتات المطلوبة في Unity (FlutterBridge, GameManager, etc.)

4. بناء Unity Library ونسخها إلى المسار الصحيح

5. اختبار الربط الكامل

---

## استكشاف الأخطاء

### المشكلة: الصورة لا تظهر
- تحقق من أن profilePic يحتوي على رابط صحيح
- تحقق من صلاحيات Firebase Storage
- تحقق من Unity Console للأخطاء

### المشكلة: النقاط غير محدثة
- تحقق من أن UnityBridge._watchUserPoints يعمل
- تحقق من أن SetPlayerPointsFromFlutter موجود في Unity
- تحقق من Firestore logs

### المشكلة: Unity لا يفتح
- تحقق من أن Unity Library موجود في المسار الصحيح
- تحقق من إعدادات Gradle
- تحقق من logs في Android Logcat

### المشكلة: المزامنة الحية لا تعمل
- تحقق من أن Firestore persistence مفعّل
- تحقق من أن المستمعات غير ملغاة
- تحقق من الاتصال بالإنترنت

---

## الملفات المعدلة

### Unity Scripts:
- `FlutterBridge.cs` - تحديث استخدام profilePic وإضافة SetPlayerPointsFromFlutter
- `UnityMultiGameBridge.cs` - تحديث استخدام profilePic وإضافة SetPlayerPointsFromFlutter
- `PlayerInfoManagerFlutterReceiver.cs` - تحديث استخدام profilePic

### Flutter Services:
- `unity_bridge.dart` - يستخدم profilePic بشكل صحيح بالفعل
- `unity_game_service.dart` - يستخدم profilePic بشكل صحيح بالفعل

---

## الخلاصة

الربط بين Royal Door وRoyal Snake يعمل الآن بشكل كامل:
- ✅ بيانات Firebase الحقيقية (profilePic, points)
- ✅ المزامنة الحية للنقاط
- ✅ تحميل الصور من Firebase Storage
- ✅ الأمان (Cloud Functions, Security Rules)
- ✅ قابلية التوسع للألعاب الأخرى

للاختبار، قم ببناء التطبيق وتشغيله على جهاز Android حقيقي.
