import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'filters.dart';

/// أنواع الطبقات. كل حاجة في المحرر طبقة لوحدها (زي فوتوشوب).
enum LayerKind { image, text, sticker, emoji, drawing, frame }

/// خط واحد (فرشاة أو ممحاة)، بإحداثيات الطبقة نفسها
class Stroke {
  Stroke({required this.width, required this.color, List<Offset>? points}) : points = points ?? [];
  final double width;
  final Color color;
  final List<Offset> points;

  Stroke copy() => Stroke(width: width, color: color, points: List.of(points));
}

int _ids = 0;

class EditorLayer {
  EditorLayer({
    required this.kind,
    required this.name,
    required this.size,
    required this.center,
    String? id,
    this.scale = 1,
    this.rotation = 0,
    this.opacity = 1,
    this.flipX = false,
    this.flipY = false,
    this.visible = true,
    this.locked = false,
    this.image,
    this.crop,
    this.adjust = const Adjust(),
    this.text = '',
    this.color = const Color(0xFF28356E),
    this.bold = false,
    this.svg,
    this.emoji,
    this.thickness = 0,
    this.radius = 0,
    List<Stroke>? strokes,
    List<Stroke>? erase,
  })  : id = id ?? 'l${_ids++}',
        strokes = strokes ?? [],
        erase = erase ?? [];

  final String id;
  final LayerKind kind;
  String name;
  Size size; // مقاس المحتوى قبل التكبير
  Offset center; // مكان نص الطبقة في المستند
  double scale;
  double rotation; // بالراديان
  double opacity;
  bool flipX, flipY, visible, locked;

  // صورة
  ui.Image? image;
  Rect? crop; // الجزء الظاهر من الصورة الأصلية (بكسلات)
  Adjust adjust;

  // نص
  String text;
  Color color;
  bool bold;

  // ملصق
  String? svg;
  String? emoji;

  // إطار
  double thickness;
  double radius;

  List<Stroke> strokes; // رسم
  List<Stroke> erase; // الممسوح من الطبقة دي بس

  EditorLayer copy() => EditorLayer(
        id: id, kind: kind, name: name, size: size, center: center, scale: scale, rotation: rotation,
        opacity: opacity, flipX: flipX, flipY: flipY, visible: visible, locked: locked, image: image, crop: crop,
        adjust: adjust, text: text, color: color, bold: bold, svg: svg, emoji: emoji, thickness: thickness,
        radius: radius, strokes: strokes.map((s) => s.copy()).toList(), erase: erase.map((s) => s.copy()).toList(),
      );

  /// نسخة جديدة بـ id جديد (للـ "نسخة")
  EditorLayer duplicate(Offset shift) {
    final c = copy();
    return EditorLayer(
      kind: c.kind, name: '${c.name} نسخة', size: c.size, center: c.center + shift, scale: c.scale,
      rotation: c.rotation, opacity: c.opacity, flipX: c.flipX, flipY: c.flipY, image: c.image, crop: c.crop,
      adjust: c.adjust, text: c.text, color: c.color, bold: c.bold, svg: c.svg, emoji: c.emoji,
      thickness: c.thickness, radius: c.radius, strokes: c.strokes, erase: c.erase,
    );
  }

  /// نقطة من المستند لإحداثيات المحتوى (0..العرض، 0..الارتفاع)
  Offset toLocal(Offset p) {
    var d = p - center;
    final c = math.cos(-rotation), s = math.sin(-rotation);
    d = Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c) / scale;
    if (flipX) d = Offset(-d.dx, d.dy);
    if (flipY) d = Offset(d.dx, -d.dy);
    return d + Offset(size.width / 2, size.height / 2);
  }

  /// نقطة من المحتوى للمستند
  Offset toDoc(Offset local) {
    var d = local - Offset(size.width / 2, size.height / 2);
    if (flipX) d = Offset(-d.dx, d.dy);
    if (flipY) d = Offset(d.dx, -d.dy);
    d = d * scale;
    final c = math.cos(rotation), s = math.sin(rotation);
    return center + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
  }

  bool contains(Offset p) {
    final l = toLocal(p);
    return l.dx >= 0 && l.dy >= 0 && l.dx <= size.width && l.dy <= size.height;
  }

  List<Offset> get corners =>
      [Offset.zero, Offset(size.width, 0), Offset(size.width, size.height), Offset(0, size.height)].map(toDoc).toList();
}
