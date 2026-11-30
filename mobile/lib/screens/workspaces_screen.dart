import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../widgets/brand.dart';
import 'chat_screen.dart';

/// الشاشة الرئيسية: الحد المتبقي ومساحات العمل
class WorkspacesScreen extends StatefulWidget {
  const WorkspacesScreen({super.key, required this.api});
  final Api api;

  @override
  State<WorkspacesScreen> createState() => _WorkspacesScreenState();
}

class _WorkspacesScreenState extends State<WorkspacesScreen> {
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _spaces = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([widget.api.me(), widget.api.workspaces()]);
      if (!mounted) return;
      setState(() {
        _me = results[0] as Map<String, dynamic>;
        _spaces = results[1] as List<Map<String, dynamic>>;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _open(Map<String, dynamic> ws) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatScreen(api: widget.api, workspace: ws['id'] as String, title: ws['title'] as String, spaces: _spaces),
    ));
    _load(); // الحد المتبقي اتغيّر
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = _me;
    final left = me?['requests_left'];
    final name = (me?['display_name'] as String?)?.trim() ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Brand(size: 32, fontSize: TagseedSize.lg, color: c.navInk, center: false),
        actions: [
          TextButton(
            onPressed: widget.api.signOut,
            style: TextButton.styleFrom(foregroundColor: c.navInk),
            child: const Text('خروج'),
          ),
          const SizedBox(width: TagseedSpace.s2),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(TagseedSpace.s4),
          children: [
            Text(name.isEmpty ? 'اختار مساحة العمل' : 'أهلًا $name، اختار مساحة العمل',
                style: context.text.headlineSmall?.copyWith(fontWeight: TagseedFont.bold)),
            const SizedBox(height: TagseedSpace.s4),
            if (_error != null)
              Text(_error!, style: TextStyle(color: c.danger))
            else if (me == null)
              const Padding(padding: EdgeInsets.all(TagseedSpace.s8), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (left != null)
                Container(
                  padding: const EdgeInsets.all(TagseedSpace.s4),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.border, width: 2),
                    borderRadius: BorderRadius.circular(TagseedRadius.lg),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('طلباتك المتبقية النهارده: $left من ${me['daily_limit']}',
                        style: const TextStyle(fontWeight: TagseedFont.bold)),
                    const SizedBox(height: TagseedSpace.s1),
                    Text('الحد بيتجدد كل يوم، وبيتحسب عند كل طلب في أي مساحة.',
                        style: TextStyle(color: c.inkMuted, fontSize: TagseedSize.md)),
                  ]),
                ),
              const SizedBox(height: TagseedSpace.s4),
              for (final ws in _spaces) ...[
                _SpaceCard(ws: ws, onTap: () => _open(ws)),
                const SizedBox(height: TagseedSpace.s3),
              ],
            ],
          ],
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
      color: c.surface,
      borderRadius: BorderRadius.circular(TagseedRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(TagseedRadius.xl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TagseedSpace.s5),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ws['title'] as String, style: const TextStyle(fontSize: TagseedSize.lg, fontWeight: TagseedFont.bold)),
                const SizedBox(height: TagseedSpace.s1),
                Text(ws['desc'] as String, style: TextStyle(color: c.inkMuted)),
              ]),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 18, color: c.inkSubtle),
          ]),
        ),
      ),
    );
  }
}
