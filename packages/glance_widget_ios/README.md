# glance_widget_ios

iOS implementation of the [`glance_widget`](https://pub.dev/packages/glance_widget) plugin using WidgetKit.

## Features

- Seven widget templates: Simple, Progress, List, Calendar, Image, Chart and Gauge
- Per-instance configuration: place two widgets from one template and point each
  at a different `widgetId` (long-press → Edit Widget)
- **Instant updates** when app is in foreground (no budget limit!)
- Theme support with dark/light modes
- Widget taps sent back to Flutter, and buttons that run an App Intent without opening the app
- Live Activities with push tokens, stale dates and alerts
- Widget Push Updates support (iOS 26+)

## Requirements

- iOS 17.0 or higher
- Xcode 15.0 or higher
- Swift 5.9 or higher

Set your app's deployment target to iOS 17 in Xcode (Runner → General →
Minimum Deployments), and in `ios/Podfile` as well if you still use CocoaPods.
Under Swift Package Manager the Xcode value reaches
`FlutterGeneratedPluginSwiftPackage` only through `flutter build ios`
(`--config-only` is enough): `flutter pub get` regenerates that manifest at
Flutter's 15.0 default, so a `pub get` followed straight by `xcodebuild` stops
with `requires minimum platform version 17.0 for the iOS platform`.

## Installation

This package is automatically included when you add `glance_widget` to your Flutter project and run on iOS.

```yaml
dependencies:
  glance_widget: ^2.1.0
```

Both CocoaPods and Swift Package Manager are supported; the same sources back
each of them, so no extra step is needed either way.

## Setup

Run this from your Flutter project root:

```sh
dart run glance_widget:setup --app-group group.com.yourcompany.yourapp
```

It adds the `GlanceWidgets` widget extension target to `ios/Runner.xcodeproj`,
copies the ready-made templates for all seven widgets and the Live Activity
into `ios/GlanceWidgets/`, writes the App Group entitlement and the
`GlanceWidgetAppGroup` key for both targets, and sets the deployment target to
iOS 17. Then pick your signing team for both targets in Xcode.

Manual setup, and everything else about iOS, is in the main package's
[iOS guide](https://github.com/abdullahtas0/glance_widget/blob/master/packages/glance_widget/doc/ios.md).
No URL scheme is needed: a widget's tap URL always opens the app that contains
it.

## Update Strategy

### App in Foreground (Instant, No Budget!)

When your Flutter app is in the foreground, widget updates are **instant** and have **no budget limit**:

```dart
// This triggers instant update when app is visible
await GlanceWidget.simple(
  id: 'price',
  title: 'Bitcoin',
  value: '\$45,000',
);
```

### App in Background (Timeline)

When the app is in background, iOS uses timeline-based updates with a daily budget.

### Server-Triggered (iOS 26+)

For server-triggered updates without opening the app:

```dart
// Get the push token
final token = await GlanceWidget.getWidgetPushToken();
if (token != null) {
  // Send to your server for APNs push
}
```

Server sends APNs request:
```http
POST https://api.push.apple.com/3/device/{token}
Headers:
  apns-push-type: widgets
  apns-topic: com.yourcompany.yourapp.push-type.widgets
Body:
  {"aps": {"content-changed": true}}
```

## Troubleshooting

### Widget not updating?

1. Ensure App Groups are configured correctly in both targets
2. Check that the App Group ID matches in your code
3. Verify the widget extension is properly linked

### Widget shows placeholder?

1. The widget extension can't find data in shared storage
2. Verify UserDefaults suite name matches App Group ID
3. Try force refreshing: `GlanceWidget.refreshAll()`

## More Information

- [Main package documentation](https://pub.dev/packages/glance_widget)
- [WidgetKit documentation](https://developer.apple.com/documentation/widgetkit)
- [App Groups documentation](https://developer.apple.com/documentation/bundleresources/entitlements/com_apple_security_application-groups)
