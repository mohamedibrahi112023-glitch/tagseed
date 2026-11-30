import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../editor/editor_screen.dart';
import '../media/voice.dart';
import '../settings.dart';
import '../theme/theme_mode.dart';
import 'account_screen.dart';
import 'chat_screen.dart';
import 'plans_screen.dart';
import 'settings_screen.dart';
import 'workspaces_screen.dart';

enum AppTab { home, chat, editor, account, settings }

/// هيكل التطبيق بعد الدخول: شريط تحت فيه الرئيسية، المحادثة، التحرير، الحساب، والإعدادات.
/// كل تبويب بيفضل محتفظ بحالته لما تتنقل بينهم.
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
  final Set<AppTab> _visited = {AppTab.home}; // التبويب بيتبني أول مرة يتفتح

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _speaker.stop();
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

  void _go(AppTab t) {
    if (t != AppTab.chat) _speaker.stop();
    // الأرقام والاسم ممكن يكونوا اتغيروا من المحادثة أو من الحساب
    if (t != _tab && t != AppTab.chat && t != AppTab.editor) _load();
    setState(() {
      _tab = t;
      _visited.add(t);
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
        body: IndexedStack(index: _tab.index, children: [for (final t in AppTab.values) _page(t)]),
        bottomNavigationBar: keyboard
            ? null
            : NavigationBar(
                selectedIndex: _tab.index,
                onDestinationSelected: (i) => _go(AppTab.values[i]),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'الرئيسية'),
                  NavigationDestination(
                      icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded), label: 'المحادثة'),
                  NavigationDestination(
                      icon: Icon(Icons.auto_fix_high_outlined), selectedIcon: Icon(Icons.auto_fix_high_rounded), label: 'التحرير'),
                  NavigationDestination(
                      icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'الحساب'),
                  NavigationDestination(
                      icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'الإعدادات'),
                ],
              ),
      ),
    );
  }
}
