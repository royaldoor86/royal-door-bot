# نظام الإشعارات المحسن - Enhanced Notification System

## نظرة عامة

تم تطوير نظام إشعارات متقدم يدعم:
- **الربط العميق (Deep Linking)**: فتح التطبيق والانتقال مباشرة للمكان المناسب
- **أزرار الإجراءات (Action Buttons)**: أزرار تفاعلية في الإشعار
- **التمييز كمقروء**: للإعجابات وغيرها
- **الإلغاء**: للاستوريات واليوميات

## الميزات حسب النوع

### 1. الرسائل (Messages)
- **أزرار**: رد، عرض
- **السلوك**: عند النقر يفتح المحادثة مباشرة
- **الاستخدام**:
```dart
await NotificationsService.sendMessageNotification(
  userId: 'recipient_user_id',
  senderName: 'اسم المرسل',
  message: 'نص الرسالة',
  chatId: 'chat_id',
  senderId: 'sender_user_id',
  messageId: 'message_id', // اختياري
);
```

### 2. طلبات الصداقة (Friend Requests)
- **أزرار**: قبول، رفض
- **السلوك**: عند النقر يفتح صفحة طلبات الصداقة
- **الاستخدام**:
```dart
await NotificationsService.sendFriendRequestNotification(
  userId: 'recipient_user_id',
  senderName: 'اسم المرسل',
  requestId: 'request_id',
);
```

### 3. الإعجابات (Likes)
- **السلوك**: تمييز كمقروء وإخفاء بعد النقر
- **الاستخدام**:
```dart
await NotificationsService.sendLikeNotification(
  userId: 'content_owner_id',
  likerName: 'اسم المعجب',
  targetId: 'post_or_story_id',
  targetType: 'post', // أو 'story'
);
```

### 4. المعارك (Battles)
- **أزرار**: دخول، خروج
- **السلوك**: عند النقر يفتح الغرفة
- **الاستخدام**:
```dart
await NotificationsService.sendBattleNotification(
  userId: 'user_id',
  roomName: 'اسم الغرفة',
  roomId: 'room_id',
  battleId: 'battle_id',
  battleName: 'اسم المعركة', // اختياري
);
```

### 5. الاستوريات (Stories)
- **أزرار**: إلغاء (لصاحب المحتوى فقط)
- **السلوك**: عند النقر يفتح العارض
- **الاستخدام**:
```dart
await NotificationsService.sendStoryNotification(
  userId: 'recipient_user_id',
  authorName: 'اسم الكاتب',
  storyId: 'story_id',
);
```

### 6. اليوميات (Daily Posts)
- **أزرار**: إلغاء (لصاحب المحتوى فقط)
- **السلوك**: عند النقر يفتح المنشور
- **الاستخدام**:
```dart
await NotificationsService.sendDailyPostNotification(
  userId: 'recipient_user_id',
  authorName: 'اسم الكاتب',
  postId: 'post_id',
);
```

## البنية التقنية

### الملفات الجديدة
- `lib/services/notification_router_service.dart`: خدمة التوجيه المحسنة

### الملفات المحدثة
- `lib/services/notifications_service.dart`: إضافة طرق إرسال محسنة
- `lib/services/fcm_service.dart`: دعم التوجيه المحسن
- `lib/main.dart`: استخدام مفتاح التنقل الجديد

### الفئات الرئيسية

#### `EnhancedNotificationData`
بيانات الإشعار المحسنة مع دعم الأزرار:
```dart
final data = EnhancedNotificationData.forMessage(
  chatId: 'chat_id',
  userId: 'user_id',
  messageId: 'message_id',
);
```

#### `NotificationAction`
تعريف زر إجراء:
```dart
NotificationAction(
  id: 'reply',
  label: 'رد',
  action: 'reply',
)
```

#### `NotificationRouterService`
خدمة التوجيه الرئيسية:
```dart
// معالجة النقر على الإشعار
await NotificationRouterService.handleNotificationTap(data);

// معالجة زر إجراء
await NotificationRouterService.handleNotificationTap(data, action: 'reply');

// عرض إشعار مع أزرار
await NotificationRouterService.showNotificationWithActions(
  title: 'عنوان',
  body: 'نص',
  data: data,
  id: 123,
);
```

## التكامل مع Cloud Functions

لإرسال إشعارات من Cloud Functions، استخدم البيانات التالية:

### مثال إشعار رسالة
```javascript
const message = {
  notification: {
    title: 'رسالة جديدة',
    body: 'نص الرسالة',
  },
  data: {
    type: 'message',
    chatId: 'chat_id',
    userId: 'sender_id',
    targetId: 'message_id',
    actions: JSON.stringify([
      { id: 'reply', label: 'رد', action: 'reply' },
      { id: 'view', label: 'عرض', action: 'view' },
    ]),
  },
  token: 'fcm_token',
};
```

### مثال إشعار طلب صداقة
```javascript
const message = {
  notification: {
    title: 'طلب صداقة جديد',
    body: 'أرسل لك طلب صداقة',
  },
  data: {
    type: 'friendRequest',
    userId: 'sender_id',
    targetId: 'request_id',
    actions: JSON.stringify([
      { id: 'accept', label: 'قبول', action: 'accept' },
      { id: 'reject', label: 'رفض', action: 'reject' },
    ]),
  },
  token: 'fcm_token',
};
```

## ملاحظات مهمة

1. **التوافقية**: النظام يدعم الإشعارات القديمة والجديدة معاً
2. **الأمان**: يتم التحقق من صلاحيات المستخدم قبل تنفيذ الإجراءات
3. **الأداء**: استخدام التخزين المؤقت للاستوريات لتحسين الأداء
4. **التجربة**: يعمل النظام سواء التطبيق مفتوح أو مغلق أو في الخلفية

## الاختبار

لاختبار النظام:
1. أرسل إشعار من Cloud Functions
2. تأكد من ظهور الأزرار (على Android)
3. اختبر النقر على الإشعار الرئيسي
4. اختبر النقر على أزرار الإجراءات
5. تحقق من التوجيه الصحيح داخل التطبيق

## المشاكل الشائعة

### الإشعارات لا تظهر
- تأكد من تفعيل إذن الإشعارات
- تحقق من FCM Token
- راجع logs التطبيق

### الأزرار لا تعمل
- تأكد من استخدام Android API 21+
- تحقق من تهيئة `flutter_local_notifications`
- راجع action IDs في البيانات

### التوجيه لا يعمل
- تأكد من استخدام `NotificationRouterService.navigatorKey`
- تحقق من أن الصفحات موجودة في routes
- راجع logs للتأكد من البيانات المستلمة

## التطوير المستقبلي

- إضافة المزيد من أنواع الإشعارات
- دعم iOS Action Buttons
- إضافة صور للإشعارات
- دعم الإشعارات المجمعة
