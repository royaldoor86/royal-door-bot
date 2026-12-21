import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// عنصر واحد في قائمة اقتراحات @ أو #
class SuggestionItem {
  final String type; // 'mention' أو 'hashtag'
  final String id;
  final String title;
  final String subtitle;
  final String token;
  final String? avatarUrl;
  final int? count;

  const SuggestionItem({
    required this.type,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.token,
    this.avatarUrl,
    this.count,
  });
}

/// خدمة جلب اقتراحات @ و # من Cloud Functions
class SocialSuggestionService {
  static final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  /// بحث عن مستخدمين لإكمال @
  static Future<List<SuggestionItem>> searchUsers(String query) async {
    try {
      final result = await _functions
          .httpsCallable('searchMentionUsers')
          .call({'query': query});
      final data = result.data;
      if (data is! Map || data['users'] is! List) return [];
      return (data['users'] as List).map((u) {
        final map = Map<String, dynamic>.from(u as Map);
        final rawName = map['name']?.toString().trim() ?? '';
        final name = rawName.isNotEmpty ? rawName : 'مستخدم';
        final royalId = map['royalId']?.toString() ?? '';
        // نُدرج الاسم في الإشارة بدل المعرف: المسافات تصبح _ لأن نمط
        // التوكن لا يسمح بمسافات، والخادم يعيد تحويلها عند الحل
        final nameSlug = rawName.replaceAll(RegExp(r'\s+'), '_');
        final token = (nameSlug.isNotEmpty &&
                RegExp(
                        r'^[A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+$')
                    .hasMatch(nameSlug))
            ? nameSlug
            : (royalId.isNotEmpty ? royalId : nameSlug);
        return SuggestionItem(
          type: 'mention',
          id: map['uid']?.toString() ?? '',
          title: name,
          subtitle: royalId.isNotEmpty ? '@$royalId' : '',
          token: token,
          avatarUrl: map['profilePic']?.toString(),
        );
      }).toList();
    } catch (e) {
      debugPrint('SocialSuggestionService.searchUsers error: $e');
      return [];
    }
  }

  /// جلب الهاشتاقات الشائعة لإكمال #
  static Future<List<SuggestionItem>> getPopularHashtags(String query) async {
    try {
      final result = await _functions
          .httpsCallable('getPopularHashtags')
          .call({'query': query});
      final data = result.data;
      if (data is! Map || data['hashtags'] is! List) return [];
      return (data['hashtags'] as List).map((h) {
        final map = Map<String, dynamic>.from(h as Map);
        final tag = map['tag']?.toString() ?? '';
        final count = (map['count'] as num?)?.toInt() ?? 0;
        return SuggestionItem(
          type: 'hashtag',
          id: tag,
          title: '#$tag',
          subtitle: '$count منشور',
          token: tag,
          count: count,
        );
      }).toList();
    } catch (e) {
      debugPrint('SocialSuggestionService.getPopularHashtags error: $e');
      return [];
    }
  }
}
