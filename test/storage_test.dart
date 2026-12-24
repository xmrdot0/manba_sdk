import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manba_sdk/src/core/storage.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('manba'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('remembers between launches', () {
    FileStorage.open(folder)
      ..write('a', '1')
      ..write('b', 'مصدر')
      ..write('a', null);
    final next = FileStorage.open(folder);
    expect(next.read('a'), isNull);
    expect(next.read('b'), 'مصدر');
  });

  test('a damaged file starts over instead of failing', () {
    File('${folder.path}/state.json').writeAsStringSync('{"a": ');
    final storage = FileStorage.open(folder);
    expect(storage.read('a'), isNull);
    storage.write('a', '1');
    expect(FileStorage.open(folder).read('a'), '1');
  });
}
