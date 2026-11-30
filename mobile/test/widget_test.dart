import 'package:flutter_test/flutter_test.dart';
import 'package:tagseed/theme/theme.dart';
import 'package:tagseed/widgets/reply.dart';

void main() {
  test('image tags are hidden from replies, even while still streaming', () {
    expect(visibleText('اتفضل.\n[[IMAGE: a cup]]'), 'اتفضل.');
    expect(visibleText('جاري [[IMAGE: a cu'), 'جاري');
  });

  test('steps update in place by id', () {
    final m = Msg(role: 'assistant')
      ..upsertStep({'id': 'a', 'tool': 'web_search', 'status': 'running'})
      ..upsertStep({'id': 'a', 'status': 'done', 'sources': []});
    expect(m.steps, hasLength(1));
    expect(m.steps.first['status'], 'done');
    expect(m.steps.first['tool'], 'web_search');
  });

  test('tokens match the web design system', () {
    expect(TagseedColors.light.primary.toARGB32(), 0xFF28356E);
    expect(TagseedColors.dark.bg.toARGB32(), 0xFF131833);
    expect(TagseedControl.min, 44);
  });
}
