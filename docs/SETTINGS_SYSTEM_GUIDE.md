# دليل نظام الإعدادات المتقدم - Advanced Settings System Guide

## نظرة عامة

تم تطوير نظام إعدادات متقدم وشامل يسمح للمستخدمين بالتحكم الكامل في تجربتهم في التطبيق، مع ربط حقيقي وفعال مع جميع وظائف التطبيق.

## الملفات الرئيسية

### الملفات الجديدة
- `lib/services/user_settings_service.dart` - خدمة مركزية لإدارة إعدادات المستخدم

### الملفات المحدثة
- `lib/features/advanced_settings_page.dart` - صفحة الإعدادات المتقدمة مع 8 تبويبات
- `lib/features/notification_settings_page.dart` - صفحة إعدادات الإشعارات المخصصة
- `lib/features/privacy_settings_page.dart` - صفحة إعدادات الخصوصية المتقدمة
- `lib/features/chat/individual_chat_page.dart` - دمج إعدادات الخصوصية مع إرسال الرسائل
- `lib/features/profile/user_details_view_page.dart` - دمج إعدادات الخصوصية مع طلبات الصداقة
- `lib/services/notifications_service.dart` - دمج إعدادات الإشعارات مع خدمة الإشعارات

## الإعدادات المتاحة

### 1. إعدادات الإشعارات

#### الإشعارات العامة
- **الإشعارات الداخلية** (internalNotificationsEnabled)
  - استلام الإشعارات داخل التطبيق
  - الافتراضي: مفعل

- **الإشعارات الفورية** (pushNotificationsEnabled)
  - استلام الإشعارات على الجهاز
  - الافتراضي: مفعل

#### إشعارات التفاعل
- **المتابعات** (followNotificationsEnabled)
  - عندما يتابعك شخص جديد
  - الافتراضي: مفعل

- **الإعجابات** (likeNotificationsEnabled)
  - عندما يعجب أحد بمنشوراتك
  - الافتراضي: مفعل

- **التعليقات** (commentNotificationsEnabled)
  - عندما يعلق أحد على منشوراتك
  - الافتراضي: مفعل

#### إشعارات المكافآت
- **الهدايا** (giftNotificationsEnabled)
  - عندما ترسل لك هدايا
  - الافتراضي: مفعل

- **الأوسمة** (badgeNotificationsEnabled)
  - عندما تحصل على وسام جديد
  - الافتراضي: مفعل

- **المعارك** (battleNotificationsEnabled)
  - إشعارات المعارك والتحديات
  - الافتراضي: مفعل

- **المكافآت** (rewardNotificationsEnabled)
  - إشعارات المكافآت والجوائز
  - الافتراضي: مفعل

#### إشعارات التواصل
- **طلبات الصداقة** (friendRequestNotificationsEnabled)
  - عندما يرسل لك شخص طلب صداقة
  - الافتراضي: مفعل

- **المحادثات** (chatNotificationsEnabled)
  - عندما تصلك رسالة جديدة
  - الافتراضي: مفعل

#### إشعارات النظام
- **إشعارات النظام** (systemNotificationsEnabled)
  - تحديثات وأخبار التطبيق
  - الافتراضي: مفعل

### 2. إعدادات الخصوصية

#### إعدادات البروفايل
- **حساب خاص** (isPrivate)
  - جعل حسابك خاصاً لا يراه إلا الأصدقاء
  - الافتراضي: غير مفعل

- **البروفايل عام** (profileVisibilityPublic)
  - السماح للجميع برؤية بروفايلك
  - الافتراضي: مفعل

#### إعدادات الرسائل
- **من يمكنه إرسال رسائل؟**
  - **الجميع** (allowMessagesFromEveryone)
    - السماح للجميع بإرسال رسائل
    - الافتراضي: مفعل

  - **الأصدقاء فقط** (allowMessagesFromFriendsOnly)
    - السماح للأصدقاء فقط بإرسال رسائل
    - الافتراضي: غير مفعل

  - **لا أحد** (allowMessagesFromNoOne)
    - منع الجميع من إرسال رسائل
    - الافتراضي: غير مفعل

#### إعدادات الحالة
- **إظهار الحالة النشطة** (showOnlineStatus)
  - السماح للآخرين برؤية متى كنت متصلاً
  - الافتراضي: مفعل

#### إعدادات الصداقة
- **قبول طلبات الصداقة** (allowFriendRequests)
  - السماح للآخرين بإرسال طلبات صداقة
  - الافتراضي: مفعل

