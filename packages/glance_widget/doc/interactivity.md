# Taps, buttons and checkboxes

## Listening

Every interaction arrives on one stream:

```dart
GlanceWidget.onAction.listen((action) {
  switch (action.type) {
    case GlanceActionType.tap:
      // action.actionId is set when a GlanceButton was pressed
      debugPrint('Widget ${action.widgetId} tapped');
    case GlanceActionType.checkboxToggle:
      debugPrint('Item ${action.itemIndex} toggled to ${action.value}');
    case GlanceActionType.itemTap:
      debugPrint('Item ${action.itemIndex} tapped');
    case GlanceActionType.configure:
      // Android: the user chose "Reconfigure"; see doc/android.md
      break;
    case GlanceActionType.refresh || GlanceActionType.toggle:
      break;
  }
});
```

`widgetId` arrives exactly as you wrote it -- `"42"`, `"a&b"` and `"x y"` all
come back unchanged on both platforms.

## Taps open the app

Tapping a widget opens your app on both platforms and sends a `tap` action.
A tap that *starts* the app is usually sent before your code has subscribed to
`onAction`, so ask for it once at startup as well:

```dart
final launch = await GlanceWidget.initialLaunchAction();
if (launch != null) {
  router.go('/widget/${launch.widgetId}');
}
```

Give a widget a `deepLinkUri` to open a specific screen instead:

```dart
await GlanceWidget.simple(
  id: 'btc',
  title: 'Bitcoin',
  value: r'$94,532',
  deepLinkUri: 'myapp://crypto/btc',
);
```

On Android the link is resolved inside your own package only, and falls back
to opening the app if nothing in it answers. On iOS it is delivered to the app
like any other URL the app is opened with.

## Buttons that work with the app closed

Simple and Progress widgets can carry up to three buttons. Pressing one does
**not** open the app; it runs a Dart callback you register once:

```dart
@pragma('vm:entry-point')
Future<void> onWidgetAction(GlanceWidgetAction action) async {
  if (action.widgetId != 'counter') return;
  final shown = (await GlanceWidget.getWidgetData('counter'))?.data;
  final current = shown is SimpleWidgetData ? int.tryParse(shown.value) ?? 0 : 0;
  final next = switch (action.actionId) {
    'increment' => current + 1,
    'decrement' => current - 1,
    _ => 0,
  };
  await GlanceWidget.simple(
    id: 'counter',
    title: 'Counter',
    value: '$next',
    actions: const [
      GlanceButton(id: 'decrement', label: '-1'),
      GlanceButton(id: 'increment', label: '+1'),
      GlanceButton(id: 'reset', label: 'Reset'),
    ],
  );
}

// once, e.g. in main()
await GlanceWidget.registerInteractivityCallback(onWidgetAction);
```

The callback must be a top-level or static function marked
`@pragma('vm:entry-point')`: it is found again by handle in a fresh isolate,
and a closure would throw `ArgumentError` at registration. The press arrives as
a `tap` action whose `actionId` is the button's `id`.

**When the callback runs differs by platform**, because the platforms differ:

| | What happens on a press |
|---|---|
| Android | The callback runs at once, in a background isolate started for it, even when the app process was dead. Its update redraws the widget. |
| iOS 17+ | The button runs an App Intent inside the widget extension, which cannot run Dart. The press is queued, and the callback runs the next time the app starts or comes to the foreground. |

For iOS to change the widget immediately, the change has to be made in Swift,
in the extension. The templates include one such change: buttons with the ids
`increment`, `decrement` and `reset` step a Simple widget's whole-number value.
Edit `GlanceIntentState` in `ios/GlanceWidgets/GlanceIntents.swift` to make
your own buttons reflect a press before the app runs.

## Checkboxes

Ticking a checkbox in `ListWidget` used to open a URL, which launched the app
to change one boolean -- on the lock screen, a full unlock and a cold start.
It now runs an App Intent inside the widget extension instead: the box changes
immediately, the app stays closed, and the widget reloads in place. Android
does the same thing with an `ActionCallback`.

Your action handler does not change. The interaction is queued -- in the App
Group on iOS, in `SharedPreferences` on Android -- and replayed into the same
`onAction` stream the next time Dart is listening, carrying the time it
actually happened rather than the time the app opened:

```dart
GlanceWidget.onAction.listen((action) {
  if (action.type == GlanceActionType.checkboxToggle) {
    final index = action.itemIndex!;
    final checked = action.value!;
    // ... your model
  }
});
```

Two consequences worth knowing:

- **The widget's stored state is already flipped** when your handler runs. The
  box would otherwise spring back the moment the timeline reloaded, which reads
  as the tap having failed. Your next `updateListWidget` is still the source of
  truth and overwrites it.
- **The backlog is capped at 100 actions.** An app that is never reopened would
  otherwise grow the queue without limit in storage the user cannot see. Past
  100, the oldest are dropped.

Item taps -- as opposed to checkbox taps -- still open the app when the widget
has a `deepLinkUri`, because opening the app is what a deep link is for. Without
one they are reported through the same queue.

The Android half of this matters more than it looks. A widget tap is delivered
to your app's process, and the system is entitled to start that process from
cold purely to deliver it -- with no Flutter engine in it, and therefore no
`onAction` stream to receive anything. The previous lambda-based actions ran in
exactly that process and wrote to a null listener, so an unlucky tap was simply
lost, with nothing in the logs to say so. Queueing to disk first removes the
race: the handler no longer has to be alive at the moment of the tap.
