import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class DiamondNavItem {
  const DiamondNavItem({required this.icon, required this.selectedIcon, required this.label});
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// الشريط اللي تحت: أصغر من شريط Material (56 بدل 80)، التبويب المختار عليه معيّن واسمه بيظهر تحته،
/// والباقي أيقونات بس.
class DiamondNavBar extends StatelessWidget {
  const DiamondNavBar({super.key, required this.items, required this.selected, required this.onSelect});
  final List<DiamondNavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  static const double height = 56;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(color: c.surfaceRaised, border: Border(top: BorderSide(color: c.borderSoft))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(child: _Item(item: items[i], selected: i == selected, onTap: () => onSelect(i))),
          ]),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.selected, required this.onTap});
  final DiamondNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox.square(
              dimension: 34,
              child: Stack(alignment: Alignment.center, children: [
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: TagseedMotion.base,
                  curve: Curves.easeOutBack,
                  child: Container(
                    decoration: ShapeDecoration(color: c.accent, shape: const DiamondBorder()),
                  ),
                ),
                Icon(selected ? item.selectedIcon : item.icon, size: 20, color: selected ? c.onAccent : c.inkSubtle),
              ]),
            ),
            AnimatedOpacity(
              opacity: selected ? 1 : 0,
              duration: TagseedMotion.base,
              child: Text(item.label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(fontSize: TagseedSize.xs, fontWeight: TagseedFont.bold, color: c.ink, height: 1.2)),
            ),
          ]),
        ),
      ),
    );
  }
}