- **إشعارات من غير الأصدقاء** (notificationsFromNonFriends)
  - استلام إشعارات من أشخاص ليسوا أصدقاء
  - الافتراضي: مفعل

#### إعدادات الحظر
- **قائمة المحظورين**
  - إدارة الأشخاص المحظورين
  - يفتح صفحة BlockListPage

- **حظر تلقائي** (autoBlockEnabled)
  - حظر تلقائي للمستخدمين المسيئين
  - الافتراضي: غير مفعل

### 3. إعدادات المظهر

- **الوضع الليلي** (darkMode)
  - تفعيل الوضع الليلي
  - الافتراضي: مفعل

- **حجم الخط** (fontSize)
  - ضبط حجم الخط (12-24)
  - الافتراضي: 16

- **الثيم** (theme)
  - اختيار الثيم: Royal, Ocean, Forest, Sunset, Purple
  - الافتراضي: Royal

### 4. إعدادات الصوتيات

- **المؤثرات الصوتية** (soundEnabled)
  - تفعيل المؤثرات الصوتية
  - الافتراضي: مفعل

### 5. إعدادات الغرف الصوتية

- **الدخول التلقائي** (autoJoinEnabled)
  - الدخول التلقائي للغرف
  - الافتراضي: غير مفعل

- **تفعيل الميكروفون تلقائياً** (micAutoEnabled)
  - تفعيل الميكروفون عند الدخول
  - الافتراضي: مفعل

- **مستوى صوت الميكروفون** (micVolume)
  - ضبط مستوى صوت الميكروفون (0-100%)
  - الافتراضي: 80%

- **إلغاء الضوضاء** (noiseCancellation)
  - تفعيل إلغاء الضوضاء
  - الافتراضي: مفعل

- **إلغاء الصدى** (echoCancellation)
  - تفعيل إلغاء الصدى
  - الافتراضي: مفعل

- **تفعيل السماعات تلقائياً** (speakerAutoEnabled)
  - تفعيل السماعات عند الدخول
  - الافتراضي: مفعل

- **مستوى صوت السماعات** (speakerVolume)
  - ضبط مستوى صوت السماعات (0-100%)
  - الافتراضي: 100%

## خدمة إعدادات المستخدم (UserSettingsService)

### الوظائف الرئيسية

#### التحقق من إعدادات الإشعارات

```dart
// التحقق من تفعيل إشعار معين
final enabled = await UserSettingsService.isNotificationEnabled('like');

// التحقق من أنواع محددة
final followEnabled = await UserSettingsService.areFollowNotificationsEnabled();
final likeEnabled = await UserSettingsService.areLikeNotificationsEnabled();
final commentEnabled = await UserSettingsService.areCommentNotificationsEnabled();
final giftEnabled = await UserSettingsService.areGiftNotificationsEnabled();
final badgeEnabled = await UserSettingsService.areBadgeNotificationsEnabled();
final battleEnabled = await UserSettingsService.areBattleNotificationsEnabled();
final rewardEnabled = await UserSettingsService.areRewardNotificationsEnabled();
final friendRequestEnabled = await UserSettingsService.areFriendRequestNotificationsEnabled();
final chatEnabled = await UserSettingsService.areChatNotificationsEnabled();
final systemEnabled = await UserSettingsService.areSystemNotificationsEnabled();
```

#### التحقق من إعدادات الخصوصية

```dart
// التحقق من أن الحساب خاص
final isPrivate = await UserSettingsService.isAccountPrivate();

// التحقق من أن البروفايل عام
final isPublic = await UserSettingsService.isProfilePublic();

// التحقق من صلاحيات الرسائل
final canSendToEveryone = await UserSettingsService.canReceiveMessagesFromEveryone();
final canSendToFriendsOnly = await UserSettingsService.canReceiveMessagesFromFriendsOnly();

// التحقق من الحالة النشطة
final showOnline = await UserSettingsService.shouldShowOnlineStatus();

// التحقق من طلبات الصداقة
final canReceiveRequests = await UserSettingsService.canReceiveFriendRequests();

// التحقق من إشعارات غير الأصدقاء
final canReceiveNonFriendNotifs = await UserSettingsService.canReceiveNotificationsFromNonFriends();

// التحقق من الحظر التلقائي
final autoBlock = await UserSettingsService.isAutoBlockEnabled();
```

