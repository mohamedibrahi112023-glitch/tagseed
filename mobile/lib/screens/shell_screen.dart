import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../editor/editor_screen.dart';
import '../media/voice.dart';
import '../settings.dart';
import '../theme/theme_mode.dart';
import '../widgets/diamond_nav.dart';
import 'account_screen.dart';
import 'chat_screen.dart';
import 'plans_screen.dart';
import 'settings_screen.dart';
import 'workspaces_screen.dart';
import '../theme/theme.dart';

enum AppTab { home, chat, editor, account, settings }

/// هيكل التطبيق بعد الدخول: شريط تحت فيه الرئيسية، المحادثة، التحرير، الحساب، والإعدادات.
/// كل تبويب بيفضل محتفظ بحالته لما تتنقل بينهم، وتقدر تتنقل بالسحب يمين وشمال (ما عدا التحرير،
/// لأن السحب هناك بيرسم على الصورة).

const _navItems = [
  DiamondNavItem(icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, label: 'الرئيسية'),
  DiamondNavItem(icon: Icons.chat_bubble_outline_rounded, selectedIcon: Icons.chat_bubble_rounded, label: 'المحادثة'),
  DiamondNavItem(icon: Icons.auto_fix_high_outlined, selectedIcon: Icons.auto_fix_high_rounded, label: 'التحرير'),
  DiamondNavItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: 'الحساب'),
  DiamondNavItem(icon: Icons.settings_outlined, selectedIcon: Icons.settings_rounded, label: 'الإعدادات'),
];
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, required this.api, required this.theme, required this.prefs});
  final Api api;
  final ThemeController theme;
  final AppPrefs prefs;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  late final Speaker _speaker = Speaker(widget.api);
  AppTab _tab = AppTab.home;
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _spaces = [];
  String? _error;
  String? _workspace; // مساحة تبويب المحادثة
  // التبويب بيتبني أول مرة يتفتح أو يبقى جنب المفتوح (علشان يبان وانت بتسحب)
  final Set<AppTab> _visited = {AppTab.home, AppTab.chat};
  final _pages = PageController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _speaker.stop();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([widget.api.me(), widget.api.workspaces()]);
      if (!mounted) return;
      setState(() {
        _me = results[0] as Map<String, dynamic>;
        _spaces = results[1] as List<Map<String, dynamic>>;
        _error = null;
        final home = _me!['home_ws'] as String? ?? '';
        _workspace ??= _spaces.any((w) => w['id'] == home) ? home : 'general';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// فتح تبويب من الشريط أو من زرار: الصفحة بتتحرك، و_onPage بيظبط الباقي
  void _go(AppTab t) {
    if (!_pages.hasClients || t == _tab) return;
    setState(() => _visited.add(t)); // يتبني قبل ما يظهر
    if ((t.index - _tab.index).abs() == 1) {
      _pages.animateToPage(t.index, duration: TagseedMotion.base, curve: Curves.easeOutCubic);
    } else {
      _pages.jumpToPage(t.index); // تبويب بعيد: من غير ما نعدّي على اللي في النص
    }
  }

  /// اتغيّر التبويب (بالسحب أو بالشريط)
  void _onPage(int i) {
    final t = AppTab.values[i];
    if (t != AppTab.chat) _speaker.stop();
    // الأرقام والاسم ممكن يكونوا اتغيروا من المحادثة أو من الحساب
    if (t != _tab && t != AppTab.chat && t != AppTab.editor) _load();
    setState(() {
      _tab = t;
      _visited.add(t);
      if (i > 0) _visited.add(AppTab.values[i - 1]);
      if (i < AppTab.values.length - 1) _visited.add(AppTab.values[i + 1]);
    });
  }

  void _openSpace(Map<String, dynamic> ws) {
    setState(() => _workspace = ws['id'] as String);
    _go(AppTab.chat);
  }

  Future<void> _openPlans() async {
    final me = _me;
    if (me == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlansScreen(api: widget.api, theme: widget.theme, me: me)));
    _load(); // ممكن يكون طلب Pro
  }

  void _editImage(Uint8List bytes, String name) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditorScreen(theme: widget.theme, initialImage: bytes, initialName: name)));

  Widget _page(AppTab t) {
    if (!_visited.contains(t)) return const SizedBox.shrink();
    final me = _me;
    switch (t) {
      case AppTab.home:
        return WorkspacesScreen(
          me: me,
          spaces: _spaces,
          error: _error,
          onRefresh: _load,
          onSpace: _openSpace,
          onEditor: () => _go(AppTab.editor),
          onPlans: _openPlans,
        );
      case AppTab.chat:
        final ws = _spaces.where((w) => w['id'] == _workspace).firstOrNull;
        if (me == null || ws == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('المحادثة')),
            body: Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator()),
          );
        }
        return ChatScreen(
          key: ValueKey(ws['id']), // مساحة جديدة = محادثة جديدة
          api: widget.api,
          prefs: widget.prefs,
          speaker: _speaker,
          me: me,
          workspace: ws['id'] as String,
          title: ws['title'] as String,
          spaces: _spaces,
          onSpace: _openSpace,
          onHome: () => _go(AppTab.home),
          onPlans: _openPlans,
          onEditImage: _editImage,
        );
      case AppTab.editor:
        return EditorScreen(theme: widget.theme);
      case AppTab.account:
        return AccountScreen(api: widget.api, me: me, onChanged: _load, onPlans: _openPlans);
      case AppTab.settings:
        return SettingsScreen(
            api: widget.api, theme: widget.theme, prefs: widget.prefs, me: me, spaces: _spaces, onChanged: _load);
    }
  }

  @override
  Widget build(BuildContext context) {
    // الكيبورد مفتوح؟ الشريط بيستخبى علشان خانة الكتابة تاخد المساحة
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(AppTab.home); // زرار الرجوع بيرجّع للرئيسية الأول
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false, // كل تبويب بيتعامل مع الكيبورد بنفسه
        body: PageView(
          controller: _pages,
          onPageChanged: _onPage,
          // في التحرير السحب بيرسم/بيحرّك الطبقات، فالتنقل من هناك بالشريط بس
          physics: _tab == AppTab.editor ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
          children: [for (final t in AppTab.values) _KeepAlive(child: _page(t))],
        ),
        bottomNavigationBar: keyboard
            ? null
            : DiamondNavBar(items: _navItems, selected: _tab.index, onSelect: (i) => _go(AppTab.values[i])),
      ),
    );
  }
}

/// الصفحة بتفضل محتفظة بحالتها (المحادثة، الصورة اللي بتتعدّل) حتى لو بعدت عنها بالسحب
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
