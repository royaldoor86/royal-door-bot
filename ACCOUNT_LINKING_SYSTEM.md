# نظام توحيد الحسابات (Account Linking System)

## نظرة عامة
تم تطوير نظام متكامل لتوحيد الحسابات وربط طرق تسجيل الدخول المختلفة لضمان تجربة مستخدم سلسة ومنع إنشاء حسابات وهمية.

## المكونات الرئيسية

### 1. خدمة ربط الحسابات (Account Linking Service)
**الموقع:** `lib/services/account_linking_service.dart`

**الوظائف:**
- البحث عن حسابات موحدة بناءً على البريد الإلكتروني أو رقم الهاتف أو معرف المزود الاجتماعي
- ربط طرق تسجيل الدخول المختلفة بحساب موحد
- التحقق من صحة طرق تسجيل الدخول
- منع التسجيل الوهمي عبر التحقق من القائمة السوداء
- الحصول على معلومات كاملة عن طرق تسجيل الدخول المرتبطة

**الطرق الرئيسية:**
```dart
// البحث عن حساب موحد
static Future<String?> getUnifiedAccountId({
  String? email,
  String? phoneNumber,
  String? socialProviderId,
})

// ربط طريقة تسجيل دخول
static Future<bool> linkAuthProvider({
  required String primaryUid,
  required String providerType,
  String? email,
  String? phoneNumber,
  String? providerId,
  Map<String, dynamic>? additionalDetails,
})

// التحقق من صحة طريقة تسجيل الدخول
static Future<bool> validateAuthProvider({
  required String providerType,
  String? email,
  String? phoneNumber,
  String? providerId,
})

// التحقق من الحسابات الوهمية
static Future<bool> isFakeAccount({
  String? email,
  String? phoneNumber,
})

// معالجة تسجيل الدخول وربط الحسابات
static Future<void> handleSignInAndLinkAccounts({
  String? email,
  String? phoneNumber,
  required String provider,
  required Map<String, dynamic> providerDetails,
})

// الحصول على معلومات الاتصال الكاملة
static Future<Map<String, dynamic>> getAllContactInfo(String uid)
```

### 2. خدمة منع التسجيل الوهمي (Anti Fake Account Service)
**الموقع:** `lib/services/anti_fake_account_service.dart`

**الوظائف:**
- التحقق من صحة الحسابات باستخدام خوارزمية درجة الثقة
- اكتشاف الأنماط المشبوهة في البيانات
- التحقق من القيود الزمنية والجهاز
- إدارة القائمة السوداء
- تسجيل الحسابات المشبوهة للمراجعة

**العوامل المؤثرة في درجة الثقة:**
- صحة البريد الإلكتروني (المجالات المشبوهة)
- صحة رقم الهاتف
- التحقق من الأسماء المشبوهة
- سجل النشاط والقيود الزمنية
- عدد الحسابات من نفس الجهاز

**الطرق الرئيسية:**
```dart
// التحقق من صحة الحساب
static Future<AccountValidationResult> validateAccount({
  required String email,
  String? phoneNumber,
  String? name,
})

// إضافة إلى القائمة السوداء
static Future<bool> addToBlacklist({
  required String email,
  String? phoneNumber,
  String? reason,
})

// إزالة من القائمة السوداء
static Future<bool> removeFromBlacklist(String email)
```

### 3. تحديث نموذج المستخدم (User Model)
**الموقع:** `lib/models/user_model.dart`

**الحقول الجديدة:**
```dart
// معلومات طرق تسجيل الدخول
final List<String>? authProviders; // قائمة جميع طرق تسجيل الدخول المرتبطة
final String? lastAuthProvider; // آخر طريقة تسجيل دخول مستخدمة
final DateTime? lastAuthAt; // تاريخ آخر تسجيل دخول

// معلومات توحيد الحسابات
final String? primaryAccountId; // المعرف الأساسي للحساب الموحد
final List<String>? linkedAccounts; // قائمة معرفات الحسابات المرتبطة
final Map<String, dynamic>? linkedProviders; // تفاصيل مقدمي الخدمة المرتبطين
final bool? isPrimaryAccount; // هل هذا هو الحساب الأساسي
```

### 4. تحديث خدمة التهيئة (User Bootstrap Service)
**الموقع:** `lib/services/user_bootstrap_service.dart`

