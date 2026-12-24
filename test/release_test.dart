import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/main.dart';
import 'package:project_vortexq8/services/log_service.dart';

void main() {
  test('the app, pubspec.yaml and CHANGELOG.md have the same version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion+'));
    // Its newest entry
    final changelog = File('CHANGELOG.md').readAsStringSync();
    final entry = RegExp(r'^## \[(.+?)\]', multiLine: true);
    expect(entry.firstMatch(changelog)![1], appVersion);
  });

  test('copied logs say which version and system they come from', () {
    final log = LogService().init()..warn('Something', source: 'Test');
    final text = log.exportAll();
    expect(text, startsWith('$appName $appVersion\n'));
    expect(text, contains('System: ${Platform.operatingSystem}'));
    expect(text, endsWith('[WARN] (Test) Something'));
  });
}
