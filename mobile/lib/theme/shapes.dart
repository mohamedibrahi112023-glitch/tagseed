import 'package:material_ui/material_ui.dart';

/// ستايل الدايموند: الكروت والأزرار بأركان مقطوعة (زي وش الألماس)، والأيقونات جوه معيّن.
/// نفس ألوان التوكنز، الشكل بس هو اللي اتغيّر.
abstract final class Facet {
  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 18;
}

/// شكل بأركان مقطوعة بزاوية بدل الأركان المدوّرة
BeveledRectangleBorder facet(double cut, {BorderSide side = BorderSide.none}) =>
    BeveledRectangleBorder(borderRadius: BorderRadius.circular(cut), side: side);

/// معيّن (مربع لافف 45 درجة) بأطراف مدوّرة سنة صغيرة. ينفع كخلفية أيقونة أو كمؤشر في الشريط.
class DiamondBorder extends OutlinedBorder {
  const DiamondBorder({super.side, this.soften = .14});

  /// قد إيه الأطراف مدوّرة (نسبة من طول الضلع)
  final double soften;

  Path _path(Rect r) {
    final c = r.center;
    final pts = [Offset(c.dx, r.top), Offset(r.right, c.dy), Offset(c.dx, r.bottom), Offset(r.left, c.dy)];
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final p = pts[i], prev = pts[(i + 3) % 4], next = pts[(i + 1) % 4];
      final a = Offset.lerp(p, prev, soften)!, b = Offset.lerp(p, next, soften)!;
      i == 0 ? path.moveTo(a.dx, a.dy) : path.lineTo(a.dx, a.dy);
      path.quadraticBezierTo(p.dx, p.dy, b.dx, b.dy);
    }
    return path..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) => DiamondBorder(side: side.scale(t), soften: soften);

  @override
  DiamondBorder copyWith({BorderSide? side, double? soften}) =>
      DiamondBorder(side: side ?? this.side, soften: soften ?? this.soften);

  @override
  bool operator ==(Object other) => other is DiamondBorder && other.side == side && other.soften == soften;

  @override
  int get hashCode => Object.hash(side, soften);
}
