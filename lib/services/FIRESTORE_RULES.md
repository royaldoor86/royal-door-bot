# Firestore Security Rules for Game Invites

هذا الدليل يشرح قواعد Firestore Security Rules للدعوات وطلبات الصداقة والمستخدمين.

## المتطلبات المطبقة

### 1. المستخدم يستطيع قراءة وتعديل بياناته في users فقط

```javascript
match /users/{userId} {
  // القراءة: المالك أو الأدمن فقط
  allow read: if isOwner(userId) || isAdmin();
  
  // التحديث: المالك أو الأدمن فقط
  allow update: if isAdmin() || isOwner(userId);
}
```

**الميزات:**
- ✅ المستخدم يقرأ بياناته فقط
- ✅ المستخدم يعدل بياناته فقط
- ✅ الأدمن له صلاحيات كاملة

### 2. المستخدم يستطيع قراءة طلبات الصداقة التي أرسلها أو استقبلها

```javascript
match /friendRequests/{requestId} {
  allow read: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
}
```

**الميزات:**
- ✅ قراءة الطلبات المرسلة (senderId == uid)
- ✅ قراءة الطلبات المستلمة (receiverId == uid)
- ✅ لا يمكن قراءة طلبات الآخرين

### 3. المستخدم يستطيع إنشاء دعوة إذا كان senderId يساوي uid الحالي

```javascript
match /gameInvites/{inviteId} {
  allow create: if isSignedIn() &&
      request.resource.data.get('senderId', '') == request.auth.uid &&
      request.resource.data.get('status', '') == 'pending' &&
      request.resource.data.get('createdAt', '') == request.time &&
      request.resource.data.get('expiresAt', '') > request.time;
}
```

**الميزات:**
- ✅ فقط المرسل يمكنه إنشاء الدعوة
- ✅ التحقق من الحالة المبدئية (pending)
- ✅ التحقق من وقت الإنشاء (server timestamp)
- ✅ التحقق من صلاحية الدعوة (expiresAt > now)

### 4. المستقبل يستطيع قراءة دعوته إذا كان receiverId يساوي uid الحالي

```javascript
match /gameInvites/{inviteId} {
  allow read: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
}
```

**الميزات:**
- ✅ المرسل يقرأ دعوته
- ✅ المستقبل يقرأ دعوته
- ✅ لا يمكن قراءة دعوات الآخرين

### 5. المستقبل يستطيع قبول أو رفض دعوته فقط

```javascript
allow update: if isSignedIn() &&
    // المستقبل يمكن قبول/رفض الدعوة الموجهة إليه
    (resource.data.get('receiverId', '') == request.auth.uid &&
     resource.data.get('receiverId', '') == request.auth.uid &&
     resource.data.get('status', '') == 'pending' &&
     request.resource.data.get('status', '') in ['accepted', 'rejected']) &&
    // ... حماية إضافية
```

**الميزات:**
- ✅ المستقبل فقط يمكنه قبول/رفض
- ✅ الدعوة يجب أن تكون pending
- ✅ الحالة المسموحة: accepted أو rejected فقط

### 6. لا يستطيع المستخدم تغيير senderId أو receiverId أو roomName بعد إنشاء الدعوة

```javascript
allow update: if isSignedIn() &&
    // ... شروط أخرى
    request.resource.data.get('senderId', '') == resource.data.get('senderId', '') &&
    request.resource.data.get('receiverId', '') == resource.data.get('receiverId', '') &&
    request.resource.data.get('roomName', '') == resource.data.get('roomName', '');
```

**الميزات:**
- ✅ senderId ثابت
- ✅ receiverId ثابت
- ✅ roomName ثابت
- ✅ منع التلاعب بالبيانات

### 7. لا يستطيع المستخدم قبول دعوة ليست موجهة إليه

```javascript
allow update: if isSignedIn() &&
    // المستقبل يمكن قبول/رفض الدعوة الموجهة إليه
    (resource.data.get('receiverId', '') == request.auth.uid &&
     resource.data.get('receiverId', '') == request.auth.uid &&
     resource.data.get('status', '') == 'pending' &&
     request.resource.data.get('status', '') in ['accepted', 'rejected']);
```

**الميزات:**
- ✅ التحقق المزدوج من receiverId
- ✅ قبول/رفض فقط من المستقبل
- ✅ منع قبول دعوات الآخرين

### 8. تمنع الدعوات المنتهية بعد expiresAt

```javascript
// عند الإنشاء
allow create: if isSignedIn() &&
    request.resource.data.get('expiresAt', '') > request.time;

// عند التحديث (القبول)
allow update: if isSignedIn() &&
    // منع قبول دعوة منتهية
    (resource.data.get('expiresAt', request.time) > request.time ||
     request.resource.data.get('status', '') != 'accepted');
```

**الميزات:**
- ✅ expiresAt يجب أن يكون في المستقبل عند الإنشاء
- ✅ منع قبول الدعوات المنتهية
- ✅ الحماية من التلاعب بالوقت

## القواعد الكاملة

### طلبات الصداقة

