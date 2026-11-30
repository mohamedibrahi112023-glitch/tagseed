import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';

/// رسومات الملصقات بتتحمّل مرة واحدة وتتخزن
class SvgCache {
  static final _done = <String, PictureInfo>{};
  static final _loading = <String, Future<PictureInfo>>{};

  static PictureInfo? get(String svg) => _done[svg];

  static Future<PictureInfo> load(String svg) =>
      _loading.putIfAbsent(svg, () async => _done[svg] = await vg.loadPicture(SvgStringLoader(svg), null));
}

TextStyle layerTextStyle(EditorLayer l) => GoogleFonts.cairo(
    fontSize: 120, color: l.color, fontWeight: l.bold ? FontWeight.w700 : FontWeight.w400, height: 1.3);

const emojiStyle = TextStyle(
    fontSize: 200, fontFamilyFallback: ['Apple Color Emoji', 'Segoe UI Emoji', 'Noto Color Emoji']);

/// مقاس النص أو الإيموجي الطبيعي (قبل التكبير)
Size measureText(String text, TextStyle style) {
  final tp = TextPainter(
      text: TextSpan(text: text.isEmpty ? ' ' : text, style: style), textDirection: TextDirection.rtl, textAlign: TextAlign.center)
    ..layout();
  return Size(tp.width + 8, tp.height + 4);
}

/// بترسم طبقة واحدة جوه saveLayer خاص بيها: الشفافية وتعديل الألوان والتمويه بيتطبقوا على الطبقة كلها،
/// والممحاة (BlendMode.clear) بتمسح من الطبقة دي بس، والطبقات اللي تحتها ما بتتأثرش
class LayerPainter extends CustomPainter {
  LayerPainter(this.l, {required this.version}) : super();
  final EditorLayer l;
  final int version; // بيتغيّر مع أي تعديل علشان الرسم يتعاد

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final layerPaint = Paint()..color = Color.fromRGBO(0, 0, 0, l.opacity.clamp(0, 1));
    final m = l.kind == LayerKind.image ? l.adjust.matrix : null;
    if (m != null) layerPaint.colorFilter = ColorFilter.matrix(m);
    final sigma = l.kind == LayerKind.image ? l.adjust.blurSigma : 0.0;
    if (sigma > 0) layerPaint.imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal);
    canvas.saveLayer(bounds.inflate(sigma * 3), layerPaint);

    switch (l.kind) {
      case LayerKind.image:
        final img = l.image;
        if (img != null) {
          final src = l.crop ?? Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
          canvas.drawImageRect(img, src, bounds, Paint()..filterQuality = FilterQuality.high);
        }
      case LayerKind.text:
      case LayerKind.emoji:
        final style = l.kind == LayerKind.text ? layerTextStyle(l) : emojiStyle;
        final tp = TextPainter(
            text: TextSpan(text: l.kind == LayerKind.text ? l.text : l.emoji, style: style),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center)
          ..layout();
        // النص بيتمط على مقاس الطبقة (اللي اتقاس بنفس الخط)
        final k = (size.width / (tp.width + 8)).clamp(0.01, 100.0);
        canvas.save();
        canvas.scale(k, size.height / (tp.height + 4));
        tp.paint(canvas, const Offset(4, 2));
        canvas.restore();
      case LayerKind.sticker:
        final info = SvgCache.get(l.svg!);
        if (info != null) {
          canvas.save();
          canvas.scale(size.width / info.size.width, size.height / info.size.height);
          canvas.drawPicture(info.picture);
          canvas.restore();
        }
      case LayerKind.drawing:
        for (final s in l.strokes) {
          _drawStroke(canvas, s, Paint()..color = s.color);
        }
      case LayerKind.frame:
        final t = l.thickness;
        final r = RRect.fromRectAndRadius(bounds.deflate(t / 2), Radius.circular(l.radius));
        canvas.drawRRect(r, Paint()
          ..color = l.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = t);
    }

    for (final s in l.erase) {
      _drawStroke(canvas, s, Paint()..blendMode = BlendMode.clear);
    }
    canvas.restore();
  }

  static void _drawStroke(Canvas canvas, Stroke s, Paint p) {
    p
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s.width;
    if (s.points.length == 1) {
      canvas.drawCircle(s.points.first, s.width / 2, Paint()
        ..color = p.color
        ..blendMode = p.blendMode);
      return;
    }
    final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
    for (var i = 1; i < s.points.length; i++) {
      final a = s.points[i - 1], b = s.points[i];
      path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }
    path.lineTo(s.points.last.dx, s.points.last.dy);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(LayerPainter old) => old.version != version || old.l != l;
}

/// الطبقة في مكانها: تحريك ودوران وتكبير وقلب
class LayerView extends StatelessWidget {
  const LayerView({super.key, required this.layer, required this.version});
  final EditorLayer layer;
  final int version;

  @override
  Widget build(BuildContext context) {
    final l = layer;
    return Positioned(
      left: l.center.dx - l.size.width / 2,
      top: l.center.dy - l.size.height / 2,
      width: l.size.width,
      height: l.size.height,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..rotateZ(l.rotation)
          ..scaleByDouble(l.scale * (l.flipX ? -1 : 1), l.scale * (l.flipY ? -1 : 1), 1, 1),
        child: CustomPaint(painter: LayerPainter(l, version: version), size: l.size),
      ),
    );
  }
}

/// إطار التحديد حوالين الطبقة المحددة (مش بيطلع في التصدير)
class SelectionPainter extends CustomPainter {
  SelectionPainter(this.layer, this.color, this.viewScale);
  final EditorLayer? layer;
  final Color color;
  final double viewScale;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layer;
    if (l == null || !l.visible) return;
    final c = l.corners;
    final path = Path()..addPolygon(c, true);
    final w = 2 / viewScale;
    canvas.drawPath(path, Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 2.5);
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w);
    for (final p in c) {
      canvas.drawCircle(p, 5 / viewScale, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(SelectionPainter old) => true;
}

/// مربعات الشفافية ورا المستند
class CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final p = Paint()..color = const Color(0xFFDDDDDD);
    final cell = (size.shortestSide / 40).clamp(8.0, 64.0);
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = ((y / cell).floor().isEven ? 0.0 : cell); x < size.width; x += cell * 2) {
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), p);
      }
    }
  }

  @override
  bool shouldRepaint(CheckerPainter old) => false;
}
