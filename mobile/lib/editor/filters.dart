import 'dart:math' as math;

/// تعديلات الصورة. بتتحوّل لمصفوفة ألوان واحدة (ColorFilter.matrix) + تمويه.
/// نفس فكرة لوحة "تعديل الصورة" في محرر الويب.
class Adjust {
  const Adjust({this.brightness = 0, this.contrast = 0, this.saturation = 0, this.hue = 0, this.blur = 0, this.look = 'none'});

  final double brightness; // -100..100
  final double contrast; // -100..100
  final double saturation; // -100..100
  final double hue; // -180..180
  final double blur; // 0..100
  final String look;

  bool get isNone => brightness == 0 && contrast == 0 && saturation == 0 && hue == 0 && blur == 0 && look == 'none';

  Adjust copyWith({double? brightness, double? contrast, double? saturation, double? hue, double? blur, String? look}) =>
      Adjust(
        brightness: brightness ?? this.brightness,
        contrast: contrast ?? this.contrast,
        saturation: saturation ?? this.saturation,
        hue: hue ?? this.hue,
        blur: blur ?? this.blur,
        look: look ?? this.look,
      );

  double get blurSigma => blur / 100 * 24;

  /// المصفوفة النهائية (4×5) أو null لو مفيش تعديل ألوان
  List<double>? get matrix {
    var m = _identity;
    if (brightness != 0) m = _mul(_offset(brightness / 100 * 160), m);
    if (contrast != 0) m = _mul(_contrast((100 + contrast) / 100), m);
    if (saturation != 0) m = _mul(_saturation(1 + saturation / 100), m);
    if (hue != 0) m = _mul(_hue(hue * math.pi / 180), m);
    final l = looks[look];
    if (l != null) m = _mul(l, m);
    return identical(m, _identity) ? null : m;
  }
}

const lookNames = {
  'none': 'بدون',
  'grayscale': 'أبيض وأسود',
  'sepia': 'سيبيا',
  'vintage': 'قديم',
  'warm': 'دافي',
  'cool': 'بارد',
  'blackwhite': 'تباين عالي',
  'invert': 'عكس الألوان',
};

final looks = <String, List<double>>{
  'grayscale': _saturation(0),
  'sepia': const [0.393, 0.769, 0.189, 0, 0, 0.349, 0.686, 0.168, 0, 0, 0.272, 0.534, 0.131, 0, 0, 0, 0, 0, 1, 0],
  'vintage': _mul(_contrast(0.85), const [0.6, 0.35, 0.05, 0, 20, 0.15, 0.7, 0.1, 0, 10, 0.1, 0.15, 0.55, 0, 5, 0, 0, 0, 1, 0]),
  'warm': const [1.1, 0, 0, 0, 12, 0, 1.02, 0, 0, 4, 0, 0, 0.88, 0, -6, 0, 0, 0, 1, 0],
  'cool': const [0.9, 0, 0, 0, -6, 0, 1.0, 0, 0, 2, 0, 0, 1.12, 0, 12, 0, 0, 0, 1, 0],
  'blackwhite': _mul(_contrast(1.8), _saturation(0)),
  'invert': const [-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0],
};

const _identity = <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

List<double> _offset(double v) => [1, 0, 0, 0, v, 0, 1, 0, 0, v, 0, 0, 1, 0, v, 0, 0, 0, 1, 0];

List<double> _contrast(double f) {
  final o = 128 * (1 - f);
  return [f, 0, 0, 0, o, 0, f, 0, 0, o, 0, 0, f, 0, o, 0, 0, 0, 1, 0];
}

List<double> _saturation(double s) {
  const r = 0.2126, g = 0.7152, b = 0.0722;
  final i = 1 - s;
  return [r * i + s, g * i, b * i, 0, 0, r * i, g * i + s, b * i, 0, 0, r * i, g * i, b * i + s, 0, 0, 0, 0, 0, 1, 0];
}

List<double> _hue(double a) {
  final c = math.cos(a), s = math.sin(a);
  const r = 0.213, g = 0.715, b = 0.072;
  return [
    r + c * (1 - r) + s * -r, g + c * -g + s * -g, b + c * -b + s * (1 - b), 0, 0,
    r + c * -r + s * 0.143, g + c * (1 - g) + s * 0.140, b + c * -b + s * -0.283, 0, 0,
    r + c * -r + s * -(1 - r), g + c * -g + s * g, b + c * (1 - b) + s * b, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// a بعد b: النتيجة = a × b (مصفوفات 4×5 بنعتبرها 5×5 وآخر صف [0 0 0 0 1])
List<double> _mul(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      var v = col == 4 ? a[row * 5 + 4] : 0.0;
      for (var k = 0; k < 4; k++) {
        v += a[row * 5 + k] * b[k * 5 + col];
      }
      out[row * 5 + col] = v;
    }
  }
  return out;
}