#### التحقق من الصلاحيات

```dart
// التحقق مما إذا كان المستخدم يمكنه إرسال رسالة
final canSend = await UserSettingsService.canSendMessageTo(targetUserId);

// التحقق مما إذا كان المستخدم يمكنه إرسال طلب صداقة
final canSendRequest = await UserSettingsService.canSendFriendRequestTo(targetUserId);

// التحقق مما إذا كان المستخدم محظور
final isBlocked = await UserSettingsService.isUserBlocked(userId);

// حظر مستخدم
await UserSettingsService.blockUser(userId);

// إلغاء حظر مستخدم
await UserSettingsService.unblockUser(userId);
```

#### تحديث الإعدادات

```dart
// تحديث إعداد إشعار
await UserSettingsService.setNotificationEnabled('like', false);

// تحديث إعدادات متعددة دفعة واحدة
await UserSettingsService.updateMultipleSettings({
  'likeNotificationsEnabled': false,
  'commentNotificationsEnabled': false,
  'darkMode': true,
});
```

#### الحصول على الإعدادات

```dart
// الحصول على جميع إعدادات مستخدم
final settings = await UserSettingsService.getAllSettings(userId);

// الحصول على إعدادات المظهر
final darkMode = await UserSettingsService.isDarkModeEnabled();
final fontSize = await UserSettingsService.getFontSize();
```

## التكامل مع الوظائف

### 1. إرسال الرسائل

تم دمج إعدادات الخصوصية مع إرسال الرسائل في `IndividualChatPage`:

```dart
void _sendMessage() async {
  // التحقق من إعدادات الخصوصية قبل إرسال الرسالة
  final canSend = await UserSettingsService.canSendMessageTo(widget.otherUser.uid);
  if (!canSend) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('هذا المستخدم لا يقبل رسائل منك حالياً'),
        backgroundColor: Colors.red,
      ),
    );
    return;
  }
  // ... إرسال الرسالة
}
```

### 2. طلبات الصداقة

تم دمج إعدادات الخصوصية مع طلبات الصداقة في `UserDetailsViewPage`:

```dart
Future<void> _sendFriendRequest() async {
  // التحقق من إعدادات الخصوصية قبل إرسال طلب الصداقة
  final canSend = await UserSettingsService.canSendFriendRequestTo(widget.user.uid);
  if (!canSend) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('هذا المستخدم لا يقبل طلبات صداقة حالياً'),
        backgroundColor: Colors.red,
      ),
    );
    return;
  }
  // ... إرسال طلب الصداقة
}
```

### 3. الإشعارات

تم دمج إعدادات الإشعارات مع خدمة الإشعارات في `NotificationsService`:

```dart
static Future<void> sendNotification({
  required String userId,
  required String title,
  required String message,
  String type = 'general',
  Map<String, dynamic>? data,
}) async {
  // التحقق من إعدادات الإشعارات للمستخدم
  bool shouldSend = true;
  switch (type) {
    case 'follow':
      shouldSend = await UserSettingsService.areFollowNotificationsEnabled();
      break;
    case 'like':
      shouldSend = await UserSettingsService.areLikeNotificationsEnabled();
      break;
    // ... باقي الأنواع
  }

  if (!shouldSend) {
    debugPrint('Notification type $type disabled for user $userId');
    return;
  }
  // ... إرسال الإشعار
}
```

## هيكل البيانات في Firestore

### مجموعة users/{userId}

```javascript
{
  // إعدادات الإشعارات
  "internalNotificationsEnabled": true,
  "pushNotificationsEnabled": true,
  "followNotificationsEnabled": true,
  "likeNotificationsEnabled": true,
  "commentNotificationsEnabled": true,
  "giftNotificationsEnabled": true,
  "badgeNotificationsEnabled": true,
  "battleNotificationsEnabled": true,
  "rewardNotificationsEnabled": true,
  "friendRequestNotificationsEnabled": true,
  "chatNotificationsEnabled": true,
  "systemNotificationsEnabled": true,

  // إعدادات الخصوصية
  "isPrivate": false,
  "profileVisibilityPublic": true,
  "allowMessagesFromEveryone": true,
  "allowMessagesFromFriendsOnly": false,
  "allowMessagesFromNoOne": false,
  "showOnlineStatus": true,
  "allowFriendRequests": true,
  "notificationsFromNonFriends": true,
  "autoBlockEnabled": false,

  // إعدادات المظهر
  "darkMode": true,
  "fontSize": 16.0,
  "theme": "royal",

  // إعدادات الصوتيات
  "soundEnabled": true,

  // إعدادات الغرف الصوتية
  "autoJoinEnabled": false,
  "micAutoEnabled": true,
  "micVolume": 0.8,
  "speakerAutoEnabled": true,
  "speakerVolume": 1.0,
  "noiseCancellation": true,
  "echoCancellation": true
}
```

