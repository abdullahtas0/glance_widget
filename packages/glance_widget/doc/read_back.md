# Reading a widget back

`getWidgetData` answers what a widget is currently showing. It reads the
widget's own copy, not your app's memory of it, so it survives the app being
killed and answers after a reinstall.

```dart
final snapshot = await GlanceWidget.getWidgetData('btc-price');

if (snapshot == null) {
  // Never written, or forgotten. Nothing is on that widget.
} else {
  print(snapshot.updatedAt);          // when the plugin last pushed
  switch (snapshot.data) {
    case SimpleWidgetData(:final value):
      if (value == latestPrice) return;   // already showing it; skip the write
    case _:
      break;
  }
}
```

`snapshot.data` is the sealed `WidgetData` that was sent, so a `switch` over it
is checked for exhaustiveness by the compiler. `updatedAt` and `theme` sit on
the snapshot rather than inside the data, because they were never part of it.

**Three answers, not two.** `null` means there is no record. A record this
version of the plugin cannot read -- written by a newer one -- throws
`GlanceWidgetFormatException` instead. Only the first of those means the widget
is blank and safe to overwrite unseen, so they cannot share a return value.

The record is dropped wherever the id is: by `forgetWidget` on both platforms,
and on Android also when the last widget carrying the id leaves the home
screen.

**The record is written on every update**, on both platforms, whether or not a
widget carrying the id has been placed yet -- so a widget placed later shows
the data at once, and `getWidgetData` answers for an id that is not on the home
screen.

## When a widget is removed

A widget dragged off the home screen used to leave everything behind: its
payload, its downsampled image on disk, and its id in `getActiveWidgetIds()`
forever.

On **Android** this is now automatic. Removing the last widget carrying an id
runs `onDelete`, which deletes the cached image and forgets the id. Placing the
same widget twice and removing one copy changes nothing -- the other is still
rendering it.

On **iOS** nothing observes it. WidgetKit does not tell an extension its widget
was removed, and `WidgetCenter.getCurrentConfigurations` answers with
configuration intents that only the app defining them can decode, so the plugin
cannot reconcile on your behalf. Tell it when an id is finished:

```dart
await GlanceWidget.forgetWidget('parcel_4821');
```

That drops the payload for every template, the image file, and the id, on both
platforms. It does not remove a widget from the home screen -- no API on either
platform can. A widget still carrying the id renders its placeholder
afterwards, because there is nothing left to read.

## What `getActiveWidgetIds()` means

The ids this app has **data stored for**, in ascending order. Not the ids on
the home screen: neither platform will tell you that. An id appears as soon as
you write to it, whether or not a widget has been placed, because the data is
sitting there waiting for one.

| | An id leaves the list when |
|---|---|
| Android | its last widget is removed, or you call `forgetWidget` |
| iOS | you call `forgetWidget` |

Before v2.0.0 it returned every id ever written, on both platforms, in an order
that could differ between two calls.
