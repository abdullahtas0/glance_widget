@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The templates `dart run glance_widget:setup` copies are a mirror of the
/// extension the example app builds and RunnerTests compiles. A template fixed
/// there and not here would ship the old bug to every new project.
///
/// Run `tool/sync_ios_templates.sh` from the repository root to fix a failure.
void main() {
  const source = '../glance_widget_ios/example/ios/GlanceWidgets';
  const mirror = 'lib/templates/ios/GlanceWidgets';

  Map<String, String> read(String dir, bool Function(String) keep) => {
    for (final f in Directory(dir).listSync().whereType<File>())
      if (keep(f.uri.pathSegments.last))
        f.uri.pathSegments.last: f.readAsStringSync(),
  };

  bool shipped(String name) =>
      name.endsWith('.swift') ||
      name == 'Info.plist' ||
      name == 'GlanceWidgets.entitlements';

  test(
    'lib/templates/ios matches the example extension',
    () {
      final expected = read(source, shipped);
      final actual = read(mirror, (_) => true);

      expect(actual.keys.toSet(), expected.keys.toSet());
      for (final name in expected.keys) {
        expect(
          actual[name],
          expected[name],
          reason: '$name differs; run tool/sync_ios_templates.sh',
        );
      }
    },
    skip: Directory(source).existsSync()
        ? false
        : 'needs the repository checkout',
  );
}