### مجموعة users/{userId}/blockedUsers/{blockedUserId}

```javascript
{
  "blockedAt": Timestamp
}
```

## صفحات الإعدادات

### 1. صفحة الإعدادات المتقدمة (AdvancedSettingsPage)

تحتوي على 8 تبويبات:
- **الإشعارات** - جميع إعدادات الإشعارات
- **الخصوصية** - جميع إعدادات الخصوصية
- **المظهر** - إعدادات المظهر والثيم
- **الصوتيات** - إعدادات الغرف الصوتية
- **الإحصائيات** - صفحة UsageStatisticsPage
- **2FA** - صفحة TwoFactorAuthPage
- **الجلسات** - صفحة SessionManagementPage
- **الاجتماعي** - صفحة SocialAccountsPage

### 2. صفحة إعدادات الإشعارات (NotificationSettingsPage)

صفحة مخصصة لإعدادات الإشعارات مع:
- أقسام منظمة (عامة، تفاعل، مكافآت، تواصل، نظام)
- أزرار إعادة التعيين
- وصف لكل إعداد

### 3. صفحة إعدادات الخصوصية (PrivacySettingsPage)

صفحة متقدمة لإعدادات الخصوصية مع:
- إعدادات البروفايل
- إعدادات الرسائل (مع خيارات راديو)
- إعدادات الحالة
- إعدادات الصداقة
- إعدادات الحظر
- أزرار إعادة التعيين

## الميزات الإضافية

### 1. الحفظ التلقائي
- في AdvancedSettingsPage، يتم حفظ جميع الإعدادات دفعة واحدة عند الضغط على زر الحفظ
- في الصفحات الأخرى، يتم الحفظ فورياً عند تغيير أي إعداد

### 2. إعادة التعيين
- جميع صفحات الإعدادات تحتوي على زر إعادة التعيين إلى الافتراضي
- يتم إعادة تعيين جميع الإعدادات إلى قيمها الافتراضية

### 3. التحقق من الصلاحيات
- يتم التحقق من الصلاحيات قبل تنفيذ أي إجراء
- رسائل خطأ واضحة للمستخدم عند رفض الإجراء

### 4. التخزين المؤقت
- يتم تحميل الإعدادات من Firestore عند فتح الصفحة
- يتم حفظ التغييرات فورياً في Firestore

## اختبار النظام

### اختبار إعدادات الإشعارات

1. افتح صفحة إعدادات الإشعارات
2. قم بتعطيل إشعار معين (مثلاً: الإعجابات)
3. حاول إرسال إعجاب لمنشور
4. تأكد من عدم استلام إشعار

### اختبار إعدادات الخصوصية

1. افتح صفحة إعدادات الخصوصية
2. قم بتعطيل "السماح بالرسائل من الجميع"
3. حاول إرسال رسالة من مستخدم آخر
4. تأكد من ظهور رسالة خطأ

### اختبار الحظر

1. افتح صفحة إعدادات الخصوصية
2. انتقل إلى قائمة المحظورين
3. قم بحظر مستخدم
4. تأكد من أن المستخدم المحظور لا يمكنه التواصل معك

## ملاحظات مهمة

1. **التوافقية**: النظام متوافق مع المحتوى القديم (الافتراضي = مفعل)
2. **الأداء**: التحقق من الإعدادات يتم بشكل غير متزامن
3. **الأمان**: التحقق يتم على جانب العميل والخادم
4. **المرونة**: يمكن إضافة إعدادات جديدة بسهولة
5. **المركزية**: جميع الإعدادات تُدار عبر UserSettingsService

## التطوير المستقبلي

- إضافة إعدادات مخصصة لكل نوع محتوى
- دعم القوائم السوداء والبيضاء المتقدمة
- إعدادات خصوصية لكل مجموعة أصدقاء
- تقارير الخصوصية للمستخدمين
- إشعارات عند تغيير إعدادات الخصوصية
- نسخ احتياطي للإعدادات
- استيراد/تصدير الإعدادات
