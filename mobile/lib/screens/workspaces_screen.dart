import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/brand.dart';
import '../widgets/intent.dart';

/// الرئيسية: تحية، اختصارات سريعة، ومساحات العمل في شبكة
class WorkspacesScreen extends StatelessWidget {
  const WorkspacesScreen({
    super.key,
    required this.me,
    required this.spaces,
    required this.error,
    required this.onRefresh,
    required this.onSpace,
    required this.onEditor,
    required this.onPlans,
  });
  final Map<String, dynamic>? me;
  final List<Map<String, dynamic>> spaces;
  final String? error;
  final Future<void> Function() onRefresh;
  final void Function(Map<String, dynamic> ws) onSpace;
  final VoidCallback onEditor;
  final VoidCallback onPlans;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = this.me;
    final isPro = me?['plan'] == 'pro';
    final wide = MediaQuery.sizeOf(context).width >= TagseedLayout.narrow;
    return Scaffold(
      appBar: AppBar(
        title: Brand(size: 32, fontSize: TagseedSize.lg, color: c.navInk, center: false),
        actions: [
          if (me != null)
            isPro
                ? const _ProBadge()
                : TextButton.icon(
                    onPressed: onPlans,
                    style: TextButton.styleFrom(foregroundColor: c.navInk),
                    icon: const Icon(Icons.workspace_premium_rounded, size: 20),
                    label: const Text('جرّب Pro'),
                  ),
          const SizedBox(width: TagseedSpace.s2),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, TagseedSpace.s5, TagseedSpace.s4, TagseedSpace.s8),
          children: [
            Text(greeting(me?['display_name'] as String?), style: context.text.headlineMedium),
            const SizedBox(height: TagseedSpace.s1),
            Text('هتشتغل على إيه النهارده؟', style: context.text.bodyLarge?.copyWith(color: c.inkMuted)),
            const SizedBox(height: TagseedSpace.s5),
            if (error != null)
              _ErrorCard(text: error!, onRetry: onRefresh)
            else if (me == null)
              const Padding(padding: EdgeInsets.all(TagseedSpace.s8), child: Center(child: CircularProgressIndicator()))
            else ...[
              Row(children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.chat_rounded,
                    title: 'محادثة جديدة',
                    subtitle: 'اسأل، ابحث، أو ارسم',
                    filled: true,
                    onTap: () => onSpace(spaces.firstWhere((w) => w['id'] == 'general', orElse: () => spaces.first)),
                  ),
                ),
                const SizedBox(width: TagseedSpace.s3),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.auto_fix_high_rounded,
                    title: 'استوديو الصور',
                    subtitle: 'طبقات، قص، فلاتر',
                    onTap: onEditor,
                  ),
                ),
              ]),
              const SizedBox(height: TagseedSpace.s6),
              Text('مساحات العمل', style: context.text.titleMedium),
              const SizedBox(height: TagseedSpace.s3),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: spaces.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 3 : 2,
                  mainAxisSpacing: TagseedSpace.s3,
                  crossAxisSpacing: TagseedSpace.s3,
                  mainAxisExtent: 172,
                ),
                itemBuilder: (_, i) => _SpaceCard(ws: spaces[i], onTap: () => onSpace(spaces[i])),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 2),
      decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(TagseedRadius.pill)),
      child: Text('Pro', style: TextStyle(color: c.onAccent, fontWeight: TagseedFont.bold)),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.title, required this.subtitle, required this.onTap, this.filled = false});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = filled ? c.onPrimary : c.ink;
    return Material(
      color: filled ? c.primary : c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TagseedRadius.xl),
        side: filled ? BorderSide.none : BorderSide(color: c.borderSoft),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(TagseedRadius.xl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TagseedSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: filled ? c.accent : c.primary, size: 28),
            const SizedBox(height: TagseedSpace.s3),
            Text(title, style: TextStyle(color: fg, fontWeight: TagseedFont.bold, fontSize: TagseedSize.base)),
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: filled ? c.onPrimary.withValues(alpha: .75) : c.inkSubtle, fontSize: TagseedSize.sm)),
          ]),
        ),
      ),
    );
  }
}

class _SpaceCard extends StatelessWidget {
  const _SpaceCard({required this.ws, required this.onTap});
  final Map<String, dynamic> ws;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TagseedRadius.lg),
        side: BorderSide(color: c.borderSoft),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(TagseedRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TagseedSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.accent.withValues(alpha: .28), borderRadius: BorderRadius.circular(TagseedRadius.md)),
              child: Icon(workspaceIcon(ws['id'] as String), color: c.primary, size: 22),
            ),
            const SizedBox(height: TagseedSpace.s3),
            Text(ws['title'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: TagseedSize.base, fontWeight: TagseedFont.bold, height: 1.35)),
            const SizedBox(height: 2),
            Expanded(
              child: Text(ws['desc'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.inkSubtle, fontSize: TagseedSize.sm, height: 1.45)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.text, required this.onRetry});
  final String text;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(TagseedSpace.s4),
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(TagseedRadius.lg)),
      child: Column(children: [
        Icon(Icons.wifi_off_rounded, color: c.danger, size: 32),
        const SizedBox(height: TagseedSpace.s2),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: c.danger)),
        const SizedBox(height: TagseedSpace.s3),
        OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('جرّب تاني')),
      ]),
    );
  }
}
