import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget_example/counter_widget.dart';

void main() {
  test('the counter steps, resets, and ignores other presses', () {
    expect(nextCounterValue(3, 'increment'), 4);
    expect(nextCounterValue(3, 'decrement'), 2);
    expect(nextCounterValue(3, 'reset'), 0);
    expect(nextCounterValue(3, null), isNull);
  });

  test('the counter shows three buttons with distinct ids', () {
    expect(counterButtons.map((b) => b.id).toSet(), hasLength(3));
  });
}
