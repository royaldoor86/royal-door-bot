# نظام الخصوصية - Privacy System

## نظرة عامة

تم تطوير نظام خصوصية متقدم للقصص واليوميات يسمح للمستخدمين بالتحكم في من يمكنه رؤية محتواهم، مشابه للتطبيقات العالمية مثل Instagram و Snapchat.

## مستويات الخصوصية

### 1. للعامة (Public)
- يمكن للجميع رؤية المحتوى
- المستوى الافتراضي
- مناسب للمحتوى الذي تريد مشاركته مع الجميع

### 2. للأصدقاء فقط (Friends Only)
- يمكن لأصدقائك فقط رؤية المحتوى
- يتطلب أن يكون المستخدم في قائمة أصدقائك
- مناسب للمحتوى الشخصي

### 3. أصدقاء الأصدقاء (Friends of Friends)
- يمكن لأصدقائك وأصدقاء أصدقائك رؤية المحتوى
- يوسع دائرة الوصول مع الحفاظ على بعض الخصوصية
- مناسب للمحتوى الذي تريد مشاركته مع مجتمعك الأقرب

## البنية التقنية

### الملفات الجديدة
- `lib/models/privacy_model.dart`: نموذج الخصوصية
- `lib/services/privacy_service.dart`: خدمة التحقق من الصلاحيات
- `lib/widgets/privacy_selector.dart`: واجهة اختيار الخصوصية

### الملفات المحدثة
- `lib/models/story_model.dart`: إضافة حقل privacy
- `lib/models/post_model.dart`: إضافة حقل privacy
- `lib/features/diaries/story_viewer.dart`: التحقق من الخصوصية قبل العرض
- `lib/features/diaries/widgets/story_card.dart`: التحقق من الخصوصية قبل النقر
- `lib/features/diaries/create_post_page.dart`: إضافة اختيار الخصوصية

## الاستخدام

### في إنشاء المنشورات

```dart
// في CreatePostPage
PrivacyLevel _privacyLevel = PrivacyLevel.public;

// في واجهة المستخدم
PrivacyDropdown(
  selectedPrivacy: _privacyLevel,
  onPrivacyChanged: (level) {
    setState(() => _privacyLevel = level);
  },
);

// عند الحفظ
final newPost = PostModel(
  // ... other fields
  privacy: _privacyLevel,
);
```

### في إنشاء القصص

```dart
// عند إنشاء قصة جديدة
final newStory = StoryModel(
  // ... other fields
  privacy: PrivacyLevel.friendsOnly, // أو أي مستوى آخر
);
```

### التحقق من الصلاحيات

```dart
// التحقق مما إذا كان المستخدم يمكنه رؤية المحتوى
final canView = await PrivacyService.canViewContent(
  contentOwnerId: 'owner_user_id',
  privacyLevel: PrivacyLevel.friendsOnly,
  viewerId: 'viewer_user_id',
);

if (canView) {
  // عرض المحتوى
} else {
  // عرض رسالة خطأ
}
```

### تصفية المحتوى

```dart
// تصفية القصص حسب الخصوصية
final visibleStories = await PrivacyService.filterStoriesByPrivacy(
  allStories,
  currentUserId,
);

// تصفية المنشورات حسب الخصوصية
final visiblePosts = await PrivacyService.filterPostsByPrivacy(
  allPosts,
  currentUserId,
);
```

## إعدادات المستخدم الافتراضية

يمكن للمستخدمين تعيين مستويات الخصوصية الافتراضية:

```dart
// الحصول على إعدادات الخصوصية
final settings = await PrivacyService.getUserPrivacySettings(userId);

// حفظ إعدادات الخصوصية
await PrivacyService.savePrivacySettings(UserPrivacySettings(
  userId: userId,
  defaultStoryPrivacy: PrivacyLevel.friendsOnly,
  defaultPostPrivacy: PrivacyLevel.public,
));
```

## التكامل مع Firestore

### هيكل البيانات

#### في مجموعة stories
```javascript
{
  "privacy": "public", // أو "friends_only" أو "friends_of_friends"
  // ... other fields
}
```

#### في مجموعة posts
```javascript
{
  "privacy": "public", // أو "friends_only" أو "friends_of_friends"
  // ... other fields
}
```

#### في مجموعة users/{userId}/settings/privacy
```javascript
{
  "defaultStoryPrivacy": "public",
  "defaultPostPrivacy": "friends_only",
  "allowStrangersToView": true,
  "hideFromStrangers": false
}
```

## الأمان والتحقق

### قواعد الوصول
1. **صاحب المحتوى**: يمكن دائماً رؤية محتواه الخاص
2. **العامة**: يمكن للجميع رؤية المحتوى
3. **الأصدقاء فقط**: يجب أن يكون المشاهد في قائمة أصدقائك
4. **أصدقاء الأصدقاء**: يجب أن يكون المشاهد صديق أو صديق صديق

