import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api.dart';
import '../media/attachments.dart';
import '../media/voice.dart';
import '../theme/theme.dart';

const tierLabel = {'fast': 'سريع', 'balanced': 'متوازن', 'strong': 'قوي'};

// علامة الصورة بتظهر لحظيًا أثناء البث لو النموذج كتبها بنفسه، فبنخفيها
final _imageTag = RegExp(r'\[\[\s*IMAGE[\s\S]*?(\]\]|$)', caseSensitive: false);
String visibleText(String t) => t.replaceAll(_imageTag, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

/// رسالة في المحادثة (من المستخدم أو من المساعد)
class Msg {
  Msg({required this.role, this.content = '', List<Map<String, dynamic>>? steps, List<Map<String, dynamic>>? attachments,
      this.tier, this.streaming = false})
      : steps = steps ?? [],
        attachments = attachments ?? [];

  factory Msg.fromJson(Map<String, dynamic> j) => Msg(
        role: j['role'] as String,
        content: (j['content'] as String?) ?? '',
        attachments: List<Map<String, dynamic>>.from(j['attachments'] ?? const []),
      );

  final String role;
  String content;
  final List<Map<String, dynamic>> steps;
  List<Map<String, dynamic>> attachments;
  String? tier;
  bool streaming;
  bool stopped = false;

  bool get isUser => role == 'user';

  void upsertStep(Map<String, dynamic> s) {
    final i = steps.indexWhere((x) => x['id'] == s['id']);
    i < 0 ? steps.add(s) : steps[i] = {...steps[i], ...s};
  }
}

class UserBubble extends StatelessWidget {
  const UserBubble({super.key, required this.msg, this.api});
  final Msg msg;
  /// لعرض الصور المحفوظة على الخادم (المرفقات اللي ليها id)
  final Api? api;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (msg.attachments.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: msg.content.isEmpty ? 0 : TagseedSpace.s1),
              child: Wrap(spacing: TagseedSpace.s1, runSpacing: TagseedSpace.s1, children: [
                for (final a in msg.attachments) _SentFile(file: a, api: api),
              ]),
            ),
          if (msg.content.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4, vertical: TagseedSpace.s3),
              // فقاعة بأركان مقطوعة، والركن اللي جنب الحافة حاد (ذيل الفقاعة)
              decoration: ShapeDecoration(
                color: c.userBubble,
                shape: BeveledRectangleBorder(
                  borderRadius: const BorderRadiusDirectional.only(
                    topEnd: Radius.circular(Facet.md),
                    bottomStart: Radius.circular(Facet.md),
                    bottomEnd: Radius.circular(Facet.md),
                  ).resolve(Directionality.of(context)),
                ),
              ),
              child: SelectableText(msg.content,
                  style: TextStyle(color: c.onUserBubble, height: TagseedLeading.body, fontSize: TagseedSize.base)),
            ),
        ]),
      ),
    );
  }
}

/// مرفق في رسالة المستخدم: الصور بتظهر مصغّرة، والباقي كارت فيه الأيقونة والاسم
class _SentFile extends StatelessWidget {
  const _SentFile({required this.file, this.api});
  final Map<String, dynamic> file;
  final Api? api;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = file['name'] as String? ?? 'ملف';
    final mime = file['mime'] as String? ?? '';
    final kind = kindOf(mime, name);
    final local = file['bytes'] as Uint8List?;
    final id = file['id'] as String?;
    if (kind == 'image' && (local != null || (id != null && api != null))) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(TagseedRadius.md),
        child: SizedBox.square(
          dimension: 120,
          child: local != null
              ? Image.memory(local, fit: BoxFit.cover)
              : FutureBuilder(
                  future: api!.attachment(id!),
                  builder: (_, snap) => snap.hasData
                      ? Image.memory(snap.data!, fit: BoxFit.cover)
                      : ColoredBox(color: c.surfaceSunken, child: Icon(Icons.image_outlined, color: c.inkSubtle)),
                ),
        ),
      );
    }
    final size = file['size'] as int?;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: TagseedSpace.s2),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(TagseedRadius.md),
        border: Border.all(color: c.borderSoft),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(kindIcon(kind), size: 20, color: c.accent),
        const SizedBox(width: TagseedSpace.s2),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: TagseedFont.semibold, fontSize: TagseedSize.md)),
            if (size != null) Text(fmtSize(size), style: TextStyle(color: c.inkSubtle, fontSize: TagseedSize.xs)),
          ]),
        ),
      ]),
    );
  }
}

