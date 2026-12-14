# Game Invite FCM Integration

هذا الدليل يشرح تفعيل Firebase Cloud Messaging لدعوات اللعب.

## نظرة عامة

يتم إرسال إشعارات FCM تلقائياً عند إنشاء دعوة لعب جديدة في مجموعة `gameInvites` باستخدام Firebase Cloud Functions.

## Cloud Function

### الموقع
`functions/src/notifications.ts`

### الوظيفة
```typescript
export const sendGameInviteNotification = functions.firestore
  .document("gameInvites/{inviteId}")
  .onCreate(async (snapshot, context) => {
    // ... implementation
  });
```

### سير العمل

1. **الإشعار يُرسل عند:**
   - إنشاء وثيقة جديدة في `gameInvites`
   - تكون الحالة `status === "pending"`

2. **البيانات المُرسلة:**
   - جلب `receiverId` من وثيقة الدعوة
   - قراءة `users/{receiverId}` للحصول على `fcmToken`
   - قراءة `users/{senderId}` للحصول على اسم المرسل

3. **محتوى الإشعار:**
   ```json
   {
     "notification": {
       "title": "دعوة للعب! 🎮",
       "body": "يدعوك [اسم المرسل] للعب [نوع اللعبة] ([عدد اللاعبين] لاعبين)"
     },
     "data": {
       "type": "game_invite",
       "inviteId": "invite_123",
       "senderId": "sender_456",
       "senderName": "اسم المرسل",
       "roomName": "room_789",
       "playerCount": "2",
       "entryPoints": "250",
       "gameType": "royal_xo"
     }
   }
   ```

4. **التحقق من الإعدادات:**
   - `gameNotificationsEnabled` في بيانات المستقبل
   - `pushNotificationsEnabled` في بيانات المستقبل

## Flutter Integration

### 1. معالجة الإشعارات

يتم معالجة إشعارات `game_invite` في `notification_router_service.dart`:

```dart
case 'game_invite':
  await _navigateToGameInvite(enhancedData, navigator);
  break;
```

### 2. التنقل إلى صفحة الدعوات

```dart
static Future<void> _navigateToGameInvite(
  EnhancedNotificationData data,
  NavigatorState navigator,
) async {
  // Mark notification as read
  // Navigate to GameInvitesPage
  navigator.push(
    MaterialPageRoute(
      builder: (_) => const GameInvitesPage(),
    ),
  );
}
```

### 3. التسجيل في FCM Service

تم إضافة `game_invite` إلى قائمة أنواع الإشعارات في `fcm_service.dart`:

```dart
if (type != null && 
    ['message', 'friendRequest', 'like', 'battle', 'story', 'dailyPost', 'game_invite']
        .contains(type)) {
  NotificationRouterService.handleNotificationTap(message.data);
}
```

## الأمان

### لا تضع مفاتيح سرية في Flutter

✅ **صحيح:**
- استخدام Cloud Functions للإرسال
- Firebase Admin SDK يعمل في الخادم فقط
- Service Account في بيئة Cloud Functions فقط

❌ **خطأ:**
- وضع Firebase Admin SDK في Flutter
- وضع Service Account في Flutter
- استخدام مفاتيح API مباشرة من Flutter

## البيانات المُرسلة في الإشعار

### الحقول الإلزامية
- `type`: `"game_invite"`
- `inviteId`: معرف الدعوة
- `senderId`: معرف المرسل
- `senderName`: اسم المرسل

### الحقول الاختيارية
- `roomName`: اسم الغرفة في Photon
- `playerCount`: عدد اللاعبين
- `entryPoints`: نقاط الدخول
- `gameType`: نوع اللعبة

## اختبار الإشعارات

### 1. إنشاء دعوة يدوياً
```dart
await _firestore.collection('gameInvites').add({
  'senderId': senderUserId,
  'senderName': 'اسم المرسل',
  'senderPhoto': 'url',
  'receiverId': receiverUserId,
  'roomName': 'test_room',
  'playerCount': 2,
  'entryPoints': 250,
  'status': 'pending',
  'gameType': 'royal_xo',
  'createdAt': FieldValue.serverTimestamp(),
  'expiresAt': Timestamp.fromDate(
    DateTime.now().add(const Duration(minutes: 10)),
  ),
});
```

### 2. التحقق من FCM Token
تأكد من أن المستقبل لديه `fcmToken` في وثيقة المستخدم:

```dart
final userDoc = await _firestore.collection('users').doc(userId).get();
final fcmToken = userDoc.data()?['fcmToken'];
print('FCM Token: $fcmToken');
```

### 3. التحقق من إعدادات الإشعارات
تأكد من أن الإعدادات مفعلة:

```dart
final gameNotificationsEnabled = userData['gameNotificationsEnabled'] ?? true;
final pushNotificationsEnabled = userData['pushNotificationsEnabled'] ?? true;
```

## نشر Cloud Functions

### 1. تجميع ونشر
```bash
cd functions
npm run build
firebase deploy --only functions
```

### 2. التحقق من النشر
```bash
firebase functions:log
```

## استكشاف الأخطاء

### الإشعار لا يصل

1. **تحقق من FCM Token:**
   - هل المستقبل لديه `fcmToken` صالح؟
   - هل التُوكين (`authorization`) صالح؟

2. **تحقق من إعدادات الإشعارات:**
   - هل `gameNotificationsEnabled = true`؟
   - هل `pushNotificationsEnabled = true`؟

3. **تحقق من Cloud Function:**
   - هل تم نشر الـ function بنجاح؟
   - هل هناك أخطاء في الـ logs؟

4. **تحقق من حالة الدعوة:**
   - هل `status = "pending"`؟
   - هل تم إنشاء الدعوة بشكل صحيح؟

### الإشعار يصل لكن لا يعمل

1. **تحقق من نوع الإشعار:**
   - هل `type = "game_invite"` في البيانات؟

2. **تحقق من المسار:**
   - هل `_navigateToGameInvite` مسجل بشكل صحيح؟
   - هل `GameInvitesPage` موجودة؟

3. **تحقق من Navigator:**
   - هل `navigatorKey` متاح؟
   - هل التطبيق في الخلفية أو المقدمة؟

## الملاحظات

- يتم إرسال الإشعار فقط عند إنشاء الدعوة (`onCreate`)
- الإشعارات لا تُرسل عند تحديث الدعوة (قبول/رفض)
- الإشعارات تحتوي على معلومات كاملة للتنقل والعرض
- تم تطبيق جميع ممارسات الأمان الموصى بها