**التحسينات:**
- التحقق من وجود حساب موحد قبل إنشاء حساب جديد
- ربط المستخدمين الجدد بالحسابات الموحدة الموجودة
- تحديث معلومات المصادقة تلقائياً
- إنشاء سجلات ربط الحسابات

### 5. تحديث خدمة المصادقة (Auth Service)
**الموقع:** `lib/services/auth_service.dart`

**التحسينات:**
- دمج خدمة ربط الحسابات في جميع طرق تسجيل الدخول
- التحقق من صحة البيانات قبل التسجيل
- معالجة توحيد الحسابات تلقائياً
- دعم طرق تسجيل الدخول المتعددة (Email, Phone, Google, Facebook)

### 6. Cloud Functions
**الموقع:** `functions/src/accountLinking.ts`

**الوظائف:**
- `checkAndLinkAccounts`: التحقق من الحسابات الموحدة وربطها
- `checkFakeAccount`: التحقق من الحسابات الوهمية والمحظورة
- `getLinkedAuthProviders`: الحصول على معلومات طرق تسجيل الدخول المرتبطة

### 7. تحديث لوحة التحكم (Admin Panel)
**الموقع:** `lib/features/admin/admin_users_page.dart`

**الميزات الجديدة:**
- عرض معلومات الاتصال الكاملة للمستخدم
- عرض جميع طرق تسجيل الدخول المرتبطة
- عرض حالة الحساب (أساسي أو مرتبط)
- التحقق من سلامة الحساب
- عرض درجة ثقة الحساب
- أزرار إدارة إضافية للتحقق والمراجعة

## كيف يعمل النظام

### سيناريو 1: تسجيل دخول بطرق مختلفة لنفس المستخدم
1. **التسجيل الأول بالبريد الإلكتروني:**
   - المستخدم يسجل بالبريد `user@example.com`
   - النظام ينشئ حساب أساسي جديد
   - يتم ربط طريقة المصادقة `email` بالحساب

2. **تسجيل الدخول بـ Google بنفس البريد:**
   - المستخدم يسجل بـ Google بنفس البريد `user@example.com`
   - النظام يكتشف الحساب الموجود بالبريد الإلكتروني
   - يتم ربط طريقة المصادقة `google` بالحساب الأساسي
   - المستخدم يفتح نفس الحساب

3. **تسجيل الدخول برقم الهاتف:**
   - المستخدم يربط رقم الهاتف بحسابه
   - النظام يربط طريقة المصادقة `phone` بالحساب الأساسي
   - يمكن للمستخدم الآن الدخول بأي من الطرق الثلاث

### سيناريو 2: منع التسجيل الوهمي
1. **المحاولة بالبريد المشبوه:**
   - المستخدم يحاول التسجيل ببريد من مجال مشبوه
   - النظام يكتشف المجال المشبوه
   - يتم رفض التسجيل وتسجيل المحاولة

2. **التحقق من الأنماط المشبوهة:**
   - النظام يتحقق من الأسماء المشبوهة
   - يتحقق من الأرقام المتكررة
   - يتحقق من القيود الزمنية

3. **إدارة القائمة السوداء:**
   - يمكن للمسؤولين إضافة بريد إلكتروني أو رقم هاتف للقائمة السوداء
   - يتم منع أي محاولة تسجيل من هذه البيانات

## هيكل قاعدة البيانات

### مجموعة `account_linking`
```typescript
{
  primaryUid: string,           // المعرف الأساسي للحساب الموحد
  providers: string[],          // قائمة المزودين ['email', 'google', 'phone']
  providerIds: string[],        // قائمة معرفات المزودين
  email: string,                // البريد الإلكتروني الموحد
  phoneNumber: string,         // رقم الهاتف الموحد
  providerDetails: {            // تفاصيل المزودين
    email: { ... },
    google: { ... },
    facebook: { ... },
    phone: { ... }
  },
  createdAt: Timestamp,
  updatedAt: Timestamp
}
```

### مجموعة `blacklist`
```typescript
{
  email: string,                // البريد الإلكتروني المحظور
  phoneNumber: string,         // رقم الهاتف المحظور
  reason: string,              // سبب الحظر
  timestamp: Timestamp
}
```

### مجموعة `suspicious_accounts`
```typescript
{
  email: string,
  phoneNumber: string,
  name: string,
  issues: AccountIssue[],      // المشاكل المكتشفة
  trustScore: number,          // درجة الثقة (0-100)
  timestamp: Timestamp,
  requiresManualReview: boolean
}
```

