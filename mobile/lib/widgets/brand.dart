import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// اللوجو لوحده. دايمًا على خلفية كريمي علشان يبان في الوضعين.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .08),
        decoration: BoxDecoration(color: TagseedColors.light.bg, borderRadius: BorderRadius.circular(size * .25)),
        child: Image.asset('assets/logo.png', fit: BoxFit.contain),
      );
}

/// اللوجو والاسم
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
        BrandMark(size: size),
        const SizedBox(width: TagseedSpace.s3),
        Text('Tagseed', style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}

/// أيقونة كل مساحة عمل، نفس الترتيب في الرئيسية والقائمة الجانبية
IconData workspaceIcon(String id) => switch (id) {
      'general' => Icons.auto_awesome_rounded,
      'fashion' => Icons.checkroom_rounded,
      'decor' => Icons.chair_outlined,
      'image-studio' => Icons.photo_camera_outlined,
      'image-analysis' => Icons.image_search_rounded,
      'code' => Icons.code_rounded,
      'research' => Icons.menu_book_rounded,
      _ => Icons.chat_bubble_outline_rounded,
    };
