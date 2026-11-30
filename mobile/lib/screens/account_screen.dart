import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../widgets/section.dart';

// لازم تطابق ROLES في backend/main.py و frontend/src/profile.js
const roles = {
  'student': 'طالب / طالبة',
  'designer': 'مصمم / مصممة',
  'developer': 'مبرمج / مبرمجة',
  'creator': 'صانع محتوى',
  'researcher': 'باحث / باحثة',
  'business': 'صاحب مشروع',
  'other': 'أخرى',
};

const countries = [
  'مصر', 'السعودية', 'الإمارات', 'الكويت', 'قطر', 'البحرين', 'عُمان', 'الأردن', 'فلسطين', 'لبنان', 'سوريا',
  'العراق', 'اليمن', 'السودان', 'ليبيا', 'تونس', 'الجزائر', 'المغرب', 'موريتانيا', 'الصومال', 'جيبوتي', 'جزر القمر', 'أخرى',
];

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// صفحة الحساب: الملف الشخصي، الخطة، والأمان
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.api, required this.me, required this.onChanged, required this.onPlans});
  final Api api;
  final Map<String, dynamic>? me;
  final Future<void> Function() onChanged;
  final VoidCallback onPlans;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _saving = false;

  Future<void> _save({String? name, String? role, String? country}) async {
    setState(() => _saving = true);
    try {
      await widget.api.updateProfile(name: name, role: role, country: country);
      await widget.onChanged();
      if (mounted) toast(context, 'اتحفظ');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _editName(String current) async {
    final ctl = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الاسم'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'اسمك زي ما تحب نناديك'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('حفظ')),
        ],
      ),
    );
    ctl.dispose();
    if (name != null && name.trim().isNotEmpty && name.trim() != current) _save(name: name.trim());
  }

  Future<void> _pick(String title, Map<String, String> options, String current, void Function(String) onPick) async {
    final c = context.colors;
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, 0, TagseedSpace.s4, TagseedSpace.s2),
              child: Text(title, style: context.text.titleMedium),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final e in options.entries)
                  ListTile(
                    title: Text(e.value),
                    trailing: e.key == current ? Icon(Icons.check_rounded, color: c.primary) : null,
                    onTap: () => Navigator.pop(ctx, e.key),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (v != null && v != current) onPick(v);
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('تغيير كلمة المرور'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
            const SizedBox(height: TagseedSpace.s3),
            TextField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة', helperText: '8 حروف على الأقل')),
            if (error != null) ...[
              const SizedBox(height: TagseedSpace.s2),
              Text(error!, style: TextStyle(color: context.colors.danger)),
            ],
          ]),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (next.text.length < 8) return setLocal(() => error = 'كلمة المرور الجديدة لازم تكون 8 حروف على الأقل');
                      setLocal(() => busy = true);
                      try {
                        await widget.api.changePassword(current.text, next.text);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) toast(context, 'اتغيّرت كلمة المرور، والأجهزة التانية خرجت من الحساب');
                      } on ApiException catch (e) {
                        setLocal(() {
                          busy = false;
                          error = e.message;
                        });
                      }
                    },
              child: const Text('تغيير'),
            ),
          ],
        ),
      ),
    );
    current.dispose();
    next.dispose();
  }

  Future<void> _signOut() async {
    if (await confirm(context, title: 'تسجيل الخروج', body: 'هتخرج من الحساب على الجهاز ده.', action: 'خروج')) {
      widget.api.signOut();
    }
  }

  Future<void> _deleteAccount() async {
    final pass = TextEditingController();
    String? error;
    var busy = false;
    final c = context.colors;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('حذف الحساب نهائيًا'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('هيتمسح الحساب وكل المحادثات والصور والمرفقات، ومش هينفع نرجّعهم. اكتب كلمة المرور للتأكيد.'),
            const SizedBox(height: TagseedSpace.s3),
            TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور')),
            if (error != null) ...[
              const SizedBox(height: TagseedSpace.s2),
              Text(error!, style: TextStyle(color: c.danger)),
            ],
          ]),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: c.onDanger),
              onPressed: busy
                  ? null
                  : () async {
                      setLocal(() => busy = true);
                      try {
                        await widget.api.deleteAccount(pass.text);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } on ApiException catch (e) {
                        setLocal(() {
                          busy = false;
                          error = e.message;
                        });
                      }
                    },
              child: const Text('احذف الحساب'),
            ),
          ],
        ),
      ),
    );
    pass.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = widget.me;
    if (me == null) {
      return Scaffold(appBar: AppBar(title: const Text('الحساب')), body: const Center(child: CircularProgressIndicator()));
    }
    final name = (me['display_name'] as String? ?? '').trim();
    final email = me['email'] as String? ?? '';
    final isPro = me['plan'] == 'pro';
    final role = me['role'] as String? ?? '';
    final country = me['country'] as String? ?? '';
    final created = DateTime.fromMillisecondsSinceEpoch(((me['created'] as num? ?? 0) * 1000).round());
    final initial = (name.isNotEmpty ? name : email).characters.first.toUpperCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الحساب'),
        bottom: _saving ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, TagseedSpace.s5, TagseedSpace.s4, TagseedSpace.s8),
        children: [
          // الكارت الرئيسي
          Container(
            padding: const EdgeInsets.all(TagseedSpace.s5),
            decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(TagseedRadius.xl)),
            child: Column(children: [
              Row(children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: c.accent,
                  child: Text(initial, style: TextStyle(color: c.onAccent, fontSize: TagseedSize.s2xl, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: TagseedSpace.s4),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name.isEmpty ? 'من غير اسم' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.onPrimary, fontSize: TagseedSize.xl, fontWeight: TagseedFont.bold)),
                    Text(email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: c.onPrimary.withValues(alpha: .75), fontSize: TagseedSize.md)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: 2),
                  decoration: BoxDecoration(
                    color: isPro ? c.accent : c.onPrimary.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(TagseedRadius.pill),
                  ),
                  child: Text(isPro ? 'Pro' : 'مجاني',
                      style: TextStyle(color: isPro ? c.onAccent : c.onPrimary, fontWeight: TagseedFont.bold, fontSize: TagseedSize.sm)),
                ),
              ]),
              const SizedBox(height: TagseedSpace.s4),
              Row(children: [
                _Stat(value: '${me['conversations'] ?? 0}', label: 'محادثة'),
                Container(width: 1, height: 32, color: c.onPrimary.withValues(alpha: .2)),
                _Stat(value: '${_months[created.month - 1]} ${created.year}', label: 'عضو من'),
              ]),
            ]),
          ),
          const SizedBox(height: TagseedSpace.s6),
          Section(title: 'الملف الشخصي', children: [
            ListTile(
              leading: const RowIcon(Icons.badge_outlined),
              title: const Text('الاسم'),
              subtitle: Text(name.isEmpty ? 'ضيف اسمك' : name),
              trailing: const Icon(Icons.edit_outlined, size: 20),
              onTap: () => _editName(name),
            ),
            ListTile(
              leading: const RowIcon(Icons.work_outline_rounded),
              title: const Text('المجال'),
              subtitle: Text(roles[role] ?? 'اختار مجالك علشان الردود تناسبك'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _pick('مجالك', roles, role, (v) => _save(role: v)),
            ),
            ListTile(
              leading: const RowIcon(Icons.public_rounded),
              title: const Text('البلد'),
              subtitle: Text(country.isEmpty ? 'اختار بلدك' : country),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _pick('بلدك', {for (final x in countries) x: x}, country, (v) => _save(country: v)),
            ),
          ]),
          Section(title: 'الخطة', children: [
            ListTile(
              leading: const RowIcon(Icons.workspace_premium_rounded),
              title: Text(isPro ? 'إنت على خطة Pro' : 'الخطة المجانية'),
              subtitle: Text(isPro
                  ? 'أقوى نموذج في كل رد وصور أكتر كل يوم'
                  : me['pro_interest'] == true
                      ? 'إنت في قائمة انتظار Pro، هنبلّغك أول ما الدفع يتفتح'
                      : 'كل المساحات ببحث وصور، باستخدام يومي عادل'),
              trailing: isPro ? null : const Icon(Icons.chevron_right_rounded),
              onTap: isPro ? null : widget.onPlans,
            ),
          ]),
          Section(title: 'الأمان', children: [
            ListTile(
              leading: const RowIcon(Icons.lock_outline_rounded),
              title: const Text('تغيير كلمة المرور'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _changePassword,
            ),
            ListTile(
              leading: const RowIcon(Icons.logout_rounded),
              title: const Text('تسجيل الخروج'),
              onTap: _signOut,
            ),
            ListTile(
              leading: const RowIcon(Icons.delete_forever_outlined, danger: true),
              title: Text('حذف الحساب', style: TextStyle(color: c.danger)),
              subtitle: const Text('بيمسح كل حاجة نهائيًا'),
              onTap: _deleteAccount,
            ),
          ]),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Column(children: [
        Text(value, style: TextStyle(color: c.onPrimary, fontWeight: TagseedFont.bold, fontSize: TagseedSize.lg)),
        Text(label, style: TextStyle(color: c.onPrimary.withValues(alpha: .7), fontSize: TagseedSize.sm)),
      ]),
    );
  }
}
