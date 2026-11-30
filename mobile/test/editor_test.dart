import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tagseed/editor/filters.dart';
import 'package:tagseed/editor/model.dart';

void main() {
  EditorLayer layer({double rot = 0, bool fx = false, bool fy = false, double scale = 1}) => EditorLayer(
        kind: LayerKind.image, name: 't', size: const Size(200, 100), center: const Offset(500, 400),
        rotation: rot, flipX: fx, flipY: fy, scale: scale);

  test('document and layer coordinates convert both ways, with rotation, scale and flips', () {
    for (final l in [layer(), layer(rot: 0.7, scale: 2.5), layer(rot: -2, fx: true), layer(rot: 1, fx: true, fy: true, scale: .4)]) {
      for (final p in [const Offset(0, 0), const Offset(37, 81), const Offset(200, 100)]) {
        final back = l.toLocal(l.toDoc(p));
        expect(back.dx, closeTo(p.dx, 1e-6));
        expect(back.dy, closeTo(p.dy, 1e-6));
      }
    }
  });

  test('hit test follows the rotated layer', () {
    final l = layer(rot: math.pi / 2); // 200×100 لفّت 90°: بقت 100 عرض و200 طول
    expect(l.contains(const Offset(500, 490)), isTrue);
    expect(l.contains(const Offset(590, 400)), isFalse);
  });

  test('flipX mirrors the content: the left edge in the layer lands on the right in the document', () {
    final l = layer(fx: true);
    expect(l.toDoc(const Offset(0, 50)).dx, closeTo(600, 1e-6));
  });

  test('color adjustments build one matrix, and no adjustment means no matrix', () {
    expect(const Adjust().matrix, isNull);
    final gray = const Adjust(look: 'grayscale').matrix!;
    // الرمادي: نفس الصف للأحمر والأخضر والأزرق
    expect(gray.sublist(0, 3), equals(gray.sublist(5, 8)));
    final bright = const Adjust(brightness: 50).matrix!;
    expect(bright[4], greaterThan(0));
    expect(const Adjust(blur: 50).blurSigma, greaterThan(0));
  });
}