/// رد المساعد: خطوات الأدوات، الصور، النص (markdown)، وأزرار النسخ
class Reply extends StatelessWidget {
  const Reply({super.key, required this.msg, required this.api, this.onEditImage, this.speaker});
  final Msg msg;
  final Api api;
  /// زرار "استمع": قراءة الرد بصوت
  final Speaker? speaker;
  /// فتح الصورة في الاستوديو (بالبايتات واسم الملف)
  final void Function(Uint8List bytes, String name)? onEditImage;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = visibleText(msg.content);
    final waiting = msg.streaming && shown.isEmpty && !msg.steps.any((s) => s['status'] == 'running');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (msg.steps.isNotEmpty) Steps(steps: msg.steps),
        for (final a in msg.attachments)
          if ((a['mime'] as String? ?? '').startsWith('image/')) ...[
            _ReplyImage(api: api, id: a['id'] as String, name: a['name'] as String? ?? 'صورة', onEdit: onEditImage),
            const SizedBox(height: TagseedSpace.s2),
          ],
        if (shown.isNotEmpty) msg.streaming ? _StreamingProse(text: shown) : Prose(text: shown),
        if (waiting) const Typing(),
        if (!msg.streaming && (shown.isNotEmpty || msg.stopped))
          Padding(
            padding: const EdgeInsets.only(top: TagseedSpace.s2),
            child: Wrap(
              spacing: TagseedSpace.s2,
              runSpacing: TagseedSpace.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (msg.stopped) _Tag('اتوقف الرد، ومش هيتحفظ في المحادثة', color: c.inkSubtle),
                if (shown.isNotEmpty) _CopyButton(text: shown),
                if (shown.isNotEmpty && speaker != null) SpeakButton(speaker: speaker!, text: shown),
                if (msg.tier != null) _Tag('نموذج ${tierLabel[msg.tier] ?? msg.tier}', color: c.inkSubtle),
              ],
            ),
          ),
      ],
    );
  }
}

/// أثناء البث: مؤشر كتابة بيرمش ورا آخر كلمة (جوه النص نفسه علشان يمشي معاه)
class _StreamingProse extends StatefulWidget {
  const _StreamingProse({required this.text});
  final String text;

  @override
  State<_StreamingProse> createState() => _StreamingProseState();
}

class _StreamingProseState extends State<_StreamingProse> {
  late final Timer _blink = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() => _on = !_on));
  bool _on = true;

  @override
  void initState() {
    super.initState();
    _blink; // يبدأ الرمش
  }

  @override
  void dispose() {
    _blink.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return Prose(text: '${widget.text}${still || _on ? ' ▍' : ''}');
  }
}

class Prose extends StatelessWidget {
  const Prose({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // الستايل كله من التوكنز ومن غير fromTheme: حزمة الـ markdown لسه على flutter/material
    // والتطبيق على material_ui، فالاتنين مش بيشوفوا نفس الـ Theme
    final body = context.text.bodyLarge!.copyWith(fontSize: TagseedSize.base, height: TagseedLeading.body, color: c.ink);
    final heading = body.copyWith(fontWeight: TagseedFont.bold, height: TagseedLeading.tight);
    const mono = TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Consolas', 'Menlo', 'Courier']);
    return MarkdownBody(
      data: text,
      selectable: true,
      onTapLink: (_, href, _) {
        if (href != null) launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
      },
      styleSheet: MarkdownStyleSheet(
        p: body,
        listBullet: body,
        listIndent: TagseedSpace.s6,
        blockSpacing: TagseedSpace.s3,
        em: const TextStyle(fontStyle: FontStyle.italic),
        strong: const TextStyle(fontWeight: TagseedFont.bold),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        h1: heading.copyWith(fontSize: TagseedSize.xl),
        h2: heading.copyWith(fontSize: TagseedSize.lg),
        h3: heading,
        h4: heading,
        h5: heading,
        h6: heading,
        h1Padding: const EdgeInsets.only(top: TagseedSpace.s2),
        h2Padding: const EdgeInsets.only(top: TagseedSpace.s2),
        h3Padding: const EdgeInsets.only(top: TagseedSpace.s1),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: TagseedSpace.s2),
        a: body.copyWith(decoration: TextDecoration.underline, decorationColor: c.accent, decorationThickness: 2),
        code: mono.copyWith(fontSize: TagseedSize.md, color: c.ink, backgroundColor: c.surface),
        codeblockPadding: const EdgeInsets.all(TagseedSpace.s4),
        codeblockDecoration: BoxDecoration(color: c.surfaceSunken, borderRadius: BorderRadius.circular(TagseedRadius.md)),
        blockquote: body.copyWith(color: c.inkMuted),
        blockquoteDecoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: c.accent, width: 4))),
        blockquotePadding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4),
        tableBorder: TableBorder(horizontalInside: BorderSide(color: c.borderSoft)),
        tableHead: body.copyWith(fontWeight: TagseedFont.bold),
        tableBody: body.copyWith(fontSize: TagseedSize.md),
        horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: c.borderSoft))),
      ),
    );
  }
}

const _stepText = {
  'web_search': {'running': 'بيدوّر على', 'done': 'دوّر على', 'error': 'البحث ما اشتغلش'},
  'generate_image': {'running': 'بيرسم الصورة', 'done': 'الصورة جاهزة', 'error': 'الصورة ما اتعملتش'},
};

