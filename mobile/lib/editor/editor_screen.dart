import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/theme.dart';
import '../theme/theme_mode.dart';
import 'crop_screen.dart';
import 'filters.dart';
import 'layer_painter.dart';
import 'model.dart';
import 'stickers.dart';

/// استوديو الصور في التطبيق: نفس فكرة محرر الويب. كل حاجة طبقة، والممحاة بتمسح من طبقة واحدة،
/// والقص على الصورة الأصلية، والتصدير بالمقاس الحقيقي للمستند.
enum Tool { move, hand, brush, eraser, picker }

const _maxSide = 4096.0;
const _palette = [
  Color(0xFF28356E), Color(0xFFBB9593), Color(0xFFEFDCD1), Color(0xFF111111), Color(0xFFFFFFFF), Color(0xFFE63946),
  Color(0xFFF4A261), Color(0xFFFFC300), Color(0xFF2A9D8F), Color(0xFF3A86FF), Color(0xFF8E44AD), Color(0xFFF28AB2),
];

class _Snap {
  _Snap(this.doc, this.background, this.transparent, this.layers, this.selected);
  final Size doc;
  final Color background;
  final bool transparent;
  final List<EditorLayer> layers;
  final String? selected;
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.theme, this.initialImage, this.initialName});
  final ThemeController theme;
  final Uint8List? initialImage;
  final String? initialName;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with SingleTickerProviderStateMixin {
  Size _doc = const Size(1080, 1080);
  Color _background = Colors.white;
  bool _transparent = false;
  final _layers = <EditorLayer>[]; // من تحت لفوق
  String? _selectedId;
  Tool _tool = Tool.move;
  Color _color = _palette.first;
  double _brush = 24;
  double _brushOpacity = 1;
  int _version = 0; // بيزيد مع أي تعديل علشان الطبقات تترسم تاني
  final _undo = <_Snap>[];
  final _redo = <_Snap>[];
  final _boundary = GlobalKey();
  final _view = TransformationController();
  late final _tabs = TabController(length: 3, vsync: this);
  String _stickerTab = 'stickers';
  double _fit = 1;

  // حالة الإيماءة الحالية
  Offset? _startFocal;
  Offset? _startCenter;
  double _startScale = 1, _startRotation = 0;
  Stroke? _live;
  EditorLayer? _eraseTarget;
  bool _changed = false;

  EditorLayer? get _selected => _layers.where((l) => l.id == _selectedId).firstOrNull;

  @override
  void initState() {
    super.initState();
    for (final s in stickers) {
      SvgCache.load(s.svg);
    }
    GoogleFonts.pendingFonts([GoogleFonts.cairo()]).then((_) => _bump());
    final bytes = widget.initialImage;
    if (bytes != null) _addImageBytes(bytes, widget.initialName ?? 'الصورة من الشات', record: false);
  }

  @override
  void dispose() {
    _view.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _bump() {
    if (mounted) setState(() => _version++);
  }

  // ---------- التاريخ ----------
  _Snap _snap() => _Snap(_doc, _background, _transparent, _layers.map((l) => l.copy()).toList(), _selectedId);

  void _record() {
    _undo.add(_snap());
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
  }

  void _restore(_Snap s) {
    setState(() {
      _doc = s.doc;
      _background = s.background;
      _transparent = s.transparent;
      _layers
        ..clear()
        ..addAll(s.layers.map((l) => l.copy()));
      _selectedId = s.selected;
      _version++;
    });
  }

  void _doUndo() {
    if (_undo.isEmpty) return;
    _redo.add(_snap());
    _restore(_undo.removeLast());
  }

  void _doRedo() {
    if (_redo.isEmpty) return;
    _undo.add(_snap());
    _restore(_redo.removeLast());
  }

  /// أي تعديل: نسجّل الحالة اللي قبله، ونعدّل، ونرسم
  void _edit(VoidCallback fn) {
    _record();
    setState(() {
      fn();
      _version++;
    });
  }

  // ---------- إضافة طبقات ----------
  double get _unit => math.max(_doc.width, _doc.height) / 1080;
  Offset get _docCenter => Offset(_doc.width / 2, _doc.height / 2);

  void _addLayer(EditorLayer l, {bool record = true}) {
    if (record) _record();
    setState(() {
      _layers.add(l);
      _selectedId = l.id;
      _tool = Tool.move;
      _version++;
    });
  }

  Future<void> _addImageBytes(Uint8List bytes, String name, {bool record = true}) async {
    ui.Image img;
    try {
      // صور أكبر من 4096 بتتصغّر وهي بتتفك، علشان الذاكرة والسرعة
      final probe = await (await ui.instantiateImageCodec(bytes)).getNextFrame();
      final big = math.max(probe.image.width, probe.image.height);
      if (big > _maxSide) {
        final k = _maxSide / big;
        probe.image.dispose();
        img = (await (await ui.instantiateImageCodec(bytes,
                    targetWidth: (probe.image.width * k).round(), targetHeight: (probe.image.height * k).round()))
                .getNextFrame())
            .image;
      } else {
        img = probe.image;
      }
    } catch (_) {
      _toast('مش قادرين نفتح الصورة دي');
      return;
    }
    final size = Size(img.width.toDouble(), img.height.toDouble());
    // أول صورة في مستند فاضي: المستند ياخد مقاسها
    if (_layers.isEmpty) {
      if (record) _record();
      setState(() {
        _doc = size;
        _layers.add(EditorLayer(kind: LayerKind.image, name: name, size: size, center: size.center(Offset.zero), image: img));
        _selectedId = _layers.last.id;
        _version++;
      });
      return;
    }
    final k = math.min(1.0, math.min(_doc.width * .8 / size.width, _doc.height * .8 / size.height));
    _addLayer(EditorLayer(kind: LayerKind.image, name: name, size: size, center: _docCenter, scale: k, image: img),
        record: record);
  }

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    await _addImageBytes(await file.readAsBytes(), file.name.length > 28 ? file.name.substring(0, 28) : file.name);
  }

  void _addText() async {
    final text = await _askText(title: 'نص جديد', initial: 'اكتب هنا');
    if (text == null || text.trim().isEmpty) return;
    final l = EditorLayer(kind: LayerKind.text, name: 'نص', size: Size.zero, center: _docCenter, text: text.trim(), color: _color);
    l.size = measureText(l.text, layerTextStyle(l));
    l.scale = math.min(_doc.width * .7 / l.size.width, 64 * _unit / 120 * 1.6);
    _addLayer(l);
  }

  void _addSticker(StickerDef s) async {
    final info = await SvgCache.load(s.svg);
    final aspect = info.size.width / info.size.height;
    final base = Size(300 * aspect, 300);
    final k = math.min(_doc.width, _doc.height) * .28 / math.max(base.width, base.height);
    _addLayer(EditorLayer(kind: LayerKind.sticker, name: s.name, size: base, center: _docCenter, scale: k, svg: s.svg));
  }

  void _addEmoji(String e) {
    final base = measureText(e, emojiStyle);
    final k = math.min(_doc.width, _doc.height) * .22 / math.max(base.width, base.height);
    _addLayer(EditorLayer(kind: LayerKind.emoji, name: 'ملصق $e', size: base, center: _docCenter, scale: k, emoji: e));
  }

  void _addFrame(String kind) {
    final t = (math.min(_doc.width, _doc.height) * (kind == 'thick' ? .05 : .018)).roundToDouble();
    final inset = kind == 'inset' ? (math.min(_doc.width, _doc.height) * .04).roundToDouble() : 0.0;
    _addLayer(EditorLayer(
      kind: LayerKind.frame, name: 'إطار', size: Size(_doc.width - inset * 2, _doc.height - inset * 2), center: _docCenter,
      color: _color, thickness: t, radius: kind == 'round' ? t * 2 : 0,
    ));
  }

  // ---------- الإيماءات على اللوحة (بإحداثيات المستند) ----------
  EditorLayer? _hit(Offset p) {
    for (final l in _layers.reversed) {
      if (l.visible && !l.locked && l.contains(p)) return l;
    }
    return null;
  }

  void _onStart(ScaleStartDetails d) {
    final p = d.localFocalPoint;
    _changed = false;
    switch (_tool) {
      case Tool.move:
        final hit = _hit(p) ?? (_selected?.contains(p) == true ? _selected : null);
        setState(() => _selectedId = hit?.id);
        if (hit == null) return;
        _record();
        _startFocal = p;
        _startCenter = hit.center;
        _startScale = hit.scale;
        _startRotation = hit.rotation;
      case Tool.brush:
        _record();
        var target = _selected;
        if (target == null || target.kind != LayerKind.drawing) {
          target = EditorLayer(kind: LayerKind.drawing, name: 'رسم', size: _doc, center: _docCenter);
          _layers.add(target);
          _selectedId = target.id;
        }
        _live = Stroke(width: _brush / target.scale, color: _color.withValues(alpha: _brushOpacity), points: [target.toLocal(p)]);
        target.strokes.add(_live!);
        _bump();
      case Tool.eraser:
        final target = _eraseTarget = _selected ?? _layers.lastOrNull;
        if (target == null) return;
        _record();
        _live = Stroke(width: _brush / target.scale, color: Colors.black, points: [target.toLocal(p)]);
        target.erase.add(_live!);
        _bump();
      case Tool.picker:
      case Tool.hand:
        break;
    }
  }

  void _onUpdate(ScaleUpdateDetails d) {
    final p = d.localFocalPoint;
    switch (_tool) {
      case Tool.move:
        final l = _selected;
        if (l == null || l.locked || _startFocal == null) return;
        _changed = true;
        l.center = _startCenter! + (p - _startFocal!);
        if (d.pointerCount > 1) {
          l.scale = (_startScale * d.scale).clamp(0.02, 40.0);
          l.rotation = _startRotation + d.rotation;
        }
        _bump();
      case Tool.brush:
        final l = _selected;
        if (_live == null || l == null) return;
        _live!.points.add(l.toLocal(p));
        _bump();
      case Tool.eraser:
        if (_live == null || _eraseTarget == null) return;
        _live!.points.add(_eraseTarget!.toLocal(p));
        _bump();
      default:
        break;
    }
  }

  void _onEnd(ScaleEndDetails d) {
    if (_tool == Tool.move && !_changed && _startFocal != null) _undo.removeLast(); // ضغطة من غير تحريك
    _startFocal = null;
    _live = null;
  }

  Future<void> _pickColorAt(Offset p) async {
    final boundary = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final img = await boundary.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = img.width, h = img.height;
    img.dispose();
    if (data == null) return;
    final x = p.dx.round().clamp(0, w - 1), y = p.dy.round().clamp(0, h - 1);
    final i = (y * w + x) * 4;
    if (data.getUint8(i + 3) == 0) return;
    setState(() => _color = Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)));
    _toast('اتاخد اللون');
  }

  // ---------- تصدير ----------
  Future<void> _export() async {
    final boundary = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    setState(() => _selectedId = null);
    await WidgetsBinding.instance.endOfFrame;
    final img = await boundary.toImage(pixelRatio: 1); // المستند معمول بمقاسه الحقيقي، فده المقاس الكامل
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (png == null) return;
    final name = 'tagseed-design-${DateTime.now().millisecondsSinceEpoch}.png';
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(png.buffer.asUint8List(), mimeType: 'image/png', name: name)],
      fileNameOverrides: [name],
      downloadFallbackEnabled: true,
    ));
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
  }

  Future<String?> _askText({required String title, required String initial}) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true, maxLines: 4, minLines: 1),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('تمام')),
        ],
      ),
    );
  }

  // ---------- تعديل الطبقة المحددة ----------
  Future<void> _crop(EditorLayer l) async {
    final img = l.image!;
    final old = l.crop ?? Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final r = await Navigator.of(context).push<Rect>(MaterialPageRoute(builder: (_) => CropScreen(image: img, initial: old)));
    if (r == null || r == old) return;
    _edit(() {
      // الجزء اللي فضل يفضل في نفس مكانه في المستند
      final newCenterLocal = r.center - old.topLeft;
      l.center = l.toDoc(newCenterLocal);
      for (final s in l.erase) {
        for (var i = 0; i < s.points.length; i++) {
          s.points[i] -= r.topLeft - old.topLeft;
        }
      }
      l.crop = r;
      l.size = r.size;
    });
  }

  void _fitDocToLayer(EditorLayer l) {
    final pts = l.corners;
    final minX = pts.map((p) => p.dx).reduce(math.min), minY = pts.map((p) => p.dy).reduce(math.min);
    final maxX = pts.map((p) => p.dx).reduce(math.max), maxY = pts.map((p) => p.dy).reduce(math.max);
    _edit(() {
      for (final o in _layers) {
        o.center -= Offset(minX, minY);
      }
      _doc = Size((maxX - minX).roundToDouble(), (maxY - minY).roundToDouble());
    });
  }

  void _arrange(EditorLayer l, int to) {
    final i = _layers.indexOf(l);
    final j = to.clamp(0, _layers.length - 1);
    if (i == j) return;
    _edit(() {
      _layers.removeAt(i);
      _layers.insert(j, l);
    });
  }

  // ---------- الواجهة ----------
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('استوديو الصور'),
        actions: [
          IconButton(tooltip: 'تراجع', onPressed: _undo.isEmpty ? null : _doUndo, icon: const Icon(Icons.undo_rounded), color: c.navInk),
          IconButton(tooltip: 'إعادة', onPressed: _redo.isEmpty ? null : _doRedo, icon: const Icon(Icons.redo_rounded), color: c.navInk),
          IconButton(tooltip: 'حفظ ومشاركة PNG', onPressed: _layers.isEmpty ? null : _export, icon: const Icon(Icons.ios_share_rounded), color: c.navInk),
          ThemeToggle(controller: widget.theme, color: c.navInk),
          const SizedBox(width: TagseedSpace.s1),
        ],
      ),
      body: SafeArea(
        top: false,
        child: wide
            ? Row(children: [
                _toolbar(vertical: true),
                Expanded(child: _canvas()),
                SizedBox(width: 340, child: _panel()),
              ])
            : Column(children: [
                Expanded(child: _canvas()),
                _toolbar(vertical: false),
                SizedBox(height: math.min(340, MediaQuery.sizeOf(context).height * .42), child: _panel()),
              ]),
      ),
    );
  }

  Widget _toolbar({required bool vertical}) {
    final c = context.colors;
    Widget mode(Tool t, IconData icon, String label) => IconButton(
          tooltip: label,
          isSelected: _tool == t,
          onPressed: () {
            setState(() {
              _tool = t;
              if (t == Tool.eraser) _eraseTarget = _selected ?? _layers.lastOrNull;
            });
            if (t == Tool.eraser) _tabs.animateTo(0);
          },
          style: IconButton.styleFrom(
            backgroundColor: _tool == t ? c.primary : null,
            foregroundColor: _tool == t ? c.onPrimary : c.ink,
          ),
          icon: Icon(icon),
        );
    Widget action(IconData icon, String label, VoidCallback onTap) =>
        IconButton(tooltip: label, onPressed: onTap, icon: Icon(icon), color: c.ink);
    final children = <Widget>[
      mode(Tool.move, Icons.open_with_rounded, 'تحريك وتحديد'),
      mode(Tool.hand, Icons.pan_tool_outlined, 'تحريك اللوحة وتكبيرها'),
      mode(Tool.brush, Icons.brush_outlined, 'فرشاة'),
      mode(Tool.eraser, Icons.auto_fix_normal_outlined, 'ممحاة'),
      mode(Tool.picker, Icons.colorize_outlined, 'قطّارة الألوان'),
      SizedBox(width: vertical ? 28 : 1, height: vertical ? 1 : 28, child: ColoredBox(color: c.borderSoft)),
      action(Icons.title_rounded, 'إضافة نص', _addText),
      action(Icons.add_photo_alternate_outlined, 'إضافة صورة', _pickImage),
      action(Icons.emoji_emotions_outlined, 'إكسسوارات وملصقات', () => _tabs.animateTo(2)),
      GestureDetector(
        onTap: () => _tabs.animateTo(0),
        child: Container(
          width: 32,
          height: 32,
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _color, shape: BoxShape.circle, border: Border.all(color: c.borderStrong, width: 2)),
        ),
      ),
    ];
    return Material(
      color: c.surface,
      child: vertical
          ? SizedBox(width: 64, child: SingleChildScrollView(child: Column(children: children)))
          : SizedBox(height: 56, child: ListView(scrollDirection: Axis.horizontal, children: children)),
    );
  }

  Widget _canvas() {
    final c = context.colors;
    return ColoredBox(
      color: c.surfaceSunken,
      child: LayoutBuilder(builder: (context, box) {
        _fit = math.max(0.01, math.min((box.maxWidth - 32) / _doc.width, (box.maxHeight - 32) / _doc.height));
        final viewScale = _fit * _view.value.getMaxScaleOnAxis();
        final hand = _tool == Tool.hand;
        return InteractiveViewer(
          transformationController: _view,
          panEnabled: hand,
          scaleEnabled: hand,
          minScale: 0.5,
          maxScale: 10,
          boundaryMargin: const EdgeInsets.all(400),
          onInteractionUpdate: (_) => setState(() {}),
          child: Center(
            child: SizedBox(
              width: _doc.width * _fit,
              height: _doc.height * _fit,
              child: FittedBox(
                child: SizedBox(
                  width: _doc.width,
                  height: _doc.height,
                  child: Stack(clipBehavior: Clip.none, children: [
                    if (_transparent) Positioned.fill(child: CustomPaint(painter: CheckerPainter())),
                    Positioned.fill(
                      child: RepaintBoundary(
                        key: _boundary,
                        child: ClipRect(
                          child: Stack(children: [
                            if (!_transparent) Positioned.fill(child: ColoredBox(color: _background)),
                            for (final l in _layers)
                              if (l.visible) LayerView(layer: l, version: _version),
                          ]),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: SelectionPainter(_tool == Tool.eraser ? _eraseTarget : _selected, c.accent, viewScale)),
                      ),
                    ),
                    if (!hand)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: _tool == Tool.picker ? (d) => _pickColorAt(d.localPosition) : null,
                          onScaleStart: _tool == Tool.picker ? null : _onStart,
                          onScaleUpdate: _tool == Tool.picker ? null : _onUpdate,
                          onScaleEnd: _tool == Tool.picker ? null : _onEnd,
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _panel() {
    final c = context.colors;
    return Material(
      color: c.surface,
      child: Column(children: [
        TabBar(
          controller: _tabs,
          labelColor: c.ink,
          unselectedLabelColor: c.inkMuted,
          indicatorColor: c.accent,
          tabs: [
            const Tab(text: 'الخصائص'),
            Tab(text: 'الطبقات (${_layers.length})'),
            const Tab(text: 'إكسسوارات'),
          ],
        ),
        Expanded(
          child: TabBarView(controller: _tabs, children: [_properties(), _layersList(), _stickersPanel()]),
        ),
      ]),
    );
  }

  // ---------- لوحة الخصائص ----------
  Widget _slider(String label, double value, double min, double max, ValueChanged<double> onChanged,
      {String unit = '', VoidCallback? onStart}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: TagseedSize.md))),
        Text('${value.round()}$unit', textDirection: TextDirection.ltr, style: TextStyle(color: context.colors.inkMuted, fontSize: TagseedSize.md)),
      ]),
      Slider(value: value.clamp(min, max), min: min, max: max, onChangeStart: (_) => (onStart ?? _record)(), onChanged: onChanged),
    ]);
  }

  Widget _chips(List<(String, VoidCallback, bool)> items) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (label, onTap, on) in items)
          ChoiceChip(label: Text(label), selected: on, onSelected: (_) => onTap(), showCheckmark: false),
      ]);

  Widget _section(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, TagseedSpace.s3, TagseedSpace.s4, TagseedSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontWeight: TagseedFont.bold, fontSize: TagseedSize.base)),
          const SizedBox(height: TagseedSpace.s2),
          ...children,
        ]),
      );

  Widget _colors(Color current, ValueChanged<Color> onPick) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final col in _palette)
          GestureDetector(
            onTap: () => onPick(col),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: col,
                shape: BoxShape.circle,
                border: Border.all(
                    color: col.toARGB32() == current.toARGB32() ? context.colors.focus : context.colors.borderSoft,
                    width: col.toARGB32() == current.toARGB32() ? 3 : 1.5),
              ),
            ),
          ),
      ]);

  Widget _properties() {
    final c = context.colors;
    final l = _selected;
    if (_tool == Tool.brush || _tool == Tool.eraser) {
      final et = _eraseTarget;
      return ListView(children: [
        _section(_tool == Tool.brush ? 'الفرشاة' : 'الممحاة', [
          _slider('الحجم', _brush, 2, 200, (v) => setState(() => _brush = v), unit: 'px', onStart: () {}),
          if (_tool == Tool.brush) ...[
            _slider('الشفافية', _brushOpacity * 100, 5, 100, (v) => setState(() => _brushOpacity = v / 100), unit: '%', onStart: () {}),
            _colors(_color, (col) => setState(() => _color = col)),
            const SizedBox(height: TagseedSpace.s2),
            Text('الرسم بيتعمل طبقة "رسم" جديدة، أو بيتضاف على طبقة الرسم المحددة.', style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
          ] else ...[
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'بتمسح من: '),
              TextSpan(text: et?.name ?? 'مفيش طبقة', style: const TextStyle(fontWeight: TagseedFont.bold)),
            ])),
            const SizedBox(height: TagseedSpace.s1),
            Text('الممحاة بتمسح من الطبقة دي بس. غيّرها من تبويب الطبقات.', style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
            if (et != null && et.erase.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: TagseedSpace.s2),
                child: OutlinedButton(onPressed: () => _edit(() => et.erase.clear()), child: const Text('رجّع الممسوح')),
              ),
          ],
        ]),
      ]);
    }
    if (l == null) {
      return ListView(children: [
        _section('المستند', [
          Text('${_doc.width.round()} × ${_doc.height.round()} px', textDirection: TextDirection.ltr, style: TextStyle(color: c.inkMuted)),
          const SizedBox(height: TagseedSpace.s2),
          _chips([
            for (final (label, w, h) in [('مربع 1080', 1080.0, 1080.0), ('ستوري', 1080.0, 1920.0), ('بوست عرضي', 1200.0, 630.0), ('A4', 1240.0, 1754.0)])
              (label, () => _edit(() => _doc = Size(w, h)), _doc == Size(w, h)),
          ]),
          const SizedBox(height: TagseedSpace.s3),
          const Text('الخلفية'),
          const SizedBox(height: TagseedSpace.s2),
          _colors(_transparent ? Colors.transparent : _background, (col) => _edit(() {
                _background = col;
                _transparent = false;
              })),
          const SizedBox(height: TagseedSpace.s2),
          _chips([('شفافة', () => _edit(() => _transparent = !_transparent), _transparent)]),
          const SizedBox(height: TagseedSpace.s3),
          Text('ضيف صورة من زرار الصورة، أو نص أو ملصق. أول صورة في مستند فاضي بتاخد المستند على مقاسها.',
              style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
        ]),
      ]);
    }
    final adj = l.adjust;
    return ListView(children: [
      _section(l.name, [
        _slider('الشفافية', l.opacity * 100, 0, 100, (v) => setState(() { l.opacity = v / 100; _version++; }), unit: '%'),
        _slider('الحجم', l.scale * 100, 2, 400, (v) => setState(() { l.scale = v / 100; _version++; }), unit: '%'),
        _slider('الدوران', l.rotation * 180 / math.pi, -180, 180, (v) => setState(() { l.rotation = v * math.pi / 180; _version++; }), unit: '°'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          OutlinedButton(onPressed: () => _edit(() => l.flipX = !l.flipX), child: const Text('قلب أفقي')),
          OutlinedButton(onPressed: () => _edit(() => l.flipY = !l.flipY), child: const Text('قلب رأسي')),
          OutlinedButton(onPressed: () => _edit(() => l.center = _docCenter), child: const Text('توسيط')),
          OutlinedButton(onPressed: () => _addLayer(l.duplicate(Offset(24 * _unit, 24 * _unit))), child: const Text('نسخة')),
          OutlinedButton(onPressed: () => _arrange(l, _layers.length - 1), child: const Text('للمقدمة')),
          OutlinedButton(onPressed: () => _arrange(l, 0), child: const Text('للخلفية')),
          OutlinedButton(onPressed: () => _edit(() => l.locked = !l.locked), child: Text(l.locked ? 'فك القفل' : 'قفل')),
          if (l.erase.isNotEmpty) OutlinedButton(onPressed: () => _edit(() => l.erase.clear()), child: const Text('رجّع الممسوح')),
          OutlinedButton(
            onPressed: l.locked ? null : () => _edit(() { _layers.remove(l); _selectedId = null; }),
            style: OutlinedButton.styleFrom(foregroundColor: c.danger, side: BorderSide(color: c.danger)),
            child: const Text('حذف'),
          ),
        ]),
      ]),
      if (l.kind == LayerKind.text)
        _section('النص', [
          OutlinedButton(
            onPressed: () async {
              final t = await _askText(title: 'تعديل النص', initial: l.text);
              if (t == null || t.trim().isEmpty) return;
              _edit(() {
                final k = l.size.height;
                l.text = t.trim();
                l.size = measureText(l.text, layerTextStyle(l));
                l.scale *= k / l.size.height;
              });
            },
            child: const Text('تعديل الكلام'),
          ),
          const SizedBox(height: TagseedSpace.s2),
          _colors(l.color, (col) => _edit(() => l.color = col)),
          const SizedBox(height: TagseedSpace.s2),
          _chips([('عريض', () => _edit(() { l.bold = !l.bold; l.size = measureText(l.text, layerTextStyle(l)); }), l.bold)]),
        ]),
      if (l.kind == LayerKind.frame)
        _section('الإطار', [
          _colors(l.color, (col) => _edit(() => l.color = col)),
          _slider('السُمك', l.thickness, 1, math.min(_doc.width, _doc.height) / 6, (v) => setState(() { l.thickness = v; _version++; })),
          _slider('استدارة الأركان', l.radius, 0, math.min(l.size.width, l.size.height) / 4, (v) => setState(() { l.radius = v; _version++; })),
        ]),
      if (l.kind == LayerKind.image)
        _section('تعديل الصورة', [
          Wrap(spacing: 6, runSpacing: 6, children: [
            FilledButton.tonal(onPressed: () => _crop(l), child: const Text('قص')),
            OutlinedButton(onPressed: () => _fitDocToLayer(l), child: const Text('المستند على مقاس الصورة')),
          ]),
          const SizedBox(height: TagseedSpace.s2),
          for (final (label, value, min, max, apply) in <(String, double, double, double, Adjust Function(double))>[
            ('السطوع', adj.brightness, -100, 100, (v) => adj.copyWith(brightness: v)),
            ('التباين', adj.contrast, -100, 100, (v) => adj.copyWith(contrast: v)),
            ('التشبّع', adj.saturation, -100, 100, (v) => adj.copyWith(saturation: v)),
            ('درجة اللون', adj.hue, -180, 180, (v) => adj.copyWith(hue: v)),
            ('تمويه', adj.blur, 0, 100, (v) => adj.copyWith(blur: v)),
          ])
            _slider(label, value, min, max, (v) => setState(() { l.adjust = apply(v); _version++; })),
          const Text('لوك جاهز', style: TextStyle(fontWeight: TagseedFont.semibold)),
          const SizedBox(height: TagseedSpace.s2),
          _chips([
            for (final e in lookNames.entries) (e.value, () => _edit(() => l.adjust = l.adjust.copyWith(look: e.key)), adj.look == e.key),
          ]),
          const SizedBox(height: TagseedSpace.s2),
          if (!adj.isNone) OutlinedButton(onPressed: () => _edit(() => l.adjust = const Adjust()), child: const Text('رجّع الصورة لأصلها')),
        ]),
    ]);
  }

  // ---------- الطبقات ----------
  Widget _layersList() {
    final c = context.colors;
    if (_layers.isEmpty) {
      return Center(child: Text('ضيف صورة أو نص أو ملصق للبدء.', style: TextStyle(color: c.inkMuted)));
    }
    final top = _layers.reversed.toList();
    return ListView(children: [
      for (final l in top)
        ListTile(
          dense: true,
          selected: l.id == _selectedId || (_tool == Tool.eraser && l == _eraseTarget),
          selectedTileColor: c.bg,
          onTap: () => setState(() {
            if (_tool == Tool.eraser) {
              _eraseTarget = l;
            } else {
              _selectedId = l.id;
              _tool = Tool.move;
            }
          }),
          onLongPress: () async {
            final n = await _askText(title: 'اسم الطبقة', initial: l.name);
            if (n != null && n.trim().isNotEmpty) _edit(() => l.name = n.trim());
          },
          leading: Icon(switch (l.kind) {
            LayerKind.image => Icons.image_outlined,
            LayerKind.text => Icons.title_rounded,
            LayerKind.sticker => Icons.auto_awesome_outlined,
            LayerKind.emoji => Icons.emoji_emotions_outlined,
            LayerKind.drawing => Icons.brush_outlined,
            LayerKind.frame => Icons.crop_square_rounded,
          }, color: l.visible ? c.ink : c.inkSubtle),
          title: Text(l.name + (l.erase.isNotEmpty ? ' ✎' : ''), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: l.visible ? c.ink : c.inkSubtle)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: l.visible ? 'إخفاء' : 'إظهار',
              visualDensity: VisualDensity.compact,
              onPressed: () => _edit(() => l.visible = !l.visible),
              icon: Icon(l.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
            ),
            IconButton(
              tooltip: l.locked ? 'فك القفل' : 'قفل',
              visualDensity: VisualDensity.compact,
              onPressed: () => _edit(() => l.locked = !l.locked),
              icon: Icon(l.locked ? Icons.lock_outline : Icons.lock_open_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'لقدّام',
              visualDensity: VisualDensity.compact,
              onPressed: () => _arrange(l, _layers.indexOf(l) + 1),
              icon: const Icon(Icons.arrow_upward_rounded, size: 20),
            ),
            IconButton(
              tooltip: 'لورا',
              visualDensity: VisualDensity.compact,
              onPressed: () => _arrange(l, _layers.indexOf(l) - 1),
              icon: const Icon(Icons.arrow_downward_rounded, size: 20),
            ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.all(TagseedSpace.s3),
        child: Text('فوق = قدّام. ضغطة طويلة على الطبقة علشان تغيّر اسمها.', style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
      ),
    ]);
  }

  // ---------- الإكسسوارات ----------
  Widget _stickersPanel() {
    final c = context.colors;
    Widget tile(Widget child, VoidCallback onTap, String label) => Tooltip(
          message: label,
          child: Material(
            color: c.surfaceRaised,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TagseedRadius.md), side: BorderSide(color: c.borderSoft)),
            child: InkWell(
              borderRadius: BorderRadius.circular(TagseedRadius.md),
              onTap: onTap,
              child: Padding(padding: const EdgeInsets.all(8), child: Center(child: child)),
            ),
          ),
        );
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(TagseedSpace.s3),
        child: SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'stickers', label: Text('رسومات')),
            ButtonSegment(value: 'emoji', label: Text('إيموجي')),
            ButtonSegment(value: 'frames', label: Text('إطارات')),
          ],
          selected: {_stickerTab},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _stickerTab = s.first),
        ),
      ),
      Expanded(
        child: switch (_stickerTab) {
          'emoji' => GridView.count(
              crossAxisCount: 6,
              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [for (final e in emojis) tile(Text(e, style: emojiStyle.copyWith(fontSize: 24)), () => _addEmoji(e), e)],
            ),
          'frames' => ListView(padding: const EdgeInsets.all(TagseedSpace.s3), children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (k, label) in [('thin', 'إطار رفيع'), ('thick', 'إطار عريض'), ('round', 'أركان مدورة'), ('inset', 'إطار داخلي')])
                  OutlinedButton(onPressed: () => _addFrame(k), child: Text(label)),
              ]),
              const SizedBox(height: TagseedSpace.s2),
              Text('الإطار بياخد اللون الحالي.', style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
            ]),
          _ => GridView.count(
              crossAxisCount: 4,
              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [for (final s in stickers) tile(SvgPicture.string(s.svg), () => _addSticker(s), s.name)],
            ),
        },
      ),
      Padding(
        padding: const EdgeInsets.all(TagseedSpace.s2),
        child: Text('كل إضافة طبقة لوحدها: حرّكها بإيدك، وكبّرها ولفّها بصباعين.', style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.sm)),
      ),
    ]);
  }
}
