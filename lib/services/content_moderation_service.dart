class ContentModerationResult {
  final bool allowed;
  final String? reason;

  const ContentModerationResult.allowed()
      : allowed = true,
        reason = null;

  const ContentModerationResult.blocked(this.reason) : allowed = false;
}

class ContentModerationService {
  static final RegExp _controlCharacters = RegExp(r'[\u0000-\u001F]');
  static final RegExp _invisibleCharacters = RegExp(r'[\u200B-\u200D\uFEFF]');
  static final RegExp _arabicDiacritics = RegExp(r'[\u064B-\u065F\u0670]');
  static final RegExp _unsafeText = RegExp(
    r'(\b(?:porn|pornhub|sex|nude|xxx|fuck|bitch|child\s*sex)\b|色情|إباحي|اباحي|عري|عارية|جنس|اغتصاب|استغلال\s*أطفال|استغلال\s*اطفال|تحرش|اتجار\s*بالبشر)',
    caseSensitive: false,
  );

  static String _normalize(String text) {
    return text
        .replaceAll(_controlCharacters, ' ')
        .replaceAll(_invisibleCharacters, '')
        .replaceAll(_arabicDiacritics, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static ContentModerationResult validateText(String text) {
    final normalized = _normalize(text);
    final compact = normalized.replaceAll(RegExp(r'\s+'), '');
    if (normalized.isEmpty) {
      return const ContentModerationResult.blocked('النص فارغ');
    }
    if (normalized.length > 4000) {
      return const ContentModerationResult.blocked('النص طويل جداً');
    }
    if (_unsafeText.hasMatch(normalized) || _unsafeText.hasMatch(compact)) {
      return const ContentModerationResult.blocked(
          'لا يمكن إرسال هذا النوع من المحتوى');
    }
    return const ContentModerationResult.allowed();
  }
}
