import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/src/setup/ios_setup.dart';
import 'package:glance_widget/src/setup/pbxproj.dart';

/// `dart run glance_widget:setup` against the project `flutter create` makes.
///
/// The fixture is an unmodified `flutter create` pbxproj and Info.plist. The
/// real proof is building the result with xcodebuild, which these cannot do;
/// what they pin is the shape of the edit and that a second run is a no-op.
void main() {
  final templates = Directory('lib/templates/ios');
  late Directory root;

  File file(String relative) => File('${root.path}/$relative');

  setUp(() {
    root = Directory.systemTemp.createTempSync('glance_setup');
    file('ios/Runner.xcodeproj/project.pbxproj')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        File('test/setup/fixtures/flutter_create.pbxproj').readAsStringSync(),
      );
    file('ios/Runner/Info.plist')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        File('test/setup/fixtures/Info.plist').readAsStringSync(),
      );
  });

  tearDown(() => root.deleteSync(recursive: true));

  PbxProject project() => PbxProject(
    file('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
  );

  Map<String, String> snapshot() => {
    for (final entity in root.listSync(recursive: true))
      if (entity is File) entity.path: entity.readAsStringSync(),
  };

  test('adds a WidgetKit extension target embedded in Runner', () {
    IosSetup(root: root, templates: templates).run();

    final pbx = project();
    final extension = pbx.targetNamed('GlanceWidgets');
    expect(extension, isNotNull);
    final target = pbx.object(extension!)!;
    expect(target['productType'], 'com.apple.product-type.app-extension');

    final runner = pbx.object(pbx.targetNamed('Runner')!)!;
    final dependencies = (runner['dependencies']! as List).map(
      (id) => pbx.object(id! as String)!['target'],
    );
    expect(dependencies, contains(extension));

    // Embedded before Flutter's Thin Binary script, or Xcode reports a cycle.
    final phases = (runner['buildPhases']! as List)
        .map((id) => pbx.object(id! as String)!['name'])
        .toList();
    expect(
      phases.indexOf('Embed Foundation Extensions'),
      lessThan(phases.indexOf('Thin Binary')),
    );
  });

  test('compiles every template in the extension', () {
    IosSetup(root: root, templates: templates).run();

    final pbx = project();
    final target = pbx.object(pbx.targetNamed('GlanceWidgets')!)!;
    final sources = (target['buildPhases']! as List)
        .map((id) => pbx.object(id! as String)!)
        .firstWhere((p) => p['isa'] == 'PBXSourcesBuildPhase');
    final compiled = (sources['files']! as List)
        .map((id) => pbx.object(id! as String)!['fileRef']! as String)
        .map((ref) => pbx.object(ref)!['path'])
        .toSet();
    final shipped = Directory('lib/templates/ios/GlanceWidgets')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.swift'))
        .toSet();

    expect(compiled, shipped);
    for (final name in shipped) {
      expect(file('ios/GlanceWidgets/$name').existsSync(), isTrue);
    }
  });

  test('names the same App Group everywhere, derived from the bundle id', () {
    IosSetup(root: root, templates: templates).run();

    const group = 'group.com.acme.refSample';
    expect(file('ios/Runner/Info.plist').readAsStringSync(), contains(group));
    expect(
      file('ios/GlanceWidgets/Info.plist').readAsStringSync(),
      contains(group),
    );
    expect(
      file('ios/Runner/Runner.entitlements').readAsStringSync(),
      contains(group),
    );
    expect(
      file('ios/GlanceWidgets/GlanceWidgets.entitlements').readAsStringSync(),
      contains(group),
    );
    expect(
      file('ios/Runner/Info.plist').readAsStringSync(),
      contains('<key>NSSupportsLiveActivities</key>'),
    );
  });

  test('gives Runner its entitlements and raises the deployment target', () {
    IosSetup(root: root, templates: templates).run();

    final pbx = project();
    for (final config in pbx.configurationsOf(pbx.targetNamed('Runner')!)) {
      final settings = pbx.object(config)!['buildSettings']! as Map;
      expect(settings['CODE_SIGN_ENTITLEMENTS'], 'Runner/Runner.entitlements');
    }
    for (final config in pbx.configurationsOf(pbx.rootObjectId)) {
      final settings = pbx.object(config)!['buildSettings']! as Map;
      expect(settings['IPHONEOS_DEPLOYMENT_TARGET'], '17.0');
    }
    for (final config in pbx.configurationsOf(
      pbx.targetNamed('GlanceWidgets')!,
    )) {
      final settings = pbx.object(config)!['buildSettings']! as Map;
      expect(
        settings['PRODUCT_BUNDLE_IDENTIFIER'],
        'com.acme.refSample.GlanceWidgets',
      );
    }
  });

  test('a second run changes nothing', () {
    IosSetup(root: root, templates: templates).run();
    final first = snapshot();

    final steps = IosSetup(root: root, templates: templates).run();

    expect(steps, isEmpty);
    expect(snapshot(), first);
  });

  test('a dry run writes nothing but reports the same steps', () {
    final before = snapshot();

    final planned = IosSetup(
      root: root,
      templates: templates,
      dryRun: true,
    ).run();

    expect(snapshot(), before);
    expect(planned.map((s) => s.path), contains('ios/Runner/Info.plist'));
  });

  test('an edited template is kept, not overwritten', () {
    IosSetup(root: root, templates: templates).run();
    file('ios/GlanceWidgets/SimpleWidget.swift').writeAsStringSync('// mine');

    final setup = IosSetup(root: root, templates: templates);
    setup.run();

    expect(
      file('ios/GlanceWidgets/SimpleWidget.swift').readAsStringSync(),
      '// mine',
    );
    expect(setup.keptTemplates, ['ios/GlanceWidgets/SimpleWidget.swift']);
  });

  test('a template added in a newer version joins the existing target', () {
    // Set up with one template missing, as an older version would have.
    final older = Directory.systemTemp.createTempSync('glance_templates');
    addTearDown(() => older.deleteSync(recursive: true));
    Directory('${older.path}/GlanceWidgets').createSync();
    for (final f in Directory('lib/templates/ios/GlanceWidgets').listSync()) {
      final name = f.uri.pathSegments.last;
      if (name == 'GlanceIntents.swift') continue;
      (f as File).copySync('${older.path}/GlanceWidgets/$name');
    }
    IosSetup(root: root, templates: older).run();

    final steps = IosSetup(root: root, templates: templates).run();

    expect(
      steps.map((s) => s.path),
      containsAll([
        'ios/GlanceWidgets/GlanceIntents.swift',
        'ios/Runner.xcodeproj/project.pbxproj',
      ]),
    );
    expect(project().text, contains('GlanceIntents.swift in Sources'));
    expect(project().targetNamed('GlanceWidgets'), isNotNull);
    expect(
      RegExp('isa = PBXNativeTarget').allMatches(project().text).length,
      3,
    );
  });

  test('an explicit App Group wins', () {
    IosSetup(
      root: root,
      templates: templates,
      appGroup: 'group.com.acme.shared',
    ).run();

    expect(
      file('ios/Runner/Info.plist').readAsStringSync(),
      contains('group.com.acme.shared'),
    );
  });

  test('a project that is not a Flutter iOS project is refused', () {
    file('ios/Runner.xcodeproj/project.pbxproj').deleteSync();

    expect(
      () => IosSetup(root: root, templates: templates).run(),
      throwsA(isA<SetupException>()),
    );
  });
}
