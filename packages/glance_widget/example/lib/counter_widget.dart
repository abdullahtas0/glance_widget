import 'package:glance_widget/glance_widget.dart';

/// The id of the interactive counter widget.
const counterWidgetId = 'counter';

/// The buttons the counter widget shows.
const counterButtons = [
  GlanceButton(id: 'decrement', label: '-1'),
  GlanceButton(id: 'increment', label: '+1'),
  GlanceButton(id: 'reset', label: 'Reset'),
];

/// Runs when a counter button is pressed -- also with the app closed.
///
/// Top-level and marked as an entry point, because it is looked up by handle
/// in a background isolate on Android. It reads what the widget shows, works
/// out the next value and writes it back; that write is what redraws the
/// widget.
@pragma('vm:entry-point')
Future<void> onCounterAction(GlanceWidgetAction action) async {
  if (action.widgetId != counterWidgetId) return;
  final snapshot = await GlanceWidget.getWidgetData(counterWidgetId);
  final shown = snapshot?.data;
  final current = shown is SimpleWidgetData
      ? int.tryParse(shown.value) ?? 0
      : 0;
  final next = nextCounterValue(current, action.actionId);
  if (next == null) return;
  await showCounter(next);
}

/// The value after pressing [actionId] at [current], or null for a press this
/// widget does not handle.
int? nextCounterValue(int current, String? actionId) => switch (actionId) {
  'increment' => current + 1,
  'decrement' => current - 1,
  'reset' => 0,
  _ => null,
};

/// Puts [value] on the counter widget.
Future<void> showCounter(int value) => GlanceWidget.simple(
  id: counterWidgetId,
  title: 'Counter',
  value: '$value',
  subtitle: 'Press a button, even with the app closed',
  actions: counterButtons,
);

/// Registers the callback and puts the counter on screen.
Future<void> setUpCounterWidget() async {
  await GlanceWidget.registerInteractivityCallback(onCounterAction);
  await showCounter(0);
}
