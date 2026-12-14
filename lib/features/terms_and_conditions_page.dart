import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:ui' as ui;
import '../theme/design_tokens.dart';
import '../theme/reusable_widgets.dart';
import '../theme/app_theme.dart';

/// صفحة الشروط والأحكام - تم تحديثها لتتوافق مع نظام التصميم الملكي
class TermsAndConditionsPage extends StatefulWidget {
  const TermsAndConditionsPage({super.key});

  @override
  State<TermsAndConditionsPage> createState() => _TermsAndConditionsPageState();
}

class _TermsAndConditionsPageState extends State<TermsAndConditionsPage> {
  final bool _isLoading = false;
  bool _agreedToTerms = false;
  bool _agreedToPrivacy = false;

  final String _termsContent = '''
1. شروط الاستخدام العامة
يلتزم المستخدم باستخدام التطبيق وفقاً للقوانين والأنظمة المعمول بها.

2. سياسة المحتوى
يُحظر نشر أي محتوى جنسي أو استغلالي أو عنيف أو يحرض على الكراهية أو يخالف القانون أو حقوق الملكية الفكرية أو يعرّض الأطفال للخطر.

3. المحتوى الذي ينشئه المستخدمون
يمكن للمستخدمين إرسال رسائل وصور وفيديو وصوت ومنشورات. تتوفر أدوات الإبلاغ والحظر، وتراجع الإدارة البلاغات وتتخذ إجراءات الإزالة أو التقييد عند الحاجة. يمنع التحايل على الحظر أو إعادة نشر المحتوى المحذوف.

4. البلاغات والسلامة
يجب استخدام البلاغات بصدق. يمكن للمستخدم الإبلاغ عن الحساب أو الغرفة أو المنشور أو الرسالة، ويمكن للإدارة التحذير أو الكتم أو الحظر أو إزالة المحتوى المخالف.

5. المسؤولية
التطبيق غير مسؤول عن أي خسائر ناتجة عن سوء استخدام الحساب.

6. العناصر والعضويات الرقمية
النقاط والنجوم والهدايا والعضويات الملكية عناصر افتراضية داخل التطبيق، ولا تمثل نقوداً ولا يجوز بيعها أو تحويلها خارج القنوات المعتمدة.

7. الخصوصية والأمان
تُستخدم بيانات الحساب لتشغيل الخدمات والحماية وتحسين التجربة. يحق للمستخدم طلب الوصول إلى بياناته أو تصحيحها أو حذف حسابه وفق الإجراءات المتاحة داخل التطبيق.

8. الإيقاف والتعديلات
يجوز للإدارة تقييد أو إيقاف الحساب أو إزالة المحتوى المخالف، كما يجوز تحديث هذه الشروط عند نشر نسخة جديدة منها داخل التطبيق.

آخر تحديث: 21 أغسطس 2026.
''';

  final String _privacyPolicy = '''
نحن نحترم خصوصيتك ونلتزم بحماية بياناتك الشخصية. يتم جمع البيانات فقط لتحسين تجربة المستخدم.
''';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: DesignTokens.backgroundDarkDeep,
        appBar: AppBar(
          title: const HeadingText('شروط وأحكام الاستخدام'),
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
        ),
        body: Stack(
          children: [
            // الخلفية الملكية المتدرجة
            Container(
              decoration: BoxDecoration(
                gradient: AppTheme.createBackgroundGradient(isRoyalMode: true),
              ),
            ),
            
            _isLoading
                ? const Center(
                    child: RoyalLoadingIndicator(message: 'جاري التحميل...'),
                  )
                : SafeArea(
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: AppTheme.getPaddingForScreen(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildSection('الشروط والأحكام', _termsContent),
                                const SizedBox(height: DesignTokens.spacingLg),
                                _buildSection('سياسة الخصوصية', _privacyPolicy),
                                const SizedBox(height: DesignTokens.spacingLg),
                                _buildAgreementCheckboxes(),
                              ],
                            ),
                          ),
                        ),
                        
                        // زر القبول والتابعة
                        Padding(
                          padding: AppTheme.getPaddingForScreen(context),
                          child: AppTheme.gradientButton(
                            text: 'أقبل الشروط والأحكام',
                            onPressed: (_agreedToTerms && _agreedToPrivacy)
                                ? () => _acceptTerms()
                                : null,
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacingMd),
                      ],
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeadingText(
          title,
          fontSize: 18,
          color: DesignTokens.primaryGold,
        ),
        const SizedBox(height: DesignTokens.spacingMd),
        GlassCard(
          padding: const EdgeInsets.all(DesignTokens.spacingMd),
          child: SizedBox(
            width: double.infinity,
            child: BodyText(
              content,
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAgreementCheckboxes() {
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Theme(
            data: ThemeData(unselectedWidgetColor: Colors.white54),
            child: CheckboxListTile(
              title: const BodyText('أوافق على الشروط والأحكام', fontSize: 14),
              value: _agreedToTerms,
              activeColor: DesignTokens.primaryGold,
              checkColor: DesignTokens.neutralBlack,
              contentPadding: const EdgeInsets.symmetric(horizontal: DesignTokens.spacingMd),
              onChanged: (value) {
                setState(() => _agreedToTerms = value ?? false);
              },
            ),
          ),
          const Divider(color: Colors.white10, height: 1),
          Theme(
            data: ThemeData(unselectedWidgetColor: Colors.white54),
            child: CheckboxListTile(
              title: const BodyText('أوافق على سياسة الخصوصية', fontSize: 14),
              value: _agreedToPrivacy,
              activeColor: DesignTokens.primaryGold,
              checkColor: DesignTokens.neutralBlack,
              contentPadding: const EdgeInsets.symmetric(horizontal: DesignTokens.spacingMd),
              onChanged: (value) {
                setState(() => _agreedToPrivacy = value ?? false);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptTerms() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'termsAccepted': true,
        'privacyAccepted': true,
        'termsAcceptedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const BodyText('تم قبول الشروط والأحكام بنجاح', color: Colors.white),
        backgroundColor: DesignTokens.primaryEmerald.withValues(alpha: 0.8),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.borderRadiusMd)),
      ),
    );
    Navigator.pop(context, true);
  }
}
