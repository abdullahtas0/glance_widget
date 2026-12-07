import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/src/glance_config.dart';
import 'package:glance_widget/src/platform_guard.dart';

void main() {
  _deprecatedAliasStillWorks();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    GlancePlatformGuard.resetWarningLatch();
  });

  group('GlancePlatformGuard.guard', () {
    test('answers the fallback on an unsupported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;

      final result = await GlancePlatformGuard.guard(
        () async => 'executed',
        'default',
      );
      expect(result, 'default');
    });

    test('never throws on an unsupported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;

      await expectLater(
        GlancePlatformGuard.guard(() async => 'executed', 'default'),
        completion('default'),
      );
    });

    test('executes the action on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      final result = await GlancePlatformGuard.guard(
        () async => 'executed',
        'default',
      );
      expect(result, 'executed');
    });

    test('executes the action on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      final result = await GlancePlatformGuard.guard(
        () async => 'executed',
        'default',
      );
      expect(result, 'executed');
    });

    test('lets a real failure on a supported platform through', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await expectLater(
        GlancePlatformGuard.guard<String>(
          () async => throw StateError('boom'),
          'default',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('GlancePlatformGuard.guardVoid', () {
    test('skips the action on an unsupported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      var ran = false;

      await GlancePlatformGuard.guardVoid(() async {
        ran = true;
      });

      expect(ran, isFalse);
    });

    test('runs the action on a supported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      var ran = false;

      await GlancePlatformGuard.guardVoid(() async {
        ran = true;
      });

      expect(ran, isTrue);
    });

    test('lets a real failure through', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await expectLater(
        GlancePlatformGuard.guardVoid(() async => throw StateError('boom')),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('GlancePlatformGuard.guardStream', () {
    test('yields an empty stream on an unsupported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;

      final events = await GlancePlatformGuard.guardStream(
        () => Stream<int>.fromIterable(<int>[1, 2, 3]),
      ).toList();

      expect(events, isEmpty);
    });

    test('yields the real stream on a supported platform', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      final events = await GlancePlatformGuard.guardStream(
        () => Stream<int>.fromIterable(<int>[1, 2, 3]),
      ).toList();

      expect(events, <int>[1, 2, 3]);
    });
  });

  group('GlanceConfig.isSupported', () {
    test('is true for Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(GlanceConfig.isSupported, isTrue);
    });

    test('is true for iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(GlanceConfig.isSupported, isTrue);
    });

    test('is false for every desktop platform', () {
      for (final platform in <TargetPlatform>[
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(GlanceConfig.isSupported, isFalse, reason: platform.name);
      }
    });
  });
}

void _deprecatedAliasStillWorks() {
  test('the deprecated PlatformGuard export still behaves the same', () async {
    // ignore: deprecated_member_use_from_same_package
    final answer = await PlatformGuard.guard(() async => 1, 0);
    expect(answer, GlanceConfig.isSupported ? 1 : 0);
  });
}
