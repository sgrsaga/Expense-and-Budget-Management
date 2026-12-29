import 'dart:io';

import 'package:budget_app/core/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the version shown in the app matches pubspec.yaml', () {
    final version = RegExp(r'^version: (.+)\+\d+$', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1);
    expect(appVersion, version);
  });
}
