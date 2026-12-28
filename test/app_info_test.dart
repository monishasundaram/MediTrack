import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/constants/app_info.dart';

void main() {
  test('app version shown in Settings matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(pubspec);
    expect(match?.group(1), appVersion);
  });
}