```javascript
match /friendRequests/{requestId} {
  // القراءة: المرسل والمستقبل فقط
  allow read: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
  
  // الإنشاء: المرسل فقط
  allow create: if isSignedIn() &&
      request.resource.data.get('senderId', '') == request.auth.uid;
  
  // التحديث: المرسل والمستقبل
  allow update: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
  
  // الحذف: المرسل والمستقبل
  allow delete: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
}
```

### دعوات اللعب

```javascript
match /gameInvites/{inviteId} {
  // القراءة: المرسل والمستقبل فقط
  allow read: if isSignedIn() &&
      (resource.data.get('senderId', '') == request.auth.uid ||
       resource.data.get('receiverId', '') == request.auth.uid);
  
  // الإنشاء: المرسل فقط
  allow create: if isSignedIn() &&
      request.resource.data.get('senderId', '') == request.auth.uid &&
      request.resource.data.get('status', '') == 'pending' &&
      request.resource.data.get('createdAt', '') == request.time &&
      request.resource.data.get('expiresAt', '') > request.time;
  
  // التحديث: المرسل (إلغاء) أو المستقبل (قبول/رفض)
  allow update: if isSignedIn() &&
      ((resource.data.get('senderId', '') == request.auth.uid &&
        request.resource.data.get('status', '') == 'cancelled') ||
       (resource.data.get('receiverId', '') == request.auth.uid &&
        resource.data.get('receiverId', '') == request.auth.uid &&
        resource.data.get('status', '') == 'pending' &&
        request.resource.data.get('status', '') in ['accepted', 'rejected'])) &&
      request.resource.data.get('senderId', '') == resource.data.get('senderId', '') &&
      request.resource.data.get('receiverId', '') == resource.data.get('receiverId', '') &&
      request.resource.data.get('roomName', '') == resource.data.get('roomName', '') &&
      (resource.data.get('expiresAt', request.time) > request.time ||
       request.resource.data.get('status', '') != 'accepted');
  
  // الحذف: المرسل فقط
  allow delete: if isSignedIn() &&
      resource.data.get('senderId', '') == request.auth.uid;
}
```

### جلسات الألعاب

```javascript
match /gameSessions/{sessionId} {
  // القراءة: صاحب الجلسة فقط
  allow read: if isSignedIn() &&
      resource.data.get('userId', '') == request.auth.uid;
  
  // الإنشاء: المستخدم فقط
  allow create: if isSignedIn() &&
      request.resource.data.get('userId', '') == request.auth.uid &&
      request.resource.data.get('status', '') == 'active' &&
      request.resource.data.get('startedAt', '') == request.time;
  
  // التحديث: صاحب الجلسة فقط
  allow update: if isSignedIn() &&
      resource.data.get('userId', '') == request.auth.uid &&
      request.resource.data.get('userId', '') == request.auth.uid;
  
  // الحذف: صاحب الجلسة أو الأدمن
  allow delete: if isSignedIn() &&
      (resource.data.get('userId', '') == request.auth.uid || isAdmin());
}
```

## اختبار القواعد

### اختبار إنشاء دعوة

```javascript
// ✅ صحيح: المستخدم ينشئ دعوة لنفسه
create(gameInvites/newInvite, {
  senderId: request.auth.uid,
  receiverId: 'other_user_id',
  status: 'pending',
  createdAt: request.time,
  expiresAt: request.time + 600000
})

// ❌ خطأ: المستخدم يحاول إنشاء دعوة باسم آخر
create(gameInvites/newInvite, {
  senderId: 'other_user_id', // غير مسموح
  receiverId: 'another_user_id',
  status: 'pending'
})
```

### اختبار قبول دعوة

```javascript
// ✅ صحيح: المستقبل يقبل الدعوة
update(gameInvites/existingInvite, {
  status: 'accepted'
})
// where receiverId == request.auth.uid

// ❌ خطأ: شخص آخر يحاول قبول الدعوة
update(gameInvites/existingInvite, {
  status: 'accepted'
})
// where receiverId != request.auth.uid
```

### اختبار تغيير الحقول المحمية

```javascript
// ❌ خطأ: محاولة تغيير senderId
update(gameInvites/existingInvite, {
  senderId: 'new_sender_id' // غير مسموح
})

// ❌ خطأ: محاولة تغيير roomName
update(gameInvites/existingInvite, {
  roomName: 'new_room_name' // غير مسموح
})
```

### اختبار الدعوات المنتهية

```javascript
// ❌ خطأ: قبول دعوة منتهية
update(gameInvites/expiredInvite, {
  status: 'accepted'
})
// where expiresAt < request.time
```

## نشر القواعد

```bash
firebase deploy --only firestore:rules
```

## التحقق من القواعد

```bash
firebase firestore:rules test
```

## الملاحظات الأمنية

1. **التوقيتات:** استخدام `request.time` لضمان الوقت الصحيح
2. **التوافق:** التحقق المزدوج من الحقول المهمة
3. **الحماية:** منع تغيير الحقول الحساسة
4. **الصلاحية:** التحقق من صلاحية الدعوات قبل القبول
5. **المصادقة:** جميع العمليات تتطلب تسجيل الدخول
