import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../widgets/brand.dart';
import '../widgets/reply.dart';

// بدايات جاهزة لكل مساحة (نفس الويب: frontend/src/App.jsx)
const _suggest = {
  'general': ['لخّصلي أهم أخبار الذكاء الاصطناعي الأسبوع ده', 'اكتبلي رسالة اعتذار مهذبة لعميل اتأخر طلبه', 'ارسملي صورة لمكتب هادي فيه نباتات وإضاءة الصبح'],
  'fashion': ['صمملي عباية سهرة كحلي بتطريز دهبي', 'إزاي أنسّق جاكيت جينز مع لبس رسمي؟', 'اقترحلي ألوان لمجموعة صيفية بطابع مصري'],
  'decor': ['صمملي ريسبشن صغير مودرن بألوان دافية', 'إزاي أوزّع الأثاث في أوضة نوم ٣ في ٤؟', 'ألوان حيطان تنفع مع أرضية خشب غامق'],
  'image-studio': ['شارع في القاهرة القديمة وقت المغرب، صورة واقعية', 'زجاجة عطر على رخام أبيض بإضاءة استوديو', 'قطة لابسة نضارة شمس على البحر'],
  'image-analysis': ['إيه اللي تقدر تحلله في صورة منتج؟', 'إزاي أصوّر منتج علشان يبان أحسن؟', 'إيه الفرق بين تحليل الصورة وتعديلها؟'],
  'code': ['راجع الكود ده وقولي فيه مشاكل إيه:', 'اشرحلي الفرق بين REST وGraphQL بمثال', 'صمملي قاعدة بيانات لمتجر أونلاين'],
  'research': ['إيه آخر الأرقام عن التجارة الإلكترونية في مصر؟', 'اكتبلي مخطط دراسة جدوى لكافيه صغير', 'قارنلي بين Flutter وReact Native في ٢٠٢٦'],
};

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.api, required this.workspace, required this.title, required this.spaces});
  final Api api;
  final String workspace;
  final String title;
  final List<Map<String, dynamic>> spaces;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _msgs = <Msg>[];
  List<Map<String, dynamic>> _convs = [];
  String? _cid;
  bool _busy = false;
  String? _error;
  Completer<void>? _stop;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _loadConvs();
  }

  @override
  void dispose() {
    _stop?.complete();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadConvs() async {
    try {
      final list = await widget.api.conversations(widget.workspace);
      if (mounted) setState(() => _convs = list);
    } on ApiException catch (_) {}
  }

  Future<void> _open(String id) async {
    Navigator.of(context).maybePop(); // يقفل القائمة
    _stop?.complete();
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

  void _fresh() {
    Navigator.of(context).maybePop();
    _stop?.complete();
    setState(() {
      _cid = null;
      _msgs.clear();
      _error = null;
    });
  }

  // القائمة مقلوبة (الأحدث تحت)، فالرجوع لأول القائمة = آخر رسالة
  void _toBottom() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: TagseedMotion.base, curve: Curves.easeOut);
  }

  Future<void> _send() async {
    final message = _input.text.trim();
    if (message.isEmpty || _busy) return;
    final prevCid = _cid;
    final reply = Msg(role: 'assistant', streaming: true);
    final stop = Completer<void>();
    setState(() {
      _input.clear();
      _busy = true;
      _error = null;
      _stop = stop;
      _msgs.addAll([Msg(role: 'user', content: message), reply]);
    });
    _toBottom();
    Map<String, dynamic>? done;
    try {
      await for (final e in widget.api.streamChat(
          message: message, workspace: widget.workspace, conversationId: _cid, stop: stop.future)) {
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
        _error = e.dailyLimit ? 'خلصت طلبات النهارده. الحد بيتجدد بكرة.' : e.message;
      });
    }
    if (mounted) setState(() => _busy = false);
    _stop = null;
  }

  void _stopReply() => _stop?.isCompleted == false ? _stop!.complete() : null;

  void _useSuggestion(String s) {
    _input.text = s;
    _input.selection = TextSelection.collapsed(offset: s.length);
    _inputFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wide = MediaQuery.sizeOf(context).width >= TagseedLayout.narrow;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis)),
      drawer: _Sidebar(
        spaces: widget.spaces,
        current: widget.workspace,
        convs: _convs,
        cid: _cid,
        onNew: _fresh,
        onOpen: _open,
        onSpace: (ws) {
          Navigator.of(context)
            ..pop()
            ..pushReplacement(MaterialPageRoute(
              builder: (_) => ChatScreen(api: widget.api, workspace: ws['id'] as String, title: ws['title'] as String, spaces: widget.spaces),
            ));
        },
        onHome: () => Navigator.of(context)
          ..pop()
          ..pop(),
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
              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4),
              child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: c.danger)),
            ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: TagseedLayout.reading),
              child: Padding(
                padding: EdgeInsets.all(wide ? TagseedSpace.s4 : TagseedSpace.s3),
                child: _composer(context),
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
      itemBuilder: (_, i) => items[i].isUser ? UserBubble(msg: items[i]) : Reply(msg: items[i], api: widget.api),
    );
  }

  Widget _empty(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.all(TagseedSpace.s6),
      children: [
        const SizedBox(height: TagseedSpace.s8),
        Center(child: Image.asset('assets/logo.png', width: 80)),
        const SizedBox(height: TagseedSpace.s3),
        Text(widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: TagseedSize.s2xl, fontWeight: TagseedFont.bold)),
        const SizedBox(height: TagseedSpace.s1),
        Text('اكتب سؤالك أو اطلب صورة، والمساعد هيدوّر على النت لو محتاج.',
            textAlign: TextAlign.center, style: TextStyle(color: c.inkSubtle)),
        const SizedBox(height: TagseedSpace.s6),
        for (final s in _suggest[widget.workspace] ?? const <String>[])
          Padding(
            padding: const EdgeInsets.only(bottom: TagseedSpace.s2),
            child: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TagseedRadius.md),
                side: BorderSide(color: c.borderSoft),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(TagseedRadius.md),
                onTap: () => _useSuggestion(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4, vertical: TagseedSpace.s3),
                  child: Text(s),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _composer(BuildContext context) {
    final c = context.colors;
    final canSend = _input.text.trim().isNotEmpty;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: Focus(
          // Enter يبعت، وShift+Enter سطر جديد (للويب والكمبيوتر)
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
            textInputAction: TextInputAction.newline,
            decoration: const InputDecoration(hintText: 'اكتب رسالتك...'),
          ),
        ),
      ),
      const SizedBox(width: TagseedSpace.s2),
      SizedBox.square(
        dimension: TagseedControl.comfy,
        child: _busy
            ? IconButton.outlined(
                tooltip: 'إيقاف الرد',
                onPressed: _stopReply,
                style: IconButton.styleFrom(
                  side: BorderSide(color: c.borderStrong, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(Icons.stop_rounded, color: c.ink),
              )
            : IconButton.filled(
                tooltip: 'إرسال',
                onPressed: canSend ? _send : null,
                style: IconButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.onPrimary,
                  disabledBackgroundColor: c.primary.withValues(alpha: .4),
                  disabledForegroundColor: c.onPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                // arrow_forward بيتقلب لوحده في RTL فيشاور للشمال، اتجاه الكتابة
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
      ),
    ]);
  }
}

/// القائمة الجانبية: محادثة جديدة، الأقسام، والمحادثات
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.spaces,
    required this.current,
    required this.convs,
    required this.cid,
    required this.onNew,
    required this.onOpen,
    required this.onSpace,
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(TagseedSpace.s1, TagseedSpace.s4, TagseedSpace.s1, TagseedSpace.s1),
          child: Text(t, style: TextStyle(color: c.navHeading, fontWeight: TagseedFont.bold, fontSize: TagseedSize.sm)),
        );
    Widget item(String text, {required bool on, required VoidCallback onTap}) => Padding(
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
                child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.navInk)),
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
            FilledButton(
              onPressed: onNew,
              style: FilledButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
              child: const Text('+ محادثة جديدة'),
            ),
            Expanded(
              child: ListView(children: [
                heading('الأقسام'),
                for (final ws in spaces)
                  item(ws['title'] as String, on: ws['id'] == current, onTap: () => ws['id'] == current ? onNew() : onSpace(ws)),
                item('كل المساحات', on: false, onTap: onHome),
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
          ]),
        ),
      ),
    );
  }
}
