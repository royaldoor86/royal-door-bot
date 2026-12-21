import 'package:flutter/material.dart';

/// شبكة تكيفية موحدة لصفحات لوحة الديوان — أعمدة حسب عرض الشاشة.
SliverGridDelegateWithFixedCrossAxisCount adminGridDelegate(
  BuildContext context, {
  double childAspectRatio = 1.6,
  double spacing = 12,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final columns = width >= 1100 ? 4 : width >= 700 ? 3 : 2;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: spacing,
    mainAxisSpacing: spacing,
    childAspectRatio: childAspectRatio,
  );
}

/// شبكة مرنة (Wrap) لصفحات لوحة الديوان — عرض الخلايا ثابت حسب الشاشة
/// والارتفاع تلقائي حسب محتوى كل بطاقة، فلا يحدث overflow عمودي أبداً.
class AdminWrapGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;
  final double spacing;
  final ScrollPhysics? physics;

  const AdminWrapGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
    this.spacing = 12,
    this.physics,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1100 ? 4 : width >= 700 ? 3 : 2;
        final tileWidth =
            (width - spacing * (columns - 1)) / columns;
        return SingleChildScrollView(
          physics: physics,
          padding: padding,
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: List.generate(
              itemCount,
              (i) => SizedBox(
                width: tileWidth,
                child: itemBuilder(context, i),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// بطاقة عنصر موحدة لعرض عناصر الديوان داخل الشبكة.
class AdminGridCard extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final VoidCallback? onTap;
  final Color? accentColor;

  const AdminGridCard({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.actions,
    this.onTap,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? const Color(0xFFC5A059);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (leading != null) ...[
                    SizedBox(width: 40, height: 40, child: leading),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: accent, fontSize: 10)),
              ],
              const Spacer(),
              if (actions != null && actions!.isNotEmpty)
                Row(mainAxisAlignment: MainAxisAlignment.end, children: actions!)
              else
                Container(
                  height: 4,
                  width: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
