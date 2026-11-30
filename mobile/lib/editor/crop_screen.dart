import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// قص الصورة: بيشتغل على الصورة الأصلية نفسها، فالدوران والقلب مش بيأثروا عليه.
/// بيرجّع الجزء المختار (بكسلات من الصورة الأصلية) أو null لو اتلغى.
class CropScreen extends StatefulWidget {
  const CropScreen({super.key, required this.image, required this.initial});
  final ui.Image image;
  final Rect initial;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late Rect _r = widget.initial;
  Size get _full => Size(widget.image.width.toDouble(), widget.image.height.toDouble());

  void _drag(int corner, Offset delta) {
    final min = _full.shortestSide * 0.04;
    var l = _r.left, t = _r.top, r = _r.right, b = _r.bottom;
    if (corner == 0 || corner == 3) l = (l + delta.dx).clamp(0, r - min);
    if (corner == 1 || corner == 2) r = (r + delta.dx).clamp(l + min, _full.width);
    if (corner == 0 || corner == 1) t = (t + delta.dy).clamp(0, b - min);
    if (corner == 2 || corner == 3) b = (b + delta.dy).clamp(t + min, _full.height);
    setState(() => _r = Rect.fromLTRB(l, t, r, b));
  }

  void _move(Offset delta) {
    final d = Offset(
      delta.dx.clamp(-_r.left, _full.width - _r.right),
      delta.dy.clamp(-_r.top, _full.height - _r.bottom),
    );
    setState(() => _r = _r.shift(d));
  }

  void _ratio(double? ratio) {
    if (ratio == null) {
      setState(() => _r = Offset.zero & _full);
      return;
    }
    var w = _full.width, h = w / ratio;
    if (h > _full.height) {
      h = _full.height;
      w = h * ratio;
    }
    setState(() => _r = Rect.fromCenter(center: _full.center(Offset.zero), width: w, height: h));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.surfaceSunken,
      appBar: AppBar(
        title: const Text('قص الصورة'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _r),
            style: TextButton.styleFrom(foregroundColor: c.navInk),
            child: const Text('تطبيق القص', style: TextStyle(fontWeight: TagseedFont.bold)),
          ),
          const SizedBox(width: TagseedSpace.s2),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(TagseedSpace.s6),
            child: Center(
              child: LayoutBuilder(builder: (context, box) {
                final k = (box.maxWidth / _full.width).clamp(0.0, box.maxHeight / _full.height);
                final shown = _full * k;
                final rect = Rect.fromLTRB(_r.left * k, _r.top * k, _r.right * k, _r.bottom * k);
                Widget handle(int i, Offset at) => Positioned(
                      left: at.dx - 22,
                      top: at.dy - 22,
                      child: GestureDetector(
                        onPanUpdate: (d) => _drag(i, d.delta / k),
                        child: SizedBox.square(
                          dimension: 44,
                          child: Center(
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                  color: c.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                            ),
                          ),
                        ),
                      ),
                    );
                return SizedBox(
                  width: shown.width,
                  height: shown.height,
                  child: Directionality(
                    textDirection: TextDirection.ltr, // إحداثيات الصورة من الشمال لليمين
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned.fill(child: RawImage(image: widget.image, fit: BoxFit.fill)),
                      Positioned.fill(child: CustomPaint(painter: _Shade(rect))),
                      Positioned.fromRect(
                        rect: rect,
                        child: GestureDetector(
                          onPanUpdate: (d) => _move(d.delta / k),
                          child: Container(decoration: BoxDecoration(border: Border.all(color: c.accent, width: 2))),
                        ),
                      ),
                      handle(0, rect.topLeft),
                      handle(1, rect.topRight),
                      handle(2, rect.bottomRight),
                      handle(3, rect.bottomLeft),
                    ]),
                  ),
                );
              }),
            ),
          ),
        ),
        Container(
          color: c.surface,
          padding: const EdgeInsets.all(TagseedSpace.s3),
          child: Wrap(spacing: TagseedSpace.s2, runSpacing: TagseedSpace.s2, alignment: WrapAlignment.center, children: [
            for (final (label, ratio) in [('الصورة كلها', null), ('مربع', 1.0), ('4:5', 0.8), ('16:9', 16 / 9), ('9:16', 9 / 16)])
              OutlinedButton(onPressed: () => _ratio(ratio), child: Text(label)),
          ]),
        ),
      ]),
    );
  }
}

class _Shade extends CustomPainter {
  _Shade(this.keep);
  final Rect keep;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(keep);
    canvas.drawPath(p, Paint()..color = Colors.black.withValues(alpha: .5));
  }

  @override
  bool shouldRepaint(_Shade old) => old.keep != keep;
}
