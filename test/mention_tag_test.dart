import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/features/diaries/widgets/mention_text.dart';

void main() {
  testWidgets('MentionTagText tag tap fires onTagTap', (tester) async {
    String? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MentionTagText(
          'مرحبا #هاشتاق و @شخص',
          onTagTap: (t) => tapped = 'tag:$t',
          onMentionTap: (t) => tapped = 'men:$t',
        ),
      ),
    ));
    // جد موضع النص الهاشتاق
    final finder = find.textContaining('#هاشتاق');
    expect(finder, findsOneWidget);
    await tester.tap(finder);
    await tester.pump();
    expect(tapped, 'tag:هاشتاق');
  });
}
