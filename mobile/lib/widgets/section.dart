import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// مجموعة إعدادات: عنوان صغير وكارت فيه الصفوف مفصولة بخطوط
class Section extends StatelessWidget {
  const Section({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: TagseedSpace.s5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: TagseedSpace.s2, bottom: TagseedSpace.s2),
          child: Text(title, style: context.text.labelMedium?.copyWith(color: c.inkSubtle)),
        ),
        Material(
          color: c.surfaceRaised,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TagseedRadius.lg),
            side: BorderSide(color: c.borderSoft),
          ),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: TagseedSpace.s4, endIndent: TagseedSpace.s4),
              children[i],
            ],
          ]),
        ),
      ]),
    );
  }
}

/// أيقونة الصف: مربع صغير ملوّن علشان الصفوف تتقري بسرعة
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, this.danger = false});
  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: danger ? c.danger.withValues(alpha: .12) : c.accent.withValues(alpha: .25),
        borderRadius: BorderRadius.circular(TagseedRadius.sm + 2),
      ),
      child: Icon(icon, size: 20, color: danger ? c.danger : c.ink),
    );
  }
}

/// حوار تأكيد. danger بيخلّي زرار التأكيد أحمر
Future<bool> confirm(BuildContext context,
    {required String title, required String body, required String action, bool danger = false}) async {
  final c = context.colors;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: danger ? FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: c.onDanger) : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
