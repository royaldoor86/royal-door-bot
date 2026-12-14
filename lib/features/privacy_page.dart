import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_theme.dart';

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundBlack,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'سياسة الخصوصية',
            style: TextStyle(color: Colors.white, fontSize: 18),
          ),
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: AppTheme.background(
          child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: AppTheme.glassContainer(
                    padding: const EdgeInsets.all(20),
                    opacity: 0.05,
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Text(
                            'سياسة الخصوصية',
                            style: TextStyle(
                              color: AppTheme.royalGold,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SizedBox(height: 14),
                        Text(
                          'نحن في تطبيق Royal Door نلتزم بحماية خصوصيتك واتباع سياسات Google Play المتعلقة بالبيانات.',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• البيانات التي نجمعها:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '''- معلومات الحساب وتسجيل الدخول: الاسم، البريد الإلكتروني، صورة الملف الشخصي، رقم الهاتف، ومعرّفات مزودي تسجيل الدخول.
- محتوى المستخدم: الرسائل، الصور، الفيديو، الصوت، المنشورات، القصص، وبيانات الغرف التي تنشئها.
- بيانات الجهاز والتشخيص: نوع الجهاز، نظام التشغيل، اللغة، إصدار التطبيق، ومعرّفات الجلسة والأخطاء.
- بيانات الاستخدام: التفاعل مع الغرف والألعاب والميزات والإشعارات والإعلانات.
- بيانات الإعلانات: معرّف الإعلانات وبيانات التفاعل مع إعلانات Google AdMob وفق إعدادات الموافقة والجهاز.
- بيانات الدعم والأمان: البلاغات، الحظر، سجلات النشاط، وبيانات منع الاحتيال.''',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• كيف نستخدم البيانات:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '''- تشغيل الحساب، الدردشة، الغرف الصوتية ومكالمات الصوت والفيديو.
- المصادقة وتسجيل الدخول عبر البريد والهاتف وGoogle وFacebook وApple.
- تخزين ومزامنة المحتوى والملفات والإشعارات.
- تشخيص الأعطال وتحسين الأداء والأمان.
- عرض الإعلانات وقياس أدائها وفق خيارات الموافقة المتاحة.
- استقبال البلاغات وتطبيق الحظر ومكافحة الإساءة والاحتيال.''',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• الطرف الثالث:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '''نستخدم مزودي الخدمات التاليين:
- Firebase: المصادقة، Firestore، Storage، قاعدة البيانات، الإشعارات، App Check، والوظائف السحابية.
- Agora: تشغيل الصوت والفيديو في الغرف والمكالمات، وقد يعالج معرّفات الغرفة والمستخدم وحالة الاتصال.
- Google Sign-In وFacebook Login وApple Sign-In: تسجيل الدخول عند اختيارك لها.
- Google AdMob: عرض الإعلانات وقياسها ومعالجة معرّف الإعلانات وفق إعدادات Google.
- WebView ومزودو المحتوى الخارجي: تشغيل بعض الألعاب أو عرض محتوى وروابط يختارها المستخدم.

قد تعالج هذه الجهات البيانات على خوادم خارج بلدك وفق سياساتها وشروطها. لا نبيع بياناتك الشخصية.''',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• الأذونات:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '''- الكاميرا والميكروفون: لتشغيل المكالمات الصوتية والفيديو داخل التطبيق.
- الصور والفيديو: لتحميل وعرض المحتوى داخل الحساب.
- الإشعارات: لتلقي التنبيهات والعروض.
- الإنترنت: لتشغيل التطبيق والتواصل مع الخادم.
- البلوتوث: لتحسين تجربة الصوت مع الأجهزة الخارجية عندما تدعم الميزة.''',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• حقوقك:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '''- الوصول إلى بياناتك أو تصحيحها.
- حذف الحساب والبيانات من إعدادات التطبيق، مع الاحتفاظ المحدود بما يلزم قانونيًا.
- إيقاف الإشعارات والصلاحيات من إعدادات الجهاز.
- التحكم في الإعلانات المخصصة من إعدادات Google أو شاشة الموافقة عند توفرها.
- التواصل معنا عبر support@royaldoor.live لطلبات الخصوصية.''',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• الأطفال:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'التطبيق غير موجه للأطفال دون سن 13 عامًا. إذا كنت ولي أمر وتعتقد أن بيانات طفلٍ ما تم جمعها دون موافقتك، تواصل معنا لحذف تلك البيانات.',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• التحديثات:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'نحتفظ بالبيانات ما دام الحساب فعالًا أو حسب الحاجة لتقديم الخدمة والأمان والالتزامات القانونية. قد تتغير هذه السياسة، وسنحدّث تاريخها عند التغيير.',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '• التواصل:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6),
                        _ContactEmail(),
                        SizedBox(height: 20),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'آخر تحديث: 21 أغسطس 2026',
                            style: TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ContactEmail extends StatelessWidget {
  const _ContactEmail();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final Uri websiteUri = Uri.parse(
          'https://royaldoor86-e6489.web.app/privacy-policy.html');
        if (await canLaunchUrl(websiteUri)) {
          await launchUrl(websiteUri, mode: LaunchMode.externalApplication);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.royalGold.withValues(alpha: 0.3),
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.language,
              color: AppTheme.royalGold,
              size: 18,
            ),
            SizedBox(width: 8),
            Text(
              'www.royaldoor.live',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: AppTheme.royalGold,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
