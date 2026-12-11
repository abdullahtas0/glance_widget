import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';

void main() {
  group('GlanceButton', () {
    test('buttons travel with simple and progress data and come back', () {
      const simple = SimpleWidgetData(
        title: 'Count',
        value: '3',
        actions: [
          GlanceButton(id: 'inc', label: '+1'),
          GlanceButton(id: 'dec', label: '-1', iconName: 'minus'),
        ],
      );
      final map = simple.toMap();
      expect(map['actions'], [
        {'id': 'inc', 'label': '+1'},
        {'id': 'dec', 'label': '-1', 'iconName': 'minus'},
      ]);

      final back =
          WidgetData.fromMap(GlanceTemplate.simple, map) as SimpleWidgetData;
      expect(back.actions!.map((a) => a.id), ['inc', 'dec']);

      const progress = ProgressWidgetData(
        title: 'Steps',
        progress: 0.5,
        actions: [GlanceButton(id: 'log', label: 'Log')],
      );
      final progressBack =
          WidgetData.fromMap(GlanceTemplate.progress, progress.toMap())
              as ProgressWidgetData;
      expect(progressBack.actions!.single.label, 'Log');
    });

    test('data without buttons sends no actions key', () {
      const data = SimpleWidgetData(title: 'T', value: 'V');
      expect(data.toMap().containsKey('actions'), isFalse);
      expect(
        (WidgetData.fromMap(GlanceTemplate.simple, data.toMap())
                as SimpleWidgetData)
            .actions,
        isNull,
      );
    });

    test('more than three buttons are refused', () {
      final data = SimpleWidgetData(
        title: 'T',
        value: 'V',
        actions: [
          for (var i = 0; i < 4; i++) GlanceButton(id: '$i', label: '$i'),
        ],
      );
      expect(data.validate, throwsA(isA<GlanceWidgetValidationException>()));
    });

    test('a repeated id is refused', () {
      const data = ProgressWidgetData(
        title: 'T',
        progress: 0,
        actions: [
          GlanceButton(id: 'a', label: '1'),
          GlanceButton(id: 'a', label: '2'),
        ],
      );
      expect(data.validate, throwsA(isA<GlanceWidgetValidationException>()));
    });
  });
}
