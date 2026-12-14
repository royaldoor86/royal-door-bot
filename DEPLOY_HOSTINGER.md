# دليل نشر Flutter Web على Hostinger

## الطريقة البسيطة (Manual Upload)

### الخطوة 1: بناء التطبيق
```powershell
flutter clean
flutter pub get
flutter build web --release
```

### الخطوة 2: رفع الملفات إلى Hostinger

1. **الدخول إلى لوحة تحكم Hostinger (hPanel)**
2. **اختر Websites → File Manager**
3. **انتقل إلى المجلد العام:**
   - عادة `public_html` للنطاق الرئيسي
   - أو مجلد النطاق الفرعي مثل `public_html/subdomain`

4. **حذف الملفات القديمة** (إذا وجدت)

5. **رفع الملفات الجديدة:**
   - افتح مجلد `build/web` في مشروعك المحلي
   - قم برفع جميع الملفات إلى المجلد المحدد في Hostinger
   - تأكد من رفع الملفات التالية:
     - `index.html`
     - `main.dart.js`
     - `assets/` (المجلد بالكامل)
     - `flutter_service_worker.js`
     - `version.json`
     - `favicon.png`
     - أي ملفات `.js` أو `.css` أخرى

### الخطوة 3: التحقق من النشر

1. افتح موقعك في المتصفح
2. تحقق من عمل جميع الميزات
3. افتح Console (F12) للتحقق من الأخطاء

## الطريقة المتقدمة (Node.js Web App)

### المتطلبات:
- Hostinger Business Web Hosting أو أعلى
- مشروع GitHub

### الخطوات:

1. **إعداد Node.js App في hPanel:**
   - Websites → Add Website
   - اختر Node.js web app
   - Connect with GitHub

2. **إعداد Build Settings:**
   ```
   Framework: Other
   Node Version: 20.x
   Build Command: flutter build web --release
   Output Directory: build/web
   Entry File: index.html
   ```

3. **إضافة ملف package.json في الجذر:**
   ```json
   {
     "name": "royaldoor-web",
     "version": "1.0.0",
     "scripts": {
       "build": "flutter build web --release"
     }
   }
   ```

4. **Deploy من GitHub**
   - Hostinger سيقوم ببناء المشروع تلقائياً
   - سيتم نشر الملفات إلى الدليل المحدد

## استخدام السكريبت التلقائي

### إعداد السكريبت:

1. افتح `deploy_hostinger.ps1`
2. عدل الإعدادات التالية:
   ```powershell
   $hostingerHost = "your-hostinger-host.com"
   $hostingerUser = "your-username"
   $hostingerPassword = "your-password"
   $hostingerPath = "/public_html"
   ```

### تشغيل السكريبت:
```powershell
.\deploy_hostinger.ps1
```

## ملاحظات مهمة

### مشاكل شائعة وحلولها:

1. **صفحة بيضاء:**
   - تأكد من رفع جميع الملفات
   - تحقق من Console للأخطاء
   - تأكد من تفعيل Node.js App في cPanel

2. **مسارات الموارد:**
   - Flutter Web يستخدم مسارات نسبية
   - تأكد من أن `base href` في `index.html` صحيح

3. **Firebase Configuration:**
   - تأكد من إضافة نطاق Hostinger في Firebase Console
   - Firebase → Project Settings → Auth → Authorized domains

4. **FCM Notifications:**
   - قد تحتاج إلى إضافة VAPID key للإشعارات
   - Firebase → Project Settings → Cloud Messaging

### الأمان:

- استخدم دائماً HTTPS
- قم بتأمين Firebase keys
- استخدم Environment Variables للبيانات الحساسة

## الصيانة والتحديثات

### تحديث التطبيق:
1. قم بتغييرات الكود
2. شغل `flutter build web --release`
3. ارفع الملفات الجديدة إلى Hostinger
4. امسح cache المتصفح

### مراقبة الأداء:
- استخدم Google Analytics
- راقب Console logs
- تحقق من Firebase Analytics

## الدعم

إذا واجهت مشاكل:
1. تحقق من Hostinger Documentation
2. راجع Flutter Web Deployment Guide
3. تحقق من Firebase Console logs
