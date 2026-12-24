import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/main.dart';

void main() {
  test('the app, pubspec.yaml and CHANGELOG.md have the same version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion+'));
    // Its newest entry
    final changelog = File('CHANGELOG.md').readAsStringSync();
    final entry = RegExp(r'^## \[(.+?)\]', multiLine: true);
    expect(entry.firstMatch(changelog)![1], appVersion);
  });
}
