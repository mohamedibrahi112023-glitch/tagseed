import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../theme/theme_mode.dart';

/// مجاني و Pro. الدفع لسه مش متربط، فـ"عايز Pro" بيسجّل الطلب ونبلّغه بعدين.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key, required this.api, required this.theme, required this.me});
  final Api api;
  final ThemeController theme;
  final Map<String, dynamic> me;

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  List<Map<String, dynamic>> _plans = [];
  late bool _waiting = widget.me['pro_interest'] == true;
  bool _busy = false;
  String? _error;

  bool get _isPro => widget.me['plan'] == 'pro';

  @override
  void initState() {
    super.initState();
    widget.api.plans().then((p) {
      if (mounted) setState(() => _plans = p);
    }).catchError((_) {
      if (mounted) setState(() => _error = 'مش قادرين نحمّل الخطط دلوقتي، جرّب تاني');
    });
  }

  Future<void> _wantPro() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.requestPro();
      if (mounted) setState(() => _waiting = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الخطط'),
        actions: [ThemeToggle(controller: widget.theme, color: c.navInk), const SizedBox(width: TagseedSpace.s2)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(TagseedSpace.s5),
        children: [
          Text.rich(
            const TextSpan(children: [
              TextSpan(text: 'Tagseed مجاني، ولو محتاج أكتر فيه '),
              TextSpan(text: '\u2068Pro\u2069'), // عزل اتجاه الكلمة الإنجليزي جوه الجملة العربي
            ]),
            style: context.text.headlineSmall?.copyWith(fontWeight: TagseedFont.bold, height: TagseedLeading.tight),
          ),
          const SizedBox(height: TagseedSpace.s3),
          Text('كل حاجة متاحة مجانًا من غير عداد. Pro للي بيشتغل كل يوم ومحتاج أقوى نموذج وصور أكتر.',
              style: TextStyle(color: c.inkMuted, height: TagseedLeading.body)),
          if (_error != null) ...[
            const SizedBox(height: TagseedSpace.s3),
            Text(_error!, style: TextStyle(color: c.danger)),
          ],
          const SizedBox(height: TagseedSpace.s6),
          for (final p in _plans) ...[
            _PlanCard(plan: p, cta: _cta(p)),
            const SizedBox(height: TagseedSpace.s4),
          ],
          if (_plans.isEmpty && _error == null) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }

  Widget? _cta(Map<String, dynamic> p) {
    final c = context.colors;
    final current = Text('خطتك الحالية', style: TextStyle(color: c.inkMuted, fontWeight: TagseedFont.bold));
    if (p['id'] == 'free') return _isPro ? null : current;
    if (_isPro) return current;
    if (_waiting) {
      return Text('سجّلنا طلبك. هنبلّغك أول ما الاشتراك يتاح.',
          style: TextStyle(color: c.success, fontWeight: TagseedFont.semibold));
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton(onPressed: _busy ? null : _wantPro, child: Text(_busy ? 'لحظة…' : 'عايز Pro')),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.cta});
  final Map<String, dynamic> plan;
  final Widget? cta;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final featured = plan['id'] == 'pro';
    final price = plan['price'] as String? ?? '';
    return Container(
      padding: const EdgeInsets.all(TagseedSpace.s6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(TagseedRadius.xl),
        border: Border.all(color: featured ? c.accent : Colors.transparent, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(plan['name'] as String, style: const TextStyle(fontSize: TagseedSize.xl, fontWeight: TagseedFont.bold)),
        const SizedBox(height: TagseedSpace.s2),
        if (plan['id'] == 'free')
          Text.rich(TextSpan(children: [
            const TextSpan(text: '0 ', style: TextStyle(fontSize: TagseedSize.s3xl, fontWeight: TagseedFont.bold)),
            TextSpan(text: 'جنيه، على طول', style: TextStyle(color: c.inkMuted)),
          ]))
        else
          Text(price.isEmpty ? 'السعر هيتعلن قريب' : '$price ${plan['period']}', style: TextStyle(color: c.inkMuted)),
        const SizedBox(height: TagseedSpace.s4),
        for (final f in List<String>.from(plan['features'] as List))
          Padding(
            padding: const EdgeInsets.only(bottom: TagseedSpace.s2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(Icons.check_rounded, size: 18, color: c.success),
              ),
              const SizedBox(width: TagseedSpace.s2),
              Expanded(child: Text(f, style: const TextStyle(height: 1.6))),
            ]),
          ),
        if (cta != null) ...[const SizedBox(height: TagseedSpace.s3), cta!],
      ]),
    );
  }
}
