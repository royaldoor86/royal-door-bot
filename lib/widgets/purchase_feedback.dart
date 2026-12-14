import 'package:flutter/material.dart';
import '../theme/design_tokens.dart';

/// هل الخطأ = "رصيد غير كافٍ" القادم من Cloud Function؟
/// يطابق الرسائل العربية من السيرفر دون عرض stack/تفاصيل Firebase الطويلة.
bool isInsufficientFundsError(Object error) {
  final s = error.toString();
  return s.contains('كاف') ||
      s.contains('insufficient') ||
      s.contains('Insufficient') ||
      (s.contains('رصيد') && s.contains('غير'));
}

/// نافذة أنيقة عند نقص الرصيد — بدل سناك بار طويل بتفاصيل Firebase.
Future<void> showInsufficientFundsSheet(BuildContext context,
    {String? currency}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF14141F),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
            top: Radius.circular(DesignTokens.borderRadiusXl3))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [
                  DesignTokens.primaryGold.withValues(alpha: 0.25),
                  DesignTokens.primaryGold.withValues(alpha: 0.05),
                ]),
              ),
              child: const Icon(Icons.account_balance_wallet_rounded,
                  color: DesignTokens.primaryGold, size: 40),
            ),
            const SizedBox(height: 14),
            const Text('رصيدك غير كافٍ',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              currency == 'stars'
                  ? 'لا تملك نجوماً كافية لإتمام هذه العملية. اشحن رصيدك للمتابعة.'
                  : 'لا تملك نقاطاً كافية لإتمام هذه العملية. اشحن رصيدك للمتابعة.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, '/store');
                },
                icon: const Icon(Icons.add_card_rounded,
                    color: Colors.black, size: 18),
                label: const Text('شحن الرصيد الآن',
                    style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DesignTokens.primaryGold,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(DesignTokens.borderRadiusLg)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('لاحقاً',
                  style: TextStyle(color: Colors.white38, fontSize: 13)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// يعالج خطأ عملية شراء/شحن:
/// - رصيد غير كافٍ → نافذة شحن أنيقة (تُرجع true)
/// - غير ذلك → SnackBar بالرسالة (أو [fallback]) ويُرجع false
Future<bool> showPurchaseError(
  BuildContext context,
  Object error, {
  String? fallback,
  String? currency,
}) async {
  if (isInsufficientFundsError(error)) {
    await showInsufficientFundsSheet(context, currency: currency);
    return true;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(fallback ?? 'حدث خطأ: $error'),
      backgroundColor: Colors.redAccent,
    ));
  }
  return false;
}
