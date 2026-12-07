import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';

void main() {
  group('GlanceWidgetAction.fromMap', () {
    // The event channel's codec hands nested maps over as Map<Object?, Object?>.
    // Casting that to Map<String, dynamic> threw for every action that had a
    // payload at all.
    test('accepts an untyped nested payload', () {
      final action = GlanceWidgetAction.fromMap(<String, dynamic>{
        'widgetId': 'todo',
        'type': 'itemTap',
        'timestamp': 1,
        'payload': <Object?, Object?>{'index': 2},
      });

      expect(action.itemIndex, 2);
      expect(action.payload, {'index': 2});
    });

    test('reads the pressed button from the payload', () {
      final action = GlanceWidgetAction.fromMap(<String, dynamic>{
        'widgetId': 'counter',
        'type': 'tap',
        'payload': <Object?, Object?>{'actionId': 'increment'},
      });

      expect(action.actionId, 'increment');
      expect(action.toMap()['actionId'], 'increment');
    });
  });
}
