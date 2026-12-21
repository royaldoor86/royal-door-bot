import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../models/user_model.dart';
import '../../../services/firestore_service.dart';
import '../../../utils/social_text_parser.dart';
import '../../profile/user_details_view_page.dart';
import '../hashtag_feed_page.dart';

export '../../../utils/social_text_parser.dart'
    show extractHashtags, extractMentions, kMentionTokenPattern;

/// فتح صفحة نتائج الهاشتاق
void openHashtagFeed(BuildContext context, String tag) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => HashtagFeedPage(tag: tag)),
  );
}

/// فتح بروفايل المستخدم المُشار إليه — يحل الرمز عبر Cloud Function
Future<void> openMentionProfile(BuildContext context, String token) async {
  // مؤشر تحميل بسيط أثناء حل الرمز
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('جاري فتح @$token...'),
    duration: const Duration(seconds: 2),
    backgroundColor: Colors.black87,
  ));
  try {
    // حل الرمز إلى uid عبر الدالة (royalId أو الاسم)
    String? uid;
    String name = token;
    String pic = '';
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('resolveSocialMentions')
        .call({'tokens': [token]});
    final data = result.data;
    if (data is Map && data['resolved'] is Map) {
      final info = (data['resolved'] as Map)[token];
      if (info is Map && info['uid'] != null) {
        uid = info['uid'].toString();
        name = info['name']?.toString() ?? token;
        pic = info['profilePic']?.toString() ?? '';
      }
    }

    if (!context.mounted) return;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('المستخدم غير موجود 👤'),
          backgroundColor: Colors.black54));
      return;
    }
    // جلب الملف العام الكامل عبر الدالة المعتمدة
    final fs = FirestoreService();
    final user = await fs.getPublicUserProfile(uid);
    if (user != null && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => UserDetailsViewPage(user: user)),
      );
    } else if (context.mounted) {
      // احتياطي: ملف مبني من البيانات الأساسية
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserDetailsViewPage(
            user: UserModel(
              uid: uid!,
              royalId: token,
              name: name,
              email: '',
              profilePic: pic,
            ),
          ),
        ),
      );
    }
  } catch (e) {
    debugPrint('openMentionProfile error: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تعذر فتح الملف — حاول مرة أخرى'),
          backgroundColor: Colors.black54));
    }
  }
}

/// ويدجت نص غني يدعم @الإشارات و #الهاشتاقات بألوان مميزة وضغطة واحدة
class MentionTagText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final Color mentionColor;
  final Color tagColor;
  final void Function(String token)? onMentionTap;
  final void Function(String tag)? onTagTap;

  const MentionTagText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.mentionColor = const Color(0xFFFF5C8A),
    this.tagColor = const Color(0xFF4FC3F7),
    this.onMentionTap,
    this.onTagTap,
  });

  @override
  State<MentionTagText> createState() => _MentionTagTextState();
}

class _MentionTagTextState extends State<MentionTagText> {
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant MentionTagText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.style != widget.style ||
        oldWidget.mentionColor != widget.mentionColor ||
        oldWidget.tagColor != widget.tagColor) {
      _rebuildSpans();
    }
  }

  void _rebuildSpans() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    _spans = _buildSpans();
  }

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _onMention(String token) {
    if (widget.onMentionTap != null) {
      widget.onMentionTap!(token);
    } else {
      openMentionProfile(context, token);
    }
  }

  void _onTag(String tag) {
    if (widget.onTagTap != null) {
      widget.onTagTap!(tag);
    } else {
      openHashtagFeed(context, tag);
    }
  }

  List<InlineSpan> _buildSpans() {
    final spans = <InlineSpan>[];
    final text = widget.text;
    var lastEnd = 0;

    for (final m in kMentionTokenPattern.allMatches(text)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, m.start)));
      }
      final isTag = m.group(1) == '#';
      final raw = m.group(2)!;
      final cleaned = raw.replaceAll(RegExp(r'[.,!?:;،؛]+$'), '');
      final trailing = raw.substring(cleaned.length);
      final token = isTag ? cleaned.toLowerCase() : cleaned;
      // عرض أسماء الإشارات بمسافات بدل _ (الشرطة السفلية ترميز تقني فقط)
      final displayToken = isTag ? token : token.replaceAll('_', ' ');

      final recognizer = TapGestureRecognizer()
        ..onTap = () => isTag ? _onTag(token) : _onMention(token);
      _recognizers.add(recognizer);

      spans.add(TextSpan(
        text: '${isTag ? '#' : '@'}$displayToken',
        style: TextStyle(
          color: isTag ? widget.tagColor : widget.mentionColor,
          fontWeight: FontWeight.bold,
          decoration: TextDecoration.underline,
          decorationColor:
              (isTag ? widget.tagColor : widget.mentionColor).withValues(alpha: 0.5),
        ),
        recognizer: recognizer,
      ));
      if (trailing.isNotEmpty) {
        spans.add(TextSpan(text: trailing));
      }
      lastEnd = m.end;
    }
    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: widget.style ?? const TextStyle(color: Colors.white, fontSize: 14),
        children: _spans,
      ),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }
}
