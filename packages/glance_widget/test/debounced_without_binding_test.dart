import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/glance_widget.dart';

/// Deliberately never initialises a binding. A background isolate that only
/// pushes data has none, and constructing the controller there used to throw
/// because it registered an AppLifecycleListener up front.
void main() {
  test('constructs and disposes without a widgets binding', () {
    final controller = DebouncedWidgetController<SimpleWidgetData>(
      widgetId: 'w',
    );
    expect(controller.updateCount, 0);
    controller.dispose();
  });
}
