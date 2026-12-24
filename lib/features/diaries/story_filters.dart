import 'package:flutter/material.dart';

/// خيارات فلاتر القصص — يُحفظ معرّف الفلتر في القصة ويُطبَّق عند العرض
class StoryFilterOption {
  final String id;
  final String name;
  final Color color;
  final ColorFilter? filter;
  const StoryFilterOption(this.id, this.name, this.color, this.filter);
}

const List<StoryFilterOption> kStoryFilterOptions = [
  StoryFilterOption('none', 'بدون فلتر', Colors.transparent, null),
  StoryFilterOption('grayscale', 'رمائي', Colors.grey, ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ])),
  StoryFilterOption('sepia', 'سبيا', Colors.brown, ColorFilter.matrix([
    0.393, 0.769, 0.189, 0, 0,
    0.349, 0.686, 0.168, 0, 0,
    0.272, 0.534, 0.131, 0, 0,
    0, 0, 0, 1, 0,
  ])),
];

ColorFilter? storyFilterById(String? id) {
  if (id == null || id.isEmpty || id == 'none' || id == 'applied') return null;
  for (final option in kStoryFilterOptions) {
    if (option.id == id) return option.filter;
  }
  return null;
}
