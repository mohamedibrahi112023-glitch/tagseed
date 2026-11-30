import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../media/attachments.dart';
import '../media/voice.dart';
import '../settings.dart';
import '../theme/theme.dart';
import '../widgets/brand.dart';
import '../widgets/intent.dart';
import '../widgets/reply.dart';

// بدايات جاهزة لكل مساحة (نفس الويب: frontend/src/App.jsx)
const _suggest = {
  'general': ['لخّصلي أهم أخبار الذكاء الاصطناعي الأسبوع ده', 'اكتبلي رسالة اعتذار مهذبة لعميل اتأخر طلبه', 'ارسملي صورة لمكتب هادي فيه نباتات وإضاءة الصبح'],
  'fashion': ['صمملي عباية سهرة كحلي بتطريز دهبي', 'إزاي أنسّق جاكيت جينز مع لبس رسمي؟', 'اقترحلي ألوان لمجموعة صيفية بطابع مصري'],
  'decor': ['صمملي ريسبشن صغير مودرن بألوان دافية', 'إزاي أوزّع الأثاث في أوضة نوم ٣ في ٤؟', 'ألوان حيطان تنفع مع أرضية خشب غامق'],
  'image-studio': ['شارع في القاهرة القديمة وقت المغرب، صورة واقعية', 'زجاجة عطر على رخام أبيض بإضاءة استوديو', 'قطة لابسة نضارة شمس على البحر'],
  'image-analysis': ['إيه اللي تقدر تحلله في صورة منتج؟', 'إزاي أصوّر منتج علشان يبان أحسن؟', 'إيه الفرق بين تحليل الصورة وتعديلها؟'],
  'code': ['راجع الكود ده وقولي فيه مشاكل إيه:', 'اشرحلي الفرق بين REST و GraphQL بمثال', 'صمملي قاعدة بيانات لمتجر أونلاين'],
  'research': ['إيه آخر الأرقام عن التجارة الإلكترونية في مصر؟', 'اكتبلي مخطط دراسة جدوى لكافيه صغير', 'قارنلي بين Flutter و React Native في ٢٠٢٦'],
};

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.api,
    required this.prefs,
    required this.speaker,
    required this.me,
    required this.workspace,
    required this.title,
    required this.spaces,
    required this.onSpace,
    required this.onHome,
    required this.onPlans,
    required this.onEditImage,
  });
  final Api api;
  final AppPrefs prefs;
  final Speaker speaker;
  final Map<String, dynamic> me;
  final String workspace;
  final String title;
  final List<Map<String, dynamic>> spaces;
  final void Function(Map<String, dynamic> ws) onSpace;
  final VoidCallback onHome;
  final VoidCallback onPlans;
  final void Function(Uint8List bytes, String name) onEditImage;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _msgs = <Msg>[];
  final _files = <PendingFile>[];
  final _recorder = VoiceRecorder();
  List<Map<String, dynamic>> _convs = [];
  String? _cid;
  bool _busy = false;
  String? _error;
  Completer<void>? _stop;

  // التسجيل الصوتي
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;

  /// وضع المحادثة الصوتية: كل رد بيتقري، وبعده الميكروفون بيفتح لوحده
  bool _voiceMode = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _inputFocus.addListener(() => setState(() {})); // إطار خانة الكتابة بيتغيّر مع التركيز
    _loadConvs();
  }

  @override
  void dispose() {
    _stop?.complete();
    _recTimer?.cancel();
    if (_recording) _recorder.cancel();
    _recorder.dispose();
    widget.speaker.stop();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _loadConvs() async {
    try {
      final list = await widget.api.conversations(widget.workspace);
      if (mounted) setState(() => _convs = list);
    } on ApiException catch (_) {}
  }

  Future<void> _open(String id) async {
    Navigator.of(context).maybePop(); // يقفل القائمة
    _stop?.complete();
    widget.speaker.stop();
    setState(() {
      _cid = id;
      _msgs.clear();
      _error = null;
    });
    try {
      final list = await widget.api.messages(id);
      if (mounted) setState(() => _msgs.addAll(list.map(Msg.fromJson)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _fresh({bool closeDrawer = true}) {
    if (closeDrawer) Navigator.of(context).maybePop();
    _stop?.complete();
    widget.speaker.stop();
    setState(() {
      _cid = null;
      _msgs.clear();
      _files.clear();
      _error = null;
    });
  }

  // القائمة مقلوبة (الأحدث تحت)، فالرجوع لأول القائمة = آخر رسالة
  void _toBottom() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: TagseedMotion.base, curve: Curves.easeOut);
  }

  Future<void> _send() async {
    final message = _input.text.trim();
    if ((message.isEmpty && _files.isEmpty) || _busy) return;
    widget.speaker.stop();
    final files = List<PendingFile>.of(_files);
    final prevCid = _cid;
    final reply = Msg(role: 'assistant', streaming: true);
    final stop = Completer<void>();
    final sent = Msg(role: 'user', content: message, attachments: [for (final f in files) f.toBubble()]);
    setState(() {
      _input.clear();
      _files.clear();
      _busy = true;
      _error = null;
      _stop = stop;
      _msgs.addAll([sent, reply]);
    });
    _toBottom();
    Map<String, dynamic>? done;
    try {
      await for (final e in widget.api.streamChat(
          message: message,
          workspace: widget.workspace,
          conversationId: _cid,
          attachments: [for (final f in files) f.toJson()],
          stop: stop.future)) {
        if (!mounted) return;
        switch (e['type']) {
          case 'start':
            _cid = e['conversation_id'] as String;
          case 'delta':
            setState(() => reply.content += e['text'] as String);
          case 'step':
            setState(() => reply.upsertStep(e));
          case 'done':
            done = Map<String, dynamic>.from(e['data']);
          case 'error':
            throw ApiException(e['detail'] as String? ?? 'حصلت مشكلة، جرّب تاني');
        }
      }
      if (!mounted) return;
      final d = done;
      if (d != null) {
        setState(() {
          _cid = d['conversation_id'] as String;
          reply
            ..content = d['reply'] as String
            ..tier = d['tier'] as String?
            ..attachments = List<Map<String, dynamic>>.from(d['reply_attachments'] ?? const [])
            ..streaming = false;
        });
        _loadConvs();
        _afterReply(reply);
      } else if (stop.isCompleted) {
        // المستخدم وقف الرد: بيفضل ظاهر، بس الخادم مش بيحفظه
        setState(() {
          _cid = prevCid;
          reply
            ..streaming = false
            ..stopped = true
            ..steps.removeWhere((s) => s['status'] == 'running');
        });
      } else {
        throw ApiException('الاتصال اتقطع قبل ما الرد يكمل، جرّب تاني');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _cid = prevCid;
        _msgs.removeRange(_msgs.length - 2, _msgs.length);
        _input.text = message;
        _files.addAll(files);
        _error = e.dailyLimit ? 'خلصت طلبات النهارده. الحد بيتجدد بكرة.' : e.message;
      });
    }
    if (mounted) setState(() => _busy = false);
    _stop = null;
  }

  /// بعد الرد: يتقري لو القراءة التلقائية شغالة، وفي وضع المحادثة الصوتية الميكروفون يفتح تاني
  Future<void> _afterReply(Msg reply) async {
    final text = visibleText(reply.content);
    if (text.isEmpty || !(_voiceMode || widget.prefs.autoSpeak.value)) return;
    try {
      final finished = await widget.speaker.speak(text);
      if (finished && mounted && _voiceMode && !_busy && !_recording) _startRecording();
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  void _stopReply() => _stop?.isCompleted == false ? _stop!.complete() : null;

  void _useSuggestion(String s) {
    _input.text = s;
    _input.selection = TextSelection.collapsed(offset: s.length);
    _inputFocus.requestFocus();
  }

  // ---------- المرفقات ----------
  void _addFile(PendingFile f) {
    final problem = checkFile(f, _files);
    if (problem != null) return _toast(problem);
    setState(() => _files.add(f));
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      // مقاس معقول علشان الصورة تفضل تحت حد الخادم
      final x = await ImagePicker().pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 85);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      var name = x.name.isEmpty ? 'صورة.jpg' : x.name;
      var mime = x.mimeType ?? mimeFor(name);
      if (!mime.startsWith('image/')) {
        mime = 'image/jpeg';
        name = '$name.jpg';
      }
      _addFile(PendingFile(name: name, mime: mime, bytes: bytes));
    } on PlatformException {
      _toast(source == ImageSource.camera ? 'مش قادرين نفتح الكاميرا' : 'مش قادرين نفتح الصور');
    }
  }

  Future<void> _pickDocument() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: documentExtensions);
      for (final p in picked) {
        final bytes = await p.xFile.readAsBytes();
        _addFile(PendingFile(name: p.name, mime: mimeFor(p.name), bytes: bytes));
      }
    } on PlatformException {
      _toast('مش قادرين نفتح الملفات');
    }
  }

  void _attachMenu() {
    final c = context.colors;
    Widget option(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.accent.withValues(alpha: .25), borderRadius: BorderRadius.circular(TagseedRadius.md)),
            child: Icon(icon, color: c.ink),
          ),
          title: Text(title),
          subtitle: Text(sub),
          onTap: () {
            Navigator.of(context).pop();
            onTap();
          },
        );
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: TagseedSpace.s4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            option(Icons.photo_library_outlined, 'صورة من المعرض', 'للتحليل أو الوصف أو السؤال عنها', () => _pickImage(ImageSource.gallery)),
            option(Icons.photo_camera_outlined, 'صورة بالكاميرا', 'صوّر دلوقتي وابعت', () => _pickImage(ImageSource.camera)),
            option(Icons.description_outlined, 'مستند', 'PDF أو ملف نصي أو كود، حتى 3 ميجا', _pickDocument),
          ]),
        ),
      ),
    );
  }

  // ---------- الصوت ----------
  Future<void> _startRecording() async {
    if (_busy || _recording) return;
    widget.speaker.stop();
    FocusScope.of(context).unfocus();
    try {
      if (!await _recorder.start()) {
        _toast('محتاجين إذن الميكروفون علشان نسجّل. فعّله من إعدادات الجهاز.');
        return;
      }
    } catch (_) {
      _toast('مش قادرين نشغّل الميكروفون');
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _recording = true;
      _recSeconds = 0;
    });
    _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _recSeconds++);
      if (_recSeconds >= VoiceRecorder.maxDuration.inSeconds) _finishRecording();
    });
  }

  Future<void> _cancelRecording() async {
    _recTimer?.cancel();
    setState(() => _recording = false);
    await _recorder.cancel();
  }

  Future<void> _finishRecording() async {
    _recTimer?.cancel();
    final seconds = _recSeconds;
    setState(() => _recording = false);
    final bytes = await _recorder.stop();
    if (!mounted) return;
    if (bytes == null || seconds < 1) return _toast('التسجيل قصير أوي');
    final t = TimeOfDay.now();
    final name = 'رسالة صوتية ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}.wav';
    final f = PendingFile(name: name, mime: 'audio/wav', bytes: bytes, seconds: seconds);
    final problem = checkFile(f, _files);
    if (problem != null) return _toast(problem);
    setState(() => _files.add(f));
    _send(); // الرسالة الصوتية بتتبعت على طول، زي تطبيقات الشات
  }

  void _toggleVoiceMode() {
    setState(() => _voiceMode = !_voiceMode);
    if (!_voiceMode) {
      widget.speaker.stop();
      if (_recording) _cancelRecording();
    } else {
      _toast('وضع المحادثة الصوتية: اتكلم، والرد هيتقري لك وبعده الميكروفون يفتح تاني');
      _startRecording();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wide = MediaQuery.sizeOf(context).width >= TagseedLayout.narrow;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title, overflow: TextOverflow.ellipsis),
          if (_voiceMode)
            Text('محادثة صوتية', style: TextStyle(fontSize: TagseedSize.xs, color: c.navHeading, fontWeight: TagseedFont.semibold)),
        ]),
        actions: [
          IconButton(
            tooltip: _voiceMode ? 'إنهاء المحادثة الصوتية' : 'محادثة صوتية',
            onPressed: _toggleVoiceMode,
            style: _voiceMode ? IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent) : null,
            icon: Icon(_voiceMode ? Icons.headset_off_rounded : Icons.headset_mic_rounded),
          ),
          IconButton(tooltip: 'محادثة جديدة', onPressed: () => _fresh(closeDrawer: false), icon: const Icon(Icons.add_comment_rounded)),
          const SizedBox(width: TagseedSpace.s1),
        ],
      ),
      drawer: _Sidebar(
        spaces: widget.spaces,
        current: widget.workspace,
        convs: _convs,
        cid: _cid,
        isPro: widget.me['plan'] == 'pro',
        onNew: _fresh,
        onOpen: _open,
        onSpace: (ws) {
          Navigator.of(context).pop();
          widget.onSpace(ws);
        },
        onPlans: () {
          Navigator.of(context).pop();
          widget.onPlans();
        },
        onHome: () {
          Navigator.of(context).pop();
          widget.onHome();
        },
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: TagseedLayout.reading),
                child: _msgs.isEmpty ? _empty(context) : _feed(),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4, vertical: TagseedSpace.s1),
              child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: c.danger)),
            ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: TagseedLayout.reading),
              child: Padding(
                padding: EdgeInsets.fromLTRB(wide ? TagseedSpace.s4 : TagseedSpace.s2, 0,
                    wide ? TagseedSpace.s4 : TagseedSpace.s2, wide ? TagseedSpace.s4 : TagseedSpace.s2),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!_recording) _hint(context),
                  if (_files.isNotEmpty && !_recording) _pendingFiles(context),
                  _recording ? _recordingBar(context) : _composer(context),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _feed() {
    final items = _msgs.reversed.toList();
    return ListView.separated(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.all(TagseedSpace.s4),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: TagseedSpace.s4),
      itemBuilder: (_, i) => _Arrive(
        key: ObjectKey(items[i]),
        child: items[i].isUser
            ? UserBubble(msg: items[i], api: widget.api)
            : Reply(msg: items[i], api: widget.api, speaker: widget.speaker, onEditImage: widget.onEditImage),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.all(TagseedSpace.s6),
      children: [
        const SizedBox(height: TagseedSpace.s6),
        const Center(child: BrandMark(size: 72)),
        const SizedBox(height: TagseedSpace.s4),
        Text(greeting(widget.me['display_name'] as String?), textAlign: TextAlign.center, style: context.text.headlineMedium),
        const SizedBox(height: TagseedSpace.s2),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'إنت في '),
            TextSpan(text: widget.title, style: TextStyle(color: c.ink, fontWeight: TagseedFont.bold)),
            const TextSpan(text: '. اكتب، اتكلم، أو ارفع صورة أو ملف.'),
          ]),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.inkSubtle),
        ),
        const SizedBox(height: TagseedSpace.s6),
        for (final s in _suggest[widget.workspace] ?? const <String>[])
          Padding(
            padding: const EdgeInsets.only(bottom: TagseedSpace.s2),
            child: Material(
              color: c.surfaceRaised,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TagseedRadius.md),
                side: BorderSide(color: c.borderSoft),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(TagseedRadius.md),
                onTap: () => _useSuggestion(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 10),
                  child: Row(children: [
                    _IntentBadge(intent: guessIntent(s)),
                    const SizedBox(width: TagseedSpace.s3),
                    Expanded(child: Text(s)),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// تلميح فوق خانة الكتابة: الإيجنت غالبًا هيعمل إيه
  Widget _hint(BuildContext context) {
    final c = context.colors;
    final intent = _busy ? null : guessIntent(_input.text);
    return SizedBox(
      height: 30,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedSwitcher(
          duration: TagseedMotion.base,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: child),
          ),
          child: intent == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(intent),
                  margin: const EdgeInsetsDirectional.only(start: TagseedSpace.s2),
                  padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 3),
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(TagseedRadius.pill)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(intentIcon(intent), size: 16, color: intent == AskKind.image ? c.accent : c.success),
                    const SizedBox(width: 6),
                    Text(intentText[intent]!, style: TextStyle(fontSize: TagseedSize.sm, fontWeight: TagseedFont.semibold, color: c.ink)),
                  ]),
                ),
        ),
      ),
    );
  }

  /// المرفقات المختارة فوق خانة الكتابة، وكل واحد ليه زرار شيل
  Widget _pendingFiles(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: TagseedSpace.s2),
        itemCount: _files.length,
        separatorBuilder: (_, _) => const SizedBox(width: TagseedSpace.s2),
        itemBuilder: (_, i) {
          final f = _files[i];
          return Container(
            padding: const EdgeInsetsDirectional.only(start: 6, end: 2),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(TagseedRadius.md),
              border: Border.all(color: c.borderSoft),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(TagseedRadius.sm),
                child: SizedBox.square(
                  dimension: 40,
                  child: f.kind == 'image'
                      ? Image.memory(f.bytes, fit: BoxFit.cover)
                      : ColoredBox(color: c.accent.withValues(alpha: .25), child: Icon(kindIcon(f.kind), color: c.ink, size: 20)),
                ),
              ),
              const SizedBox(width: TagseedSpace.s2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: TagseedSize.sm, fontWeight: TagseedFont.semibold, height: 1.3)),
                  Text(fmtSize(f.size), style: TextStyle(fontSize: TagseedSize.xs, color: c.inkSubtle, height: 1.3)),
                ]),
              ),
              IconButton(
                tooltip: 'شيل',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _files.removeAt(i)),
                icon: Icon(Icons.close_rounded, size: 18, color: c.inkSubtle),
              ),
            ]),
          );
        },
      ),
    );
  }

  /// أثناء التسجيل: نقطة حمرا بتنبض، الوقت، وزرارين إلغاء وإرسال
  Widget _recordingBar(BuildContext context) {
    final c = context.colors;
    final left = VoiceRecorder.maxDuration.inSeconds - _recSeconds;
    final mm = (_recSeconds ~/ 60).toString();
    final ss = (_recSeconds % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.dangerLive, width: 2),
      ),
      child: Row(children: [
        IconButton(
          tooltip: 'إلغاء التسجيل',
          onPressed: _cancelRecording,
          icon: Icon(Icons.delete_outline_rounded, color: c.inkMuted),
        ),
        const SizedBox(width: TagseedSpace.s1),
        const _PulseDot(),
        const SizedBox(width: TagseedSpace.s2),
        Text('$mm:$ss', style: const TextStyle(fontWeight: TagseedFont.bold, fontSize: TagseedSize.lg, fontFeatures: [FontFeature.tabularFigures()])),
        const SizedBox(width: TagseedSpace.s2),
        Expanded(
          child: Text(left <= 10 ? 'باقي $left ثانية' : 'بيسجّل… دوس إرسال لما تخلص',
              overflow: TextOverflow.ellipsis, style: TextStyle(color: c.inkSubtle, fontSize: TagseedSize.sm)),
        ),
        IconButton(
          tooltip: 'إرسال الرسالة الصوتية',
          onPressed: _finishRecording,
          style: IconButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.onPrimary, shape: const CircleBorder()),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ]),
    );
  }

  /// خانة الكتابة: مرفقات على اليمين، والزرار على الشمال ميكروفون لحد ما تكتب، بعدها إرسال
  Widget _composer(BuildContext context) {
    final c = context.colors;
    final canSend = _input.text.trim().isNotEmpty || _files.isNotEmpty;
    final focused = _inputFocus.hasFocus;
    const circle = WidgetStatePropertyAll<OutlinedBorder>(CircleBorder());
    return AnimatedContainer(
      duration: TagseedMotion.base,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: focused ? c.focus : c.borderSoft, width: 2),
        boxShadow: focused ? [BoxShadow(color: c.accent.withValues(alpha: .28), spreadRadius: 4)] : const [],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        SizedBox.square(
          dimension: TagseedControl.min,
          child: IconButton(
            tooltip: 'إرفاق صورة أو مستند',
            onPressed: _busy ? null : _attachMenu,
            icon: Icon(Icons.add_circle_outline_rounded, color: c.inkMuted),
          ),
        ),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: widget.prefs.enterToSend,
            builder: (context, enterSends, _) => Focus(
              // Enter يبعت (لو مفعّل في الإعدادات، أو من كيبورد خارجي)، وShift+Enter سطر جديد
              onKeyEvent: (_, e) {
                if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
                  _send();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                minLines: 1,
                maxLines: 6,
                textInputAction: enterSends ? TextInputAction.send : TextInputAction.newline,
                onSubmitted: enterSends ? (_) => _send() : null,
                style: const TextStyle(height: 1.6),
                decoration: const InputDecoration(
                  hintText: 'اكتب رسالتك...',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: TagseedSpace.s2, vertical: 10),
                ),
              ),
            ),
          ),
        ),
        SizedBox.square(
          dimension: TagseedControl.min,
          child: AnimatedSwitcher(
            duration: TagseedMotion.base,
            transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
            child: _busy
                ? IconButton(
                    key: const ValueKey('stop'),
                    tooltip: 'إيقاف الرد',
                    onPressed: _stopReply,
                    style: ButtonStyle(shape: circle, backgroundColor: WidgetStatePropertyAll(c.surface)),
                    icon: Icon(Icons.stop_rounded, color: c.ink),
                  )
                : canSend
                    ? IconButton(
                        key: const ValueKey('send'),
                        tooltip: 'إرسال',
                        onPressed: _send,
                        style: ButtonStyle(
                          shape: circle,
                          backgroundColor: WidgetStatePropertyAll(c.primary),
                          foregroundColor: WidgetStatePropertyAll(c.onPrimary),
                        ),
                        // arrow_forward بيتقلب لوحده في RTL فيشاور للشمال، اتجاه الكتابة
                        icon: const Icon(Icons.arrow_forward_rounded),
                      )
                    : IconButton(
                        key: const ValueKey('mic'),
                        tooltip: 'رسالة صوتية',
                        onPressed: _startRecording,
                        style: ButtonStyle(
                          shape: circle,
                          backgroundColor: WidgetStatePropertyAll(c.accent.withValues(alpha: .3)),
                          foregroundColor: WidgetStatePropertyAll(c.ink),
                        ),
                        icon: const Icon(Icons.mic_rounded),
                      ),
          ),
        ),
      ]),
    );
  }
}

