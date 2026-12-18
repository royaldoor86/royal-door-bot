// محلل نصوص التواصل — استخراج @الإشارات و #الهاشتاقات
// يدعم العربية والإنجليزية والأرقام والشرطة السفلية

final RegExp kMentionTokenPattern = RegExp(
  r'([#@])([A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+)',
);

/// استخراج الهاشتاقات من نص — بدون الرمز #، بأحرف صغيرة وبدون تكرار
List<String> extractHashtags(String text) {
  final tags = <String>[];
  final seen = <String>{};
  for (final m in kMentionTokenPattern.allMatches(text)) {
    if (m.group(1) != '#') continue;
    var tag = m.group(2)!.toLowerCase();
    // إزالة علامات الترقيم الزائدة من نهاية الهاشتاق
    tag = tag.replaceAll(RegExp(r'[.,!?:;،؛]+$'), '');
    if (tag.isNotEmpty && seen.add(tag)) tags.add(tag);
  }
  return tags;
}

/// استخراج الإشارات @ من نص — بدون الرمز @
List<String> extractMentions(String text) {
  final mentions = <String>[];
  final seen = <String>{};
  for (final m in kMentionTokenPattern.allMatches(text)) {
    if (m.group(1) != '@') continue;
    final token = m.group(2)!.replaceAll(RegExp(r'[.,!?:;،؛]+$'), '');
    if (token.isNotEmpty && seen.add(token)) mentions.add(token);
  }
  return mentions;
}
