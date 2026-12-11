# glance_widget

[![pub package](https://img.shields.io/pub/v/glance_widget.svg)](https://pub.dev/packages/glance_widget)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

Home screen and lock screen widgets, and Live Activities, for Flutter. Seven
ready-made templates drawn with Jetpack Glance on Android and WidgetKit on iOS,
filled from typed Dart -- no native widget code to write.

<p align="center">
  <img src="screenshots/list_image_chart.jpeg" width="250" alt="List, Image and Chart widgets" />
  <img src="screenshots/gauge_image_progress.jpeg" width="250" alt="Gauge, Image and Progress widgets" />
  <img src="screenshots/progress_bitcoin.jpeg" width="250" alt="Progress and Bitcoin widgets" />
</p>

## Quick start

```sh
flutter pub add glance_widget
dart run glance_widget:setup --app-group group.com.yourcompany.yourapp   # iOS only
```

Android needs nothing else beyond `minSdk = 26`: the seven templates are
already in the widget picker. On iOS, open `ios/Runner.xcworkspace` once and
pick your signing team for the `Runner` and `GlanceWidgets` targets.

```dart
import 'package:glance_widget/glance_widget.dart';

await GlanceWidget.simple(
  id: 'btc',
  title: 'Bitcoin',
  value: r'$94,532',
  subtitle: '+2.34%',
);

GlanceWidget.onAction.listen((action) => debugPrint('${action.widgetId} tapped'));
```

Place a Simple widget from the widget picker and it shows Bitcoin. Check the
setup any time with `dart run glance_widget:doctor`.

## How it compares

| | glance_widget | [home_widget](https://pub.dev/packages/home_widget) | [live_activities](https://pub.dev/packages/live_activities) |
|---|---|---|---|
| Widget UI | 7 templates, drawn natively for you | You write each widget in Kotlin and Swift | -- |
| Custom layouts | Templates only (the iOS Swift is yours to edit) | Anything you can build natively | -- |
| Data | Typed classes, validated before sending | Key/value pairs | -- |
| Android setup | None | A receiver, provider class and XML per widget | -- |
| iOS setup | One command creates the extension | Create the extension in Xcode | Create the extension in Xcode |
| Buttons with the app closed | Android: Dart runs at once. iOS: queued until the app runs | Yes | -- |
| Live Activities | One fixed shape, push tokens | -- | Any shape you write in SwiftUI, push tokens |
| Render a Flutter widget into a widget | -- | `renderFlutterWidget` | -- |
| Read back what a widget shows | Typed snapshot | Per key | -- |
| In-app preview, setup checker | `GlancePreview`, `doctor` | -- | -- |

Choose glance_widget when your widgets fit its templates and you would rather
not maintain native UI. Choose home_widget when they do not. Moving over is
described in [doc/migrating_from_home_widget.md](doc/migrating_from_home_widget.md).

## Templates

| Template | Description | Use Cases |
|----------|-------------|-----------|
| **SimpleWidget** | Title + Value + Subtitle | Crypto prices, weather, stats |
| **ProgressWidget** | Circular/Linear progress | Downloads, goals, battery |
| **ListWidget** | Scrollable item list with checkboxes | To-do, shopping, activities |
| **ImageWidget** | Photo with title and subtitle | Photo of the day, album art |
| **ChartWidget** | Line, bar, or sparkline chart | Revenue trends, analytics |
| **CalendarWidget** | Date header with event list | Daily schedule, meetings |
| **GaugeWidget** | Radial or dashboard metrics | CPU usage, performance scores |

Usage for each, plus batching, themes and background refresh:
[doc/updating.md](doc/updating.md).

## What else it does

- **Taps, buttons and checkboxes.** A tap opens the app. Up to three buttons
  per widget run a Dart callback without opening it, and checkboxes toggle in
  place. [doc/interactivity.md](doc/interactivity.md)
- **Live Activities and the Dynamic Island** on iOS, with stale dates, alerts
  and push tokens for server updates. [doc/live_activities.md](doc/live_activities.md)
- **Read a widget back.** `getWidgetData` answers what a widget is showing,
  typed, and survives the app being killed. [doc/read_back.md](doc/read_back.md)
- **Preview in the app.** `GlancePreview` draws a widget per platform, so you
  iterate on hot reload. [doc/preview.md](doc/preview.md)
- **Lock Screen and Smart Stack** on iOS, and per-instance ids: two Simple
  widgets can show two different things. [doc/ios.md](doc/ios.md)
- **Android extras:** pinning a widget from the app, a reconfigure screen,
  generated picker previews on Android 15, Material You colours.
  [doc/android.md](doc/android.md)
- **Real-time data** through `DebouncedWidgetController`, and background
  refresh with WorkManager and WidgetKit timelines.
  [doc/updating.md](doc/updating.md)
- **A setup checker** that finds the mistakes that otherwise fail silently.
  [doc/doctor.md](doc/doctor.md)

## Platform support

| | Android (Jetpack Glance) | iOS (WidgetKit) |
|---|---|---|
| Minimum version | Android 8.0 (API 26) | iOS 17.0 |
| Update speed | Under a second | Under a second with the app in the foreground |
| Background refresh | WorkManager, 15 minutes or more | Timeline policy |
| Server push | -- | iOS 26+ (APNs, needs a device) |
| Buttons with the app closed | Dart callback runs at once | App Intent; callback runs when the app next starts |
| Lock screen | Keyguard | Accessory families (all templates but Image) |
| Live Activities | -- (`UnsupportedError`) | Lock Screen and Dynamic Island |
| Wallpaper colours | `useDynamicColor`, Android 12+ | -- |

Flutter 3.32+ and Dart 3.8+. CocoaPods and Swift Package Manager both work.
On Web and desktop every call is a silent no-op; `GlanceWidget.isSupported`
says whether widgets exist.

## Errors

Every update either applies or throws `GlanceWidgetException` carrying the
platform's reason. There is no success flag to forget to check:

```dart
try {
  await GlanceWidget.simple(id: 'btc', title: 'Bitcoin', value: r'$94,532');
} on GlanceWidgetException catch (e) {
  debugPrint('${e.code}: ${e.message}');
}
```

Platforms without a home screen widget system (Web, macOS, Windows, Linux) are
a separate case: there every call is a silent no-op, so shared code needs no
platform branches. Branch only where the *user* would notice:

```dart
if (GlanceWidget.isSupported) const AddWidgetButton(),
```

`DebouncedWidgetController.scheduleUpdate` returns before its dispatch happens,
so it cannot throw to you. Its timer-driven failures arrive on a stream
instead:

```dart
controller.errors.listen((e) => debugPrint('widget update failed: $e'));
await controller.flush(); // this one throws to you directly
```

## Documentation

| | |
|---|---|
| [Android](doc/android.md) | Setup, hiding templates, pinning, reconfiguring, picker previews, Material You, small sizes |
| [iOS](doc/ios.md) | The setup command, manual setup, multiple widgets, Lock Screen, widget push |
| [Templates and updates](doc/updating.md) | Every template, controllers, batching, themes, real-time and background updates |
| [Taps, buttons and checkboxes](doc/interactivity.md) | `onAction`, launch actions, deep links, the background callback |
| [Live Activities](doc/live_activities.md) | Starting, updating, ending, options, push tokens |
| [Reading a widget back](doc/read_back.md) | `getWidgetData`, `forgetWidget`, `getActiveWidgetIds` |
| [Previewing](doc/preview.md) | `GlancePreview` and what it cannot show |
| [Checking your setup](doc/doctor.md) | `dart run glance_widget:doctor` |
| [Migrating from home_widget](doc/migrating_from_home_widget.md) | Call-by-call mapping |
| [Migrating to 2.0](doc/migration_v2.md) | From 1.x |

## Example

The [example](example/) app shows every template, an interactive counter, a
Live Activity and the configuration flow.

```bash
cd example
flutter run
```

## License

MIT. See [LICENSE](LICENSE).