## الاستخدام

### في الكود العميل (Flutter)

```dart
// التحقق من صحة الحساب قبل التسجيل
final validation = await AntiFakeAccountService.validateAccount(
  email: 'user@example.com',
  phoneNumber: '+1234567890',
  name: 'John Doe',
);

if (!validation.isValid) {
  // التعامل مع الحساب المشبوه
  return;
}

// معالجة تسجيل الدخول وربط الحسابات
await AccountLinkingService.handleSignInAndLinkAccounts(
  email: 'user@example.com',
  provider: 'google',
  providerDetails: {
    'displayName': 'John Doe',
    'photoURL': 'https://...',
    'providerId': 'google-id',
  },
);

// الحصول على معلومات الاتصال الكاملة
final contactInfo = await AccountLinkingService.getAllContactInfo(uid);
```

### في Cloud Functions

```typescript
// التحقق من الحسابات الموحدة
const result = await checkAndLinkAccounts({
  email: 'user@example.com',
  phoneNumber: '+1234567890',
  providerId: 'google-id',
  providerType: 'google',
});

// التحقق من الحسابات الوهمية
const fakeCheck = await checkFakeAccount({
  email: 'user@example.com',
  phoneNumber: '+1234567890',
});
```

## الأمان والحماية

### التدابير الأمنية:
1. **التحقق من صحة البيانات:** التحقق من صيغة البريد الإلكتروني ورقم الهاتف
2. **الكشف عن الأنماط المشبوهة:** اكتشاف الأسماء والأرقام المشبوهة
3. **القيود الزمنية:** منع إنشاء حسابات متعددة في فترة قصيرة
4. **التحقق من الجهاز:** منع إنشاء حسابات كثيرة من نفس الجهاز
5. **القائمة السوداء:** منع البريد الإلكتروني ورقم الهاتف المحظورين
6. **نظام درجة الثقة:** تقييم موثوقية الحساب بناءً على عوامل متعددة

### إدارة المخاطر:
- تسجيل جميع المحاولات المشبوهة
- مراجعة يدوية للحسابات المشبوهة
- إمكانية إضافة وإزالة من القائمة السوداء
- مراقبة الأنشطة غير الطبيعية

## المزايا

1. **تجربة مستخدم محسنة:** المستخدمون يمكنهم الدخول بأي طريقة يفضلون
2. **منع الحسابات المكررة:** التأكد من عدم إنشاء حسابات متعددة لنفس المستخدم
3. **أمان محسّن:** منع التسجيل الوهمي والأنشطة المشبوهة
4. **إدارة سهلة:** لوحة تحكم محسّنة لعرض معلومات المستخدمين
5. **قابلية التوسع:** النظام مصمم للعمل مع طرق تسجيل دخول إضافية
6. **أداء عالٍ:** استخدام Cloud Functions للعمليات المعقدة

## الصيانة والتطوير

### إضافة طرق تسجيل دخول جديدة:
1. تحديث `AccountLinkingService` لدعم المزود الجديد
2. تحديث `AuthService` لمعالجة طريقة التسجيل الجديدة
3. تحديث نموذج `UserModel` إذا لزم الأمر
4. تحديث لوحة التحكم لعرض المعلومات الجديدة

### تعديل خوارزمية درجة الثقة:
1. تحديث `AntiFakeAccountService`
2. تعديل العوامل المؤثرة في `_calculateTrustScore`
3. إضافة قواعد تحقق جديدة حسب الحاجة

### تحديث القائمة السوداء:
1. يمكن استخدام `addToBlacklist` و `removeFromBlacklist`
2. أو التحديث المباشر في Firestore

## الملاحظات

- النظام متوافق مع Firebase Auth
- يتطلب Firebase Firestore للحفظ
- يتطلب Firebase Cloud Functions للعمليات المعقدة
- يجب نشر Cloud Functions بعد التعديلات
- يُنصح بمراقبة السجلات بشكل دوري

## الدعم والتوثيق

للدعم الفني أو الاستفسارات، يرجى مراجعة:
- التوثيق التقني في الكود
- التعليقات في الملفات
- سجلات الأخطاء في Firestore

---

**تم تطوير النظام لضمان تجربة مستخدم آمنة ومريحة مع الحفاظ على أعلى معايير الأمان.**