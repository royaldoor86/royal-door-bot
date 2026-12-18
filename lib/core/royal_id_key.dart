/// مفتاح تطبيع الآيدي الملكي — يطابق royalIdKey في Cloud Functions.
/// غير حساس لحالة الأحرف، يطبّع الأرقام العربية/الفارسية إلى لاتينية،
/// ويحافظ على الفواصل كمميِّزة: "1-2" ≠ "1.2" ≠ "12".
String royalIdKey(dynamic value) {
  var s = (value ?? '').toString().trim();
  const arIndic = '٠١٢٣٤٥٦٧٨٩';
  const faDigits = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (final ch in s.split('')) {
    final ai = arIndic.indexOf(ch);
    if (ai >= 0) {
      buf.write(ai);
      continue;
    }
    final fd = faDigits.indexOf(ch);
    if (fd >= 0) {
      buf.write(fd);
      continue;
    }
    buf.write(ch);
  }
  return buf.toString().toUpperCase();
}
