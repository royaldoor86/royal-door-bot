# تقرير أمان Firestore Rules - انتقالات الدعوات
# Firestore Rules Security Report - Invite Transitions

## التاريخ
- التاريخ: 2025
- الملف: firestore.rules
- المجموعة: gameInvites

---

## الإصلاحات المنفذة

### 1. منع انتقال pending -> joining إذا كان expiresAt منتهيًا ✅
**القاعدة:**
```javascript
// المستقبل يمكن قبول الدعوة: pending -> joining
// - يجب أن يكون المستقبل
// - يجب أن تكون الدعوة غير منتهية
(resource.data.get('receiverId', '') == request.auth.uid &&
 resource.data.get('status', '') == 'pending' &&
 request.resource.data.get('status', '') == 'joining' &&
 resource.data.get('expiresAt', request.time) > request.time)
```

**التحقق:**
- ✅ التحقق من `expiresAt > request.time`
- ✅ فقط إذا كانت الدعوة غير منتهية يمكن الانتقال إلى joining

### 2. اشتراط receiverId == request.auth.uid لجميع الانتقالات ✅

**الانتقالات المحمية:**
1. **pending -> joining**: `resource.data.get('receiverId', '') == request.auth.uid`
2. **pending -> rejected**: `resource.data.get('receiverId', '') == request.auth.uid`
3. **joining -> joined**: `resource.data.get('receiverId', '') == request.auth.uid`
4. **joining -> failed**: `resource.data.get('receiverId', '') == request.auth.uid`
5. **failed -> pending**: `resource.data.get('receiverId', '') == request.auth.uid`

**التحقق:**
- ✅ جميع الانتقالات التي تتضمن المستقبل تتطلب receiverId == uid
- ✅ فقط المستقبل يمكنه قبول/رفض/إعادة المحاولة

### 3. منع تعديل الحقول المحمية خارج الانتقالات المحددة ✅

**الحقول المحمية:**
```javascript
request.resource.data.get('senderId', '') == resource.data.get('senderId', '') &&
request.resource.data.get('receiverId', '') == resource.data.get('receiverId', '') &&
request.resource.data.get('roomName', '') == resource.data.get('roomName', '') &&
request.resource.data.get('playerCount', '') == resource.data.get('playerCount', '') &&
request.resource.data.get('entryPoints', '') == resource.data.get('entryPoints', '') &&
request.resource.data.get('senderName', '') == resource.data.get('senderName', '') &&
request.resource.data.get('senderPhoto', '') == resource.data.get('senderPhoto', '') &&
request.resource.data.get('gameType', '') == resource.data.get('gameType', '') &&
request.resource.data.get('createdAt', '') == resource.data.get('createdAt', '') &&
request.resource.data.get('expiresAt', '') == resource.data.get('expiresAt', '')
```

**التحقق:**
- ✅ جميع الحقول المحمية لا يمكن تغييرها
- ✅ فقط status يمكن تغييره حسب الانتقالات المحددة

### 4. الانتقالات المسموحة فقط ✅

**الانتقالات المسموحة:**
1. **pending -> cancelled**: المرسل فقط
2. **pending -> joining**: المستقبل فقط (إذا لم تنته صلاحيتها)
3. **pending -> rejected**: المستقبل فقط
4. **joining -> joined**: المستقبل فقط
5. **joining -> failed**: المستقبل فقط
6. **failed -> pending**: المستقبل فقط

**الانتقالات الممنوعة:**
- ❌ pending -> accepted (لا يوجد حالة accepted)
- ❌ pending -> joined (يجب المرور بـ joining)
- ❌ joining -> pending (لا يمكن الرجوع)
- ❌ joined -> أي شيء (حالة نهائية)
- ❌ rejected -> أي شيء (حالة نهائية)
- ❌ expired -> أي شيء (حالة نهائية)
- ❌ cancelled -> أي شيء (حالة نهائية)

---

## سيناريوهات الأمان

### سيناريو 1: محاولة قبول دعوة منتهية ❌
**المحاولة:**
```javascript
update(gameInvites/expiredInvite, {
  status: 'joining'
})
```

**النتيجة:** ❌ مرفوض
**السبب:** `expiresAt > request.time` فشل

### سيناريو 2: محاولة قبول دعوة بواسطة مستخدم غير المستقبل ❌
**المحاولة:**
```javascript
update(gameInvites/invite1, {
  status: 'joining'
})
// عندما request.auth.uid != receiverId
```

**النتيجة:** ❌ مرفوض
**السبب:** `receiverId == request.auth.uid` فشل

### سيناريو 3: محاولة تغيير roomName ❌
**المحاولة:**
```javascript
update(gameInvites/invite1, {
  status: 'joining',
  roomName: 'hacked_room'
})
```

**النتيجة:** ❌ مرفوض
**السبب:** `roomName` حقل محمي

### سيناريو 4: محاولة انتقال مباشر pending -> joined ❌
**المحاولة:**
```javascript
update(gameInvites/invite1, {
  status: 'joined'
})
```

**النتيجة:** ❌ مرفوض
**السبب:** لا يوجد انتقال pending -> joined في القواعد

### سيناريو 5: محاولة إعادة المحاولة بواسطة المرسل ❌
**المحاولة:**
```javascript
update(gameInvites/invite1, {
  status: 'pending'
})
// عندما request.auth.uid == senderId
```

**النتيجة:** ❌ مرفوض
**السبب:** انتقال failed -> pending يتطلب receiverId == uid

### سيناريو 6: قبول دعوة صحيحة ✅
**المحاولة:**
```javascript
update(gameInvites/invite1, {
  status: 'joining'
})
// عندما:
// - request.auth.uid == receiverId
// - status == 'pending'
// - expiresAt > request.time
```

**النتيجة:** ✅ مقبول
**السبب:** جميع الشروط محققة

---

## الملخص

### الأمان المحقق ✅
1. ✅ منع قبول الدعوات المنتهية
2. ✅ منع تعديل الحقول المحمية
3. ✅ منع الانتقالات غير المصرح بها
4. ✅ التحقق من هوية المستقبل في جميع الانتقالات
5. ✅ منع إعادة المحاولة بواسطة المرسل

### التوصية
القواعد آمنة وجاهزة للنشر بعد تسجيل الدخول:
```bash
firebase login
firebase deploy --only firestore:rules
```