/// خطوات الإيجنت بالترتيب على خط وردي، زي الويب
class Steps extends StatelessWidget {
  const Steps({super.key, required this.steps});
  final List<Map<String, dynamic>> steps;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: TagseedSpace.s2),
      padding: const EdgeInsetsDirectional.only(start: TagseedSpace.s3),
      decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: c.accent, width: 3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in steps) ...[
            _StepLine(step: s),
            const SizedBox(height: TagseedSpace.s1),
          ],
        ],
      ),
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({required this.step});
  final Map<String, dynamic> step;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = step['status'] as String? ?? 'running';
    final label = step['label'] as String?;
    final text = '${_stepText[step['tool']]?[status] ?? step['tool']}${label != null && label.isNotEmpty ? ': $label' : ''}'
        '${status == 'running' ? '…' : ''}';
    final color = status == 'error' ? c.danger : c.inkMuted;
    final dot = switch (status) { 'done' => c.success, 'error' => c.danger, _ => c.accent };
    final sources = List<Map<String, dynamic>>.from(step['sources'] ?? const []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          status == 'running'
              ? SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 2, color: dot))
              : Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: TagseedSpace.s2),
          Flexible(child: Text(text, style: TextStyle(color: color, fontSize: TagseedSize.md))),
        ]),
        if (sources.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: TagseedSpace.s4, top: TagseedSpace.s1),
            child: Wrap(spacing: TagseedSpace.s2, runSpacing: TagseedSpace.s1, children: [
              for (final s in sources)
                ActionChip(
                  label: Text(s['title'] as String, overflow: TextOverflow.ellipsis),
                  labelStyle: TextStyle(fontSize: TagseedSize.sm, color: c.ink),
                  backgroundColor: c.surface,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => launchUrl(Uri.parse(s['url'] as String), mode: LaunchMode.externalApplication),
                ),
            ]),
          ),
      ],
    );
  }
}

class Typing extends StatefulWidget {
  const Typing({super.key});

  @override
  State<Typing> createState() => _TypingState();
}

class _TypingState extends State<Typing> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final still = MediaQuery.of(context).disableAnimations;
    return Semantics(
      label: 'بيكتب',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: TagseedSpace.s2),
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => Row(children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Opacity(
                  opacity: still ? .7 : .4 + .6 * (1 - ((_ctrl.value * 3 - i) % 3).clamp(0, 1)),
                  child: Container(width: 8, height: 8, decoration: BoxDecoration(color: c.inkSubtle, shape: BoxShape.circle)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _ReplyImage extends StatelessWidget {
  const _ReplyImage({required this.api, required this.id, required this.name, this.onEdit});
  final Api api;
  final String id;
  final String name;
  final void Function(Uint8List bytes, String name)? onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: FutureBuilder(
              future: api.attachment(id),
              builder: (_, snap) => snap.hasData
                  ? Stack(fit: StackFit.expand, children: [
                      Image.memory(snap.data!, fit: BoxFit.cover),
                      if (onEdit != null)
                        PositionedDirectional(
                          bottom: TagseedSpace.s2,
                          start: TagseedSpace.s2,
                          child: FilledButton.icon(
                            onPressed: () => onEdit!(snap.data!, name),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3),
                              textStyle: const TextStyle(fontSize: TagseedSize.sm, fontWeight: TagseedFont.semibold),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('تعديل في الاستوديو'),
                          ),
                        ),
                    ])
                  : ColoredBox(color: c.surface,
                      child: snap.hasError ? Center(child: Icon(Icons.broken_image_outlined, color: c.inkSubtle)) : null),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: TagseedSize.xs, color: color));
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.text});
  final String text;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return OutlinedButton.icon(
      icon: Icon(_copied ? Icons.check_rounded : Icons.content_copy_rounded, size: 16),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.text));
        setState(() => _copied = true);
        await Future.delayed(const Duration(milliseconds: 1500));
        if (mounted) setState(() => _copied = false);
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3),
        side: BorderSide(color: c.borderStrong),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: TagseedSize.sm, fontWeight: TagseedFont.regular),
      ),
      label: Text(_copied ? 'اتنسخ' : 'نسخ'),
    );
  }
}

/// زرار "استمع": بيحمّل الصوت ثم يشغّله، ودوسة تانية بتوقفه
class SpeakButton extends StatelessWidget {
  const SpeakButton({super.key, required this.speaker, required this.text});
  final Speaker speaker;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ValueListenableBuilder(
      valueListenable: speaker.now,
      builder: (context, now, _) {
        final state = now != null && now.$1 == text ? now.$2 : null;
        return OutlinedButton.icon(
          onPressed: () async {
            if (state != null) return speaker.stop();
            try {
              await speaker.speak(text);
            } on ApiException catch (e) {
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
          icon: state == SpeakState.loading
              ? SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.ink))
              : Icon(state == SpeakState.playing ? Icons.stop_rounded : Icons.volume_up_rounded, size: 16),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3),
            side: BorderSide(color: state != null ? c.accent : c.borderStrong),
            backgroundColor: state != null ? c.accent.withValues(alpha: .18) : null,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontSize: TagseedSize.sm, fontWeight: TagseedFont.regular),
          ),
          label: Text(switch (state) { SpeakState.loading => 'بيجهّز الصوت', SpeakState.playing => 'إيقاف', null => 'استمع' }),
        );
      },
    );
  }
}
