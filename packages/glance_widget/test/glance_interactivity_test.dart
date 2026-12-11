import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/glance_widget.dart';
import 'package:glance_widget/src/glance_interactivity.dart';

final List<GlanceWidgetAction> _received = [];

@pragma('vm:entry-point')
Future<void> _onAction(GlanceWidgetAction action) async {
  _received.add(action);
}

class _Holder {
  Future<void> instanceCallback(GlanceWidgetAction action) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('dev.glance.widget/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    _received.clear();
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return true;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(methods, null));

  group('registerInteractivityCallback', () {
    test('sends the dispatcher and the callback as raw handles', () async {
      await GlanceWidget.registerInteractivityCallback(_onAction);

      final call = calls.single;
      expect(call.method, 'registerBackgroundCallback');
      final args = Map<String, Object?>.from(call.arguments as Map);
      expect(
        args['callbackHandle'],
        PluginUtilities.getCallbackHandle(_onAction)!.toRawHandle(),
      );
      expect(
        args['dispatcherHandle'],
        PluginUtilities.getCallbackHandle(
          glanceInteractivityDispatcher,
        )!.toRawHandle(),
      );
    });

    test('after registering, this isolate answers onInteraction (the iOS '
        'path)', () async {
      await GlanceWidget.registerInteractivityCallback(_onAction);

      final handle = PluginUtilities.getCallbackHandle(_onAction)!;
      final reply = await messenger.handlePlatformMessage(
        glanceBackgroundChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onInteraction', <String, Object?>{
            'callbackHandle': handle.toRawHandle(),
            'action': const <Object?, Object?>{
              'widgetId': 'counter',
              'type': 'tap',
              'timestamp': 1700000000000,
              'payload': <Object?, Object?>{'actionId': 'increment'},
            },
          }),
        ),
        null,
      );

      expect(const StandardMethodCodec().decodeEnvelope(reply!), isTrue);
      expect(_received.single.actionId, 'increment');
      expect(_received.single.widgetId, 'counter');
      glanceBackgroundChannel.setMethodCallHandler(null);
    });

    test('a closure is refused: it has no handle', () async {
      await expectLater(
        GlanceWidget.registerInteractivityCallback((action) async {}),
        throwsArgumentError,
      );
      expect(calls, isEmpty);
    });

    test('an instance method is refused too', () async {
      await expectLater(
        GlanceWidget.registerInteractivityCallback(_Holder().instanceCallback),
        throwsArgumentError,
      );
    });
  });

  group('background dispatch', () {
    test('an interaction reaches the registered callback', () async {
      final handle = PluginUtilities.getCallbackHandle(_onAction)!;

      final reply = await handleGlanceBackgroundCall(
        MethodCall('onInteraction', <String, Object?>{
          'callbackHandle': handle.toRawHandle(),
          // Nested maps arrive untyped from the codec.
          'action': const <Object?, Object?>{
            'widgetId': 'counter',
            'type': 'tap',
            'timestamp': 1700000000000,
            'payload': <Object?, Object?>{'actionId': 'increment'},
          },
        }),
      );

      expect(reply, isTrue);
      expect(_received.single.widgetId, 'counter');
      expect(_received.single.actionId, 'increment');
    });

    test('an unknown handle is reported, not thrown', () async {
      final reply = await handleGlanceBackgroundCall(
        const MethodCall('onInteraction', <String, Object?>{
          'callbackHandle': 123456789,
          'action': <String, Object?>{'widgetId': 'w', 'type': 'tap'},
        }),
      );

      expect(reply, isFalse);
    });

    test('an unknown method is not handled', () async {
      await expectLater(
        handleGlanceBackgroundCall(const MethodCall('somethingElse')),
        throwsA(isA<MissingPluginException>()),
      );
    });
  });
}
