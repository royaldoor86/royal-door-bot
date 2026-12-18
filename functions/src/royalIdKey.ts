/**
 * مفتاح تطبيع الآيدي الملكي — يجعل المطابقة غير حساسة لحالة الأحرف
 * مع الحفاظ على تميّز الفواصل: "1-2" ≠ "1.2" ≠ "12".
 * يُخزَّن في الحقل royalIdKey/shortIdKey على وثائق users
 * وفي royalIdKey على وثائق special_ids.
 */
export function royalIdKey(value: unknown): string {
  return String(value ?? "")
    .trim()
    // الأرقام العربية-الهندية والفارسية → لاتينية
    .replace(/[٠-٩]/g, (c) => String("٠١٢٣٤٥٦٧٨٩".indexOf(c)))
    .replace(/[۰-۹]/g, (c) => String("۰۱۲۳۴۵۶۷۸۹".indexOf(c)))
    .toUpperCase();
}
