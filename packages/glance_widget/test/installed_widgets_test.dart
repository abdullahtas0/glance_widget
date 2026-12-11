import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/glance_widget.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';

/// requestPinWidget, getInstalledWidgets and initialLaunchAction over the
/// channel, as Android and iOS answer them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dev.glance.widget/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> log;
  late MethodChannelGlanceWidget platform;

  void answer(Object? Function(MethodCall call) reply) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      return reply(call);
    });
  }

  setUp(() {
    log = [];
    platform = MethodChannelGlanceWidget();
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('requestPinWidget sends the template name', () async {
    answer((_) => true);

    expect(await platform.requestPinWidget(GlanceTemplate.gauge), isTrue);
    expect(log.single.method, 'requestPinWidget');
    expect((log.single.arguments as Map)['template'], 'gauge');
  });

  test(
    'requestPinWidget is false where the plugin has no such method',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException();
      });

      expect(await platform.requestPinWidget(GlanceTemplate.simple), isFalse);
    },
  );

  test('Android entries carry appWidgetId, size and widgetId', () async {
    answer(
      (_) => [
        {
          'template': 'simple',
          'widgetId': 'btc',
          'appWidgetId': 12,
          'width': 180,
          'height': 110,
        },
        {'template': 'gauge', 'widgetId': null, 'appWidgetId': 13},
      ],
    );

    final widgets = await platform.getInstalledWidgets();

    expect(widgets.map((w) => w.template), [
      GlanceTemplate.simple,
      GlanceTemplate.gauge,
    ]);
    expect(widgets.first.widgetId, 'btc');
    expect(widgets.first.appWidgetId, 12);
    expect(widgets.first.width, 180);
    expect(widgets.last.widgetId, isNull);
  });

  test('iOS entries carry the family', () async {
    answer(
      (_) => [
        {'template': 'list', 'family': 'systemMedium'},
      ],
    );

    final widget = (await platform.getInstalledWidgets()).single;

    expect(widget.template, GlanceTemplate.list);
    expect(widget.family, 'systemMedium');
  });

  test('a template this version does not know is skipped', () async {
    answer(
      (_) => [
        {'template': 'hologram'},
        {'template': 'chart'},
      ],
    );

    expect(
      (await platform.getInstalledWidgets()).single.template,
      GlanceTemplate.chart,
    );
  });

  test('initialLaunchAction reads the launching tap', () async {
    answer(
      (_) => {
        'widgetId': 'todo',
        'type': 'itemTap',
        'timestamp': 1700000000000,
        'payload': {'itemIndex': 2},
      },
    );

    final action = await platform.initialLaunchAction();

    expect(log.single.method, 'getInitialLaunchAction');
    expect(action?.widgetId, 'todo');
    expect(action?.type, GlanceActionType.itemTap);
    expect(action?.itemIndex, 2);
  });

  test(
    'initialLaunchAction is null when the app was opened normally',
    () async {
      answer((_) => null);

      expect(await platform.initialLaunchAction(), isNull);
    },
  );

  test('the facade reaches the platform', () async {
    answer((call) => call.method == 'requestPinWidget' ? true : null);

    expect(await GlanceWidget.requestPinWidget(GlanceTemplate.list), isTrue);
    expect(await GlanceWidget.getInstalledWidgets(), isEmpty);
    expect(await GlanceWidget.initialLaunchAction(), isNull);
  });
}
