import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/content_moderation_service.dart';

void main() {
  test('allows normal chat text', () {
    expect(ContentModerationService.validateText('مرحباً بالجميع').allowed, isTrue);
  });

  test('blocks unsafe Arabic text after normalization', () {
    final result = ContentModerationService.validateText('ج\u064eن\u0633');
    expect(result.allowed, isFalse);
  });

  test('blocks obfuscated unsafe text with invisible characters', () {
    final result = ContentModerationService.validateText('p\u200B o\u200B r\u200B n');
    expect(result.allowed, isFalse);
  });

  test('blocks empty and oversized messages', () {
    expect(ContentModerationService.validateText('   ').allowed, isFalse);
    expect(ContentModerationService.validateText('a' * 4001).allowed, isFalse);
  });
}
