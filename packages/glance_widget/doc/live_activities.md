# Live Activities and the Dynamic Island

A Live Activity is not a home screen widget, so it is not another template. It
is a card that shows something *in progress* -- a delivery, a match, a
download -- on the Lock Screen and in the Dynamic Island, and it ends when the
thing does.

```dart
if (await GlanceWidget.areLiveActivitiesEnabled()) {
  await GlanceWidget.startLiveActivity(
    activityId: 'delivery-42',
    content: const LiveActivityContent(
      title: '🛵 Order on its way',
      status: '12 min away',
      progress: 0.4,
      stats: {'Driver': 'Sam', 'Items': '3'},
    ),
  );
}

// ... later
await GlanceWidget.updateLiveActivity(
  activityId: 'delivery-42',
  content: const LiveActivityContent(title: '🛵 Order on its way', status: '3 min away', progress: 0.8),
);

await GlanceWidget.endLiveActivity(
  activityId: 'delivery-42',
  content: const LiveActivityContent(title: '🛵 Order delivered', status: 'Left at your door', progress: 1),
);
```

`activityId` is your own name for the activity. ActivityKit assigns an id you
never see, so this is what the update and the end find it by.

**The first character of `title` is what the collapsed Dynamic Island shows**,
which is why the example leads with an emoji. `status` is the other half of
that collapsed view. `stats` appear only when there is room -- the Lock Screen
card and the expanded island -- and are drawn in the order you wrote them.

## An activity outlives your app

It stays on the Lock Screen across a relaunch, and the user can dismiss it
without your app hearing about it. So an app resuming with work still in
flight asks rather than remembers:

```dart
if (await GlanceWidget.isLiveActivityRunning('delivery-42')) {
  await GlanceWidget.updateLiveActivity(activityId: 'delivery-42', content: ...);
} else {
  await GlanceWidget.startLiveActivity(activityId: 'delivery-42', content: ...);
}
```

`startLiveActivity` refuses an id that is already running rather than quietly
placing a second card the first id no longer names.

## One fixed shape

A widget extension has to name a concrete `ActivityAttributes` type at compile
time, and ActivityKit matches a running activity to the presentation that draws
it by that type. So the plugin can offer exactly one shape --
`LiveActivityContent` -- and a different one means editing your own copy of
`GlanceLiveActivityWidget.swift`, which also means `LiveActivityContent` stops
describing it. That is the cost, stated rather than hidden behind a `Map`.

The match is by type **name and shape**, not by module, which is what lets the
plugin own the type while your extension declares its own copy. That was
measured, not assumed:
[findings-live-activity-module-boundary.md](https://github.com/abdullahtas0/glance_widget/blob/master/packages/glance_widget_ios/example/ios/GlanceWidgets/docs/findings-live-activity-module-boundary.md).

## What Android does

`startLiveActivity`, `updateLiveActivity` and `endLiveActivity` throw
`UnsupportedError` there. Android 16's Live Updates are the nearest thing and
are a notification rather than a widget; a plugin that quietly did nothing
would leave you believing something was on screen.

`areLiveActivitiesEnabled()` and `isLiveActivityRunning()` answer `false`
instead of throwing, so they are safe to branch on anywhere.

Setup: `dart run glance_widget:setup` adds `NSSupportsLiveActivities` to your
app's `Info.plist` and `GlanceLiveActivityWidget.swift` to the widget
extension. Doing it by hand: [doc/ios.md](ios.md#setting-it-up-by-hand).

## Stale date, relevance and alerts

```dart
await GlanceWidget.updateLiveActivity(
  activityId: 'delivery-42',
  content: const LiveActivityContent(title: '🛵 Driver is outside', status: 'Now'),
  options: LiveActivityOptions(
    staleDate: DateTime.now().add(const Duration(minutes: 10)),
    relevanceScore: 100,
    alert: const LiveActivityAlert(title: 'Your order is here', body: 'The driver is outside'),
  ),
);
```

- `staleDate`: after it, the system marks the activity stale. Nothing is
  removed; a stale card means "this may be out of date".
- `relevanceScore`: which of your running activities the Dynamic Island
  prefers. Higher wins; only the order between your own activities matters.
- `alert`: lights the screen and plays the alert sound for this update. A
  start never alerts.

`endAllLiveActivities()` ends every activity your app has running -- for a
sign-out, or when the app has lost track of what it started.

## Updating from your server

An activity can be updated by an ActivityKit push, with the app not running.
Start it with `pushUpdates: true` and send the token it is issued to your
server:

```dart
GlanceWidget.liveActivityEvents.listen((event) {
  switch (event.type) {
    case LiveActivityEventType.pushToken:
      api.registerActivityToken(event.activityId!, event.token!);
    case LiveActivityEventType.pushToStartToken: // iOS 17.2+
      api.registerPushToStartToken(event.token!);
    case LiveActivityEventType.state:
      if (event.state == LiveActivityState.dismissed) {
        // the user swiped it away
      }
  }
});

await GlanceWidget.startLiveActivity(
  activityId: 'delivery-42',
  content: content,
  pushUpdates: true,
);
```

Listen before you start, so the first token is not missed. A token can change
while the activity runs; every new one arrives as another event.

**Requires a real device and APNs.** The app needs the Push Notifications
capability and your server an APNs key; the simulator never issues an
ActivityKit token. The plugin's side -- requesting the token, delivering it
and the state changes -- is covered by the test suite, but the end-to-end push
path has not yet been verified on a device by this package. The push payload
your server sends carries the content state in `LiveActivityContent`'s
shape: `title`, `status`, an optional `progress` from 0 to 1, and `stats` as an
array of `{"label": ..., "value": ...}` objects in display order.

State events also report what your app cannot otherwise observe: an activity
the user dismissed, or one that went stale.