### التحقق من الصداقة
```dart
// التحقق من صداقة مستخدمين
final areFriends = await PrivacyService._areFriends(userId1, userId2);

// الحصول على قائمة الأصدقاء
final friends = await PrivacyService.getUserFriends(userId);

// الحصول على أصدقاء الأصدقاء
final friendsOfFriends = await PrivacyService.getFriendsOfFriends(userId);
```

## واجهة المستخدم

### PrivacySelector
واجهة كاملة لاختيار مستوى الخصوصية مع أيقونات ووصف:

```dart
PrivacySelector(
  title: 'من يمكنه رؤية هذا؟',
  selectedPrivacy: _privacyLevel,
  onPrivacyChanged: (level) => setState(() => _privacyLevel = level),
)
```

### PrivacyDropdown
قائمة منسدلة مدمجة للاختصار:

```dart
PrivacyDropdown(
  selectedPrivacy: _privacyLevel,
  onPrivacyChanged: (level) => setState(() => _privacyLevel = level),
)
```

## ما يجب فعله الآن

### 1. تحديث Cloud Functions
تحديث دوال Cloud Functions لإرسال إشعارات مع مراعاة الخصوصية:

```javascript
// عند إرسال إشعار عن قصة جديدة
const canView = await checkPrivacy(storyData.privacy, recipientId, authorId);
if (canView) {
  await sendNotification(recipientId, notification);
}
```

### 2. إضافة إعدادات الخصوصية للملف الشخصي
إنشاء صفحة إعدادات للسماح للمستخدمين بتعيين مستويات الخصوصية الافتراضية:

```dart
// في صفحة الإعدادات
UserPrivacySettings settings = await PrivacyService.getUserPrivacySettings(userId);

// عرض واجهة لتعديل الإعدادات
PrivacySelector(
  title: 'خصوصية القصص الافتراضية',
  selectedPrivacy: settings.defaultStoryPrivacy,
  onPrivacyChanged: (level) async {
    settings.defaultStoryPrivacy = level;
    await PrivacyService.savePrivacySettings(settings);
  },
);
```

### 3. تحديث استعلامات Firestore
تحديث الاستعلامات لتضمين التحقق من الخصوصية:

```dart
// في DiariesPage
final stories = await PrivacyService.filterStoriesByPrivacy(
  fetchedStories,
  currentUserId,
);
```

### 4. إضافة مؤشرات الخصوصية في واجهة المستخدم
عرض أيقونة صغيرة تشير إلى مستوى الخصوصية في القصص والمنشورات:

```dart
Row(
  children: [
    Text(story.userName),
    const SizedBox(width: 4),
    Icon(
      story.privacy == PrivacyLevel.public ? Icons.public :
      story.privacy == PrivacyLevel.friendsOnly ? Icons.group :
      Icons.people_outline,
      size: 16,
      color: Colors.white54,
    ),
  ],
)
```

### 5. اختبار شامل
- اختبار كل مستوى من مستويات الخصوصية
- التحقق من أن الأصدقاء يمكنهم رؤية المحتوى
- التحقق من أن غير الأصدقاء لا يمكنهم رؤية المحتوى الخاص
- اختبار أصدقاء الأصدقاء
- اختبار التصفير بين المستويات

## ملاحظات مهمة

1. **التوافقية**: النظام متوافق مع المحتوى القديم (الافتراضي = عام)
2. **الأداء**: التحقق من الخصوصية يتم بشكل غير متزامن
3. **الأمان**: التحقق يتم على جانب الخادم والعميل
4. **المرونة**: يمكن إضافة مستويات خصوصية جديدة بسهولة

## المشاكل الشائعة

### المحتوى لا يظهر للمستخدمين المصرح لهم
- تأكد من أن العلاقات بين الأصدقاء محفوظة بشكل صحيح
- تحقق من هيكل البيانات في Firestore
- راجع logs التطبيق

### التحقق من الخصوصية بطيء
- استخدم التخزين المؤقت لقوائم الأصدقاء
- قلل عدد استعلامات Firestore
- فكر في استخدام Cloud Functions للتحقق من جانب الخادم

### الإعدادات الافتراضية لا تعمل
- تأكد من حفظ إعدادات المستخدم في Firestore
- تحقق من قراءة الإعدادات بشكل صحيح
- راجع تنسيق البيانات

## التطوير المستقبلي

- إضافة مستويات خصوصية مخصصة (مجموعات محددة)
- دعم القوائم السوداء والبيضاء
- إعدادات خصوصية لكل نوع محتوى
- تقارير الخصوصية للمستخدمين
- إشعارات عند تغيير إعدادات الخصوصية
