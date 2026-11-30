import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../theme/theme_mode.dart';
import '../widgets/brand.dart';
import '../widgets/intent.dart';
import '../widgets/reply.dart';
import 'plans_screen.dart';
import '../editor/editor_screen.dart';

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
    required this.theme,
    required this.me,
    required this.workspace,
    required this.title,
    required this.spaces,
  });
  final Api api;
  final ThemeController theme;
  final Map<String, dynamic> me;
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
    _inputFocus.addListener(() => setState(() {})); // إطار خانة الكتابة بيتغيّر مع التركيز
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
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [ThemeToggle(controller: widget.theme, color: c.navInk), const SizedBox(width: TagseedSpace.s1)],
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
          Navigator.of(context)
            ..pop()
            ..pushReplacement(MaterialPageRoute(
              builder: (_) => ChatScreen(
                  api: widget.api, theme: widget.theme, me: widget.me,
                  workspace: ws['id'] as String, title: ws['title'] as String, spaces: widget.spaces),
            ));
        },
        onPlans: () {
          Navigator.of(context)
            ..pop()
            ..push(MaterialPageRoute(builder: (_) => PlansScreen(api: widget.api, theme: widget.theme, me: widget.me)));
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
                padding: EdgeInsets.fromLTRB(wide ? TagseedSpace.s4 : TagseedSpace.s2, 0,
                    wide ? TagseedSpace.s4 : TagseedSpace.s2, wide ? TagseedSpace.s4 : TagseedSpace.s2),
                child: Column(mainAxisSize: MainAxisSize.min, children: [_hint(context), _composer(context)]),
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
            ? UserBubble(msg: items[i])
            : Reply(
                msg: items[i],
                api: widget.api,
                onEditImage: (bytes, name) => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => EditorScreen(theme: widget.theme, initialImage: bytes, initialName: name))),
              ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.all(TagseedSpace.s6),
      children: [
        const SizedBox(height: TagseedSpace.s8),
        Center(child: Image.asset('assets/logo.png', width: 72)),
        const SizedBox(height: TagseedSpace.s4),
        Text(greeting(widget.me['display_name'] as String?),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: TagseedSize.s2xl, fontWeight: TagseedFont.bold)),
        const SizedBox(height: TagseedSpace.s2),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'إنت في '),
            TextSpan(text: widget.title, style: TextStyle(color: c.ink, fontWeight: TagseedFont.bold)),
            const TextSpan(text: '. اكتب سؤالك أو اطلب صورة.'),
          ]),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.inkSubtle),
        ),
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

  /// خانة الكتابة: كارت واحد بيصحى لما تركّز فيه، وزرار الإرسال بيظهر مع أول حرف
  Widget _composer(BuildContext context) {
    final c = context.colors;
    final canSend = _input.text.trim().isNotEmpty;
    final focused = _inputFocus.hasFocus;
    final circle = WidgetStatePropertyAll<OutlinedBorder>(const CircleBorder());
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
              style: const TextStyle(height: 1.6),
              decoration: const InputDecoration(
                hintText: 'اكتب رسالتك...',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 10),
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
                    : const SizedBox.shrink(key: ValueKey('idle')),
          ),
        ),
      ]),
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
            const Divider(height: TagseedSpace.s4),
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
              OutlinedButton(
                onPressed: onPlans,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.navInk,
                  side: BorderSide(color: c.navHover),
                  minimumSize: const Size(0, TagseedControl.min),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TagseedRadius.md)),
                  textStyle: const TextStyle(fontSize: TagseedSize.md, fontWeight: TagseedFont.regular),
                ),
                child: const Text('جرّب Pro: أقوى نموذج وصور أكتر'),
              ),
          ]),
        ),
      ),
    );
  }
}
