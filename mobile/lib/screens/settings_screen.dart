import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api.dart';
import '../settings.dart';
import '../theme/theme.dart';
import '../theme/theme_mode.dart';
import '../widgets/brand.dart';
import '../widgets/section.dart';

const appVersion = '1.1.0';
const siteUrl = 'https://tagseed-deploy.vercel.app';

/// الإعدادات: المظهر، المحادثة والصوت، المساحة الافتراضية، والبيانات
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.api,
    required this.theme,
    required this.prefs,
    required this.me,
    required this.spaces,
    required this.onChanged,
  });
  final Api api;
  final ThemeController theme;
  final AppPrefs prefs;
  final Map<String, dynamic>? me;
  final List<Map<String, dynamic>> spaces;
  final Future<void> Function() onChanged;

  Future<void> _pickHome(BuildContext context) async {
    final c = context.colors;
    final current = me?['home_ws'] as String? ?? '';
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, 0, TagseedSpace.s4, TagseedSpace.s2),
            child: Text('تبويب المحادثة يفتح على', style: context.text.titleMedium),
          ),
          for (final ws in spaces)
            ListTile(
              leading: Icon(workspaceIcon(ws['id'] as String)),
              title: Text(ws['title'] as String),
              trailing: ws['id'] == (current.isEmpty ? 'general' : current) ? Icon(Icons.check_rounded, color: c.primary) : null,
              onTap: () => Navigator.pop(ctx, ws['id'] as String),
            ),
        ]),
      ),
    );
    if (v == null || v == current) return;
    try {
      await api.updateProfile(homeWs: v);
      await onChanged();
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  Future<void> _clear(BuildContext context) async {
    final ok = await confirm(context,
        title: 'مسح كل المحادثات',
        body: 'هتتمسح كل المحادثات والصور والمرفقات في كل المساحات، ومش هينفع نرجّعها.',
        action: 'امسح الكل',
        danger: true);
    if (!ok) return;
    try {
      final n = await api.clearConversations();
      await onChanged();
      if (context.mounted) toast(context, n == 0 ? 'مكانش فيه محادثات' : 'اتمسحت $n محادثة');
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final home = me?['home_ws'] as String? ?? '';
    final homeTitle = spaces.firstWhere((w) => w['id'] == (home.isEmpty ? 'general' : home),
        orElse: () => const {'title': 'TagSeed AI'})['title'] as String;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(TagseedSpace.s4, TagseedSpace.s5, TagseedSpace.s4, TagseedSpace.s8),
        children: [
          Section(title: 'المظهر', children: [
            Padding(
              padding: const EdgeInsets.all(TagseedSpace.s4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const RowIcon(Icons.palette_outlined),
                  const SizedBox(width: TagseedSpace.s4),
                  Text('الوضع', style: context.text.titleSmall),
                ]),
                const SizedBox(height: TagseedSpace.s3),
                ValueListenableBuilder(
                  valueListenable: theme,
                  builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('فاتح')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('داكن')),
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.phone_android_rounded), label: Text('تلقائي')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => theme.set(s.first),
                  ),
                ),
              ]),
            ),
          ]),
          Section(title: 'المحادثة والصوت', children: [
            ValueListenableBuilder(
              valueListenable: prefs.autoSpeak,
              builder: (context, on, _) => SwitchListTile(
                secondary: const RowIcon(Icons.record_voice_over_outlined),
                title: const Text('اقرأ الردود بصوت تلقائيًا'),
                subtitle: const Text('كل رد يتقري أول ما يخلص. ممكن توقفه من زرار «إيقاف»'),
                value: on,
                onChanged: (v) => prefs.autoSpeak.value = v,
              ),
            ),
            ValueListenableBuilder(
              valueListenable: prefs.enterToSend,
              builder: (context, on, _) => SwitchListTile(
                secondary: const RowIcon(Icons.keyboard_return_rounded),
                title: const Text('زرار Enter يبعت الرسالة'),
                subtitle: const Text('لو مقفول، Enter بيعمل سطر جديد'),
                value: on,
                onChanged: (v) => prefs.enterToSend.value = v,
              ),
            ),
            ListTile(
              leading: const RowIcon(Icons.home_work_outlined),
              title: const Text('المساحة الافتراضية'),
              subtitle: Text('تبويب المحادثة يفتح على: $homeTitle'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: me == null ? null : () => _pickHome(context),
            ),
          ]),
          Section(title: 'البيانات', children: [
            ListTile(
              leading: const RowIcon(Icons.delete_sweep_outlined, danger: true),
              title: Text('مسح كل المحادثات', style: TextStyle(color: c.danger)),
              subtitle: Text('عندك ${me?['conversations'] ?? 0} محادثة محفوظة'),
              onTap: me == null ? null : () => _clear(context),
            ),
          ]),
          Section(title: 'عن التطبيق', children: [
            ListTile(
              leading: const RowIcon(Icons.language_rounded),
              title: const Text('افتح Tagseed على الويب'),
              subtitle: const Text('tagseed-deploy.vercel.app', textDirection: TextDirection.ltr),
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
              onTap: () => launchUrl(Uri.parse(siteUrl), mode: LaunchMode.externalApplication),
            ),
            const ListTile(
              leading: RowIcon(Icons.info_outline_rounded),
              title: Text('الإصدار'),
              subtitle: Text(appVersion),
            ),
          ]),
          const SizedBox(height: TagseedSpace.s4),
          Center(child: Opacity(opacity: .7, child: Brand(size: 28, fontSize: TagseedSize.base, color: c.inkSubtle))),
        ],
      ),
    );
  }
}
