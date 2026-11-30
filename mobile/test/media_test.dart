import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tagseed/media/attachments.dart';

PendingFile file(String name, int size, [String? mime]) =>
    PendingFile(name: name, mime: mime ?? mimeFor(name), bytes: Uint8List(size));

void main() {
  test('file kinds follow the server rules', () {
    expect(kindOf(mimeFor('report.pdf'), 'report.pdf'), 'pdf');
    expect(kindOf(mimeFor('notes.md'), 'notes.md'), 'text');
    expect(kindOf(mimeFor('main.py'), 'main.py'), 'text');
    expect(kindOf('image/jpeg', 'x.jpg'), 'image');
    expect(kindOf('audio/wav', 'v.wav'), 'audio');
    expect(kindOf(mimeFor('movie.mp4'), 'movie.mp4'), isNull);
  });

  test('attachments are checked for type, count and size before sending', () {
    expect(checkFile(file('a.pdf', 1000), []), isNull);
    expect(checkFile(file('movie.mp4', 10), []), contains('مش مدعوم'));
    expect(checkFile(file('big.pdf', maxFileBytes + 1), []), contains('أكبر من'));
    expect(checkFile(file('f.txt', 10), List.generate(maxFiles, (i) => file('$i.txt', 10))), contains('أقصى'));
    expect(checkFile(file('b.pdf', 2 * 1024 * 1024), [file('a.pdf', 2 * 1024 * 1024)]), contains('مجموع'));
  });

  test('sent attachments keep their bytes for the bubble preview and encode as base64', () {
    final f = file('a.txt', 3);
    expect(f.toJson(), {'name': 'a.txt', 'mime': 'text/plain', 'data': 'AAAA'});
    expect(f.toBubble()['size'], 3);
  });
}