/// نقطة التسجيل الحمرا: بتنبض طول ما الميكروفون شغال
class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.dangerLive;
    return FadeTransition(
      opacity: Tween(begin: .35, end: 1.0).animate(_a),
      child: Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    );
  }
}

/// الرسالة الجديدة بتطلع بهدوء من تحت (ومن غير حركة لو الجهاز طالب كده)
class _Arrive extends StatelessWidget {
  const _Arrive({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: TagseedMotion.slow,
      curve: Curves.easeOut,
      builder: (_, t, c) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: c)),
      child: child,
    );
  }
}

class _IntentBadge extends StatelessWidget {
  const _IntentBadge({required this.intent});
  final AskKind? intent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (intent) {
      AskKind.image => (c.accent, c.onAccent),
      AskKind.search => (c.primary, c.onPrimary),
      _ => (c.bg, c.ink),
    };
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Icon(intentIcon(intent), size: 18, color: fg),
    );
  }
}

/// القائمة الجانبية: محادثة جديدة، الأقسام، والمحادثات
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.spaces,
    required this.current,
    required this.convs,
    required this.cid,
    required this.isPro,
    required this.onNew,
    required this.onOpen,
    required this.onSpace,
    required this.onPlans,
    required this.onHome,
  });
  final List<Map<String, dynamic>> spaces;
  final String current;
  final List<Map<String, dynamic>> convs;
  final String? cid;
  final VoidCallback onNew;
  final void Function(String id) onOpen;
  final void Function(Map<String, dynamic> ws) onSpace;
  final VoidCallback onHome;
  final bool isPro;
  final VoidCallback onPlans;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(TagseedSpace.s1, TagseedSpace.s4, TagseedSpace.s1, TagseedSpace.s1),
          child: Text(t, style: TextStyle(color: c.navHeading, fontWeight: TagseedFont.bold, fontSize: TagseedSize.sm)),
        );
    Widget item(String text, {IconData? icon, required bool on, required VoidCallback onTap}) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Material(
            color: on ? c.navHover : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              hoverColor: c.navHover,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 10),
                child: Row(children: [
                  if (icon != null) ...[Icon(icon, size: 20, color: c.navMuted), const SizedBox(width: TagseedSpace.s3)],
                  Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.navInk))),
                ]),
              ),
            ),
          ),
        );
    return Drawer(
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(TagseedSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Brand(color: c.navInk, center: false),
            const SizedBox(height: TagseedSpace.s3),
            FilledButton.icon(
              onPressed: onNew,
              style: FilledButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
              icon: const Icon(Icons.add_rounded),
              label: const Text('محادثة جديدة'),
            ),
            Expanded(
              child: ListView(children: [
                heading('الأقسام'),
                for (final ws in spaces)
                  item(ws['title'] as String,
                      icon: workspaceIcon(ws['id'] as String),
                      on: ws['id'] == current,
                      onTap: () => ws['id'] == current ? onNew() : onSpace(ws)),
                item('كل المساحات', icon: Icons.grid_view_rounded, on: false, onTap: onHome),
                heading('المحادثات'),
                if (convs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 6),
                    child: Text('لسه مفيش محادثات هنا.', style: TextStyle(color: c.navMuted)),
                  ),
                for (final conv in convs)
                  item(conv['title'] as String, on: conv['id'] == cid, onTap: () => onOpen(conv['id'] as String)),
              ]),
            ),
            Divider(height: TagseedSpace.s4, color: c.navHover),
            if (isPro)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 2),
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(TagseedRadius.pill)),
                  child: Text('Pro', style: TextStyle(color: c.onAccent, fontWeight: TagseedFont.bold)),
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: onPlans,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.navInk,
                  side: BorderSide(color: c.navHover),
                  minimumSize: const Size(0, TagseedControl.min),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TagseedRadius.md)),
                  textStyle: const TextStyle(fontSize: TagseedSize.md, fontWeight: TagseedFont.regular),
                ),
                icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                label: const Text('جرّب Pro: أقوى نموذج وصور أكتر'),
              ),
          ]),
        ),
      ),
    );
  }
}
