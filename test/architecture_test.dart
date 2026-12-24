import 'dart:io';

import 'package:manba_sdk/src/attribution/decision.dart';
import 'package:manba_sdk/src/core/version.dart';
import 'package:flutter_test/flutter_test.dart';

/// Firebase is temporary. These keep it replaceable, as in Nabd.
void main() {
  test('only the Firebase folder knows about Firebase', () {
    const home = 'lib/src/backend/firebase/';
    const chooser = 'lib/src/backend/connect.dart';
    final offenders = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.startsWith(home)) continue;
      for (final line in file.readAsLinesSync()) {
        if (!line.startsWith('import ') && !line.startsWith('export ')) {
          continue;
        }
        final firebase = line.contains(RegExp('package:(firebase|cloud_)'));
        final implementation = line.contains('firebase/') && path != chooser;
        if (firebase || implementation) offenders.add('$path: $line');
      }
    }

    expect(offenders, isEmpty);
  });

  test('the rules on the phone and on the server have the same version', () {
    expect(
      File('firebase/firestore.rules').readAsStringSync(),
      contains('d.rulesVersion in [1, $attributionRulesVersion]'),
    );
  });

  test('the version sent with events is the package version', () {
    expect(
      File('pubspec.yaml').readAsLinesSync(),
      contains('version: $manbaSdkVersion'),
    );
  });
}
