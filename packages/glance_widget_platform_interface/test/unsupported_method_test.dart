import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';

/// A method the platform does not implement used to escape as a raw
/// [MissingPluginException] -- a bug-shaped error for what is a permanent
/// property of the platform. It now arrives typed, or as the documented
/// "nothing" for queries that have one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dev.glance.widget/methods');
  final platform = MethodChannelGlanceWidget();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Answers every call with `notImplemented`, as a plugin without the
  /// method does.
  void notImplemented() {
    // A handler that throws MissingPluginException is how the test binding
    // models `result.notImplemented()`.
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw MissingPluginException(),
    );
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Matcher isUnsupported(String method) => isA<GlanceWidgetException>()
      .having((e) => e.code, 'code', GlanceWidgetException.unsupportedCode)
      .having((e) => e.isUnsupported, 'isUnsupported', isTrue)
      .having((e) => e.message, 'message', contains(method));

  group('notImplemented', () {
    setUp(notImplemented);

    test('a mutating call throws a typed unsupported exception', () async {
      await expectLater(
        platform.configureBackgroundUpdate(
          widgetId: 'w',
          template: 'simple',
          apiUrl: 'https://example.com',
          title: 't',
          valuePath: r'$.v',
        ),
        throwsA(isUnsupported('configureBackgroundUpdate')),
      );
      await expectLater(
        platform.testBackgroundUpdate('w'),
        throwsA(isUnsupported('testBackgroundUpdate')),
      );
      await expectLater(
        platform.configureTimelineRefresh(widgetId: 'w'),
        throwsA(isUnsupported('configureTimelineRefresh')),
      );
    });

    test('never leaks a MissingPluginException', () async {
      await expectLater(
        platform.forceRefreshAll(),
        throwsA(isNot(isA<MissingPluginException>())),
      );
    });

    test('getWidgetPushToken answers null, as documented', () async {
      expect(await platform.getWidgetPushToken(), isNull);
    });

    test('isWidgetPushSupported answers false', () async {
      expect(await platform.isWidgetPushSupported(), isFalse);
    });
  });

  test('a native "unsupported" error is reported the same way', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(
        code: 'unsupported',
        message: 'Background updates are Android only',
      ),
    );

    await expectLater(
      platform.cancelBackgroundUpdate('w'),
      throwsA(
        isA<GlanceWidgetException>().having(
          (e) => e.isUnsupported,
          'isUnsupported',
          isTrue,
        ),
      ),
    );
  });
}
