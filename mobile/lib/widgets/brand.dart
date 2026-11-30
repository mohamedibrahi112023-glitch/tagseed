import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// اللوجو والاسم. اللوجو دايمًا على خلفية كريمي علشان يبان في الوضعين.
class Brand extends StatelessWidget {
  const Brand({super.key, this.size = 40, this.fontSize = TagseedSize.xl, this.color, this.center = true});
  final double size;
  final double fontSize;
  final Color? color;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * .08),
          decoration: BoxDecoration(color: TagseedColors.light.bg, borderRadius: BorderRadius.circular(size * .25)),
          child: Image.asset('assets/logo.png', fit: BoxFit.contain),
        ),
        const SizedBox(width: TagseedSpace.s3),
        Text('Tagseed', style: TextStyle(fontSize: fontSize, fontWeight: TagseedFont.bold, color: color)),
      ],
    );
  }
}
