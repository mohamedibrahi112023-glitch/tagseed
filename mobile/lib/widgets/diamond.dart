import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// أيقونة جوه معيّن ملوّن
class DiamondTile extends StatelessWidget {
  const DiamondTile({super.key, required this.child, this.size = 44, this.color, this.border});
  final Widget child;
  final double size;
  final Color? color;
  final BorderSide? border;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: color ?? context.colors.accent.withValues(alpha: .28),
          shape: DiamondBorder(side: border ?? BorderSide.none),
        ),
        child: child,
      );
}

/// شارة صغيرة (Pro / مجاني) بأركان مقطوعة
class FacetBadge extends StatelessWidget {
  const FacetBadge({super.key, required this.label, required this.color, required this.textColor});
  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 2),
        decoration: ShapeDecoration(color: color, shape: facet(Facet.sm)),
        child: Text(label, style: TextStyle(color: textColor, fontWeight: TagseedFont.bold, fontSize: TagseedSize.sm)),
      );
}
