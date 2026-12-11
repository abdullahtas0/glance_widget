# iOS

WidgetKit only runs widgets that live in an app extension your app ships, so
iOS needs one target the plugin cannot add through Flutter. One command adds
it.

## Setup

From your project root:

```sh
dart run glance_widget:setup --app-group group.com.yourcompany.yourapp
```

It changes `ios/` and nothing else:

| What | Where |
|---|---|
| A `GlanceWidgets` widget extension target, embedded in Runner | `ios/Runner.xcodeproj` |
| The widget templates, ready to build | `ios/GlanceWidgets/` |
| The App Group entitlement, for both targets | `Runner.entitlements`, `GlanceWidgets.entitlements` |
| `GlanceWidgetAppGroup` and `NSSupportsLiveActivities` | `ios/Runner/Info.plist` |
| iOS 17.0 as the deployment target | the Xcode project, and `ios/Podfile` if there is one |

Then open `ios/Runner.xcworkspace`, pick your team for the **Runner** and
**GlanceWidgets** targets under *Signing & Capabilities*, and register the App
Group in your Apple Developer account. The extension's bundle id is your app's
followed by `.GlanceWidgets`.

- `--dry-run` prints what would change and writes nothing.
- Without `--app-group` it reuses a group already in your entitlements, or
  falls back to `group.<your bundle id>`.
- Running it again is safe. It adds only what is missing -- after a plugin
  upgrade, that is the new template files -- and never overwrites a template
  you have edited; it tells you which ones it kept.

`dart run glance_widget:doctor` checks the result.

### Setting it up by hand

If you would rather do it in Xcode, or your project is not the layout
`flutter create` makes:

1. File → New → Target → **Widget Extension**, named `GlanceWidgets`. Untick
   *Include Live Activity* and *Include Configuration App Intent*; delete the
   Swift files Xcode generates.
2. Copy every file from the package's
   [`lib/templates/ios/GlanceWidgets/`](https://github.com/abdullahtas0/glance_widget/tree/master/packages/glance_widget/lib/templates/ios/GlanceWidgets)
   into the new target.
3. Add the same App Group to both targets (*Signing & Capabilities → + App
   Groups*), and name it in **both** targets' `Info.plist`:

```xml
<key>GlanceWidgetAppGroup</key>
<string>group.com.yourcompany.yourapp</string>
```

4. Add `NSSupportsLiveActivities` (`YES`) to Runner's `Info.plist` if you use
   Live Activities.
5. Set the deployment target of both targets to iOS 17.0.

The `GlanceWidgetAppGroup` key is not optional. The entitlement grants access
to the group; it does not tell the plugin which group to use. Without the key
`UserDefaults(suiteName:)` has nothing to open, every update does nothing, and
the widget sits on its placeholder data. The plugin logs this to Console.app:

```
No App Group configured. Add a GlanceWidgetAppGroup key to the app's
Info.plist ... every widget update will do nothing.
```

No URL scheme is needed. A widget's tap URL always opens the app that contains
the widget, so earlier versions' advice to register a `glancewidget` scheme in
`CFBundleURLTypes` is obsolete -- and a registered scheme would let any other
app send your app fake widget taps. Remove it if you added it.

### Deployment target and Swift Package Manager

This plugin requires iOS 17. Set it in Xcode under Runner → General →
Minimum Deployments, and in `ios/Podfile` as well if your project still uses
CocoaPods:

```ruby
platform :ios, '17.0'
```

Under Swift Package Manager the Xcode value (`IPHONEOS_DEPLOYMENT_TARGET`) is
the one that counts, and it reaches the build only through `flutter build ios`
— `--config-only` is enough. `flutter pub get` rewrites
`FlutterGeneratedPluginSwiftPackage` at Flutter's own 15.0 default every time it
runs, so going straight from `pub get` to `xcodebuild` stops with
`requires minimum platform version 17.0 for the iOS platform` however the
project is configured. Run a build first.

## Placing more than one widget of the same template

`widgetId` identifies a widget instance, so two `SimpleWidget`s can show
different things — one `'btc'`, one `'eth'`. On Android that routing is
automatic. On iOS the person placing the widget chooses which id it shows,
because only they know which of the two home-screen widgets is meant to be
which:

> Long-press the widget → **Edit Widget** → pick an id from **Widget**.

The list offers the ids your app has actually sent data for. Until an instance
is configured it shows whichever id was updated most recently, so a freshly
placed widget is never blank.

This is why the templates use `AppIntentConfiguration` rather than
`StaticConfiguration` — the latter carries no per-instance parameter, so every
placed widget would read the same payload. If you write your own template, keep
the intent, and pass `configuration.widgetId` into `load...Widget(widgetId:)`.

`GlanceWidget.getInstalledWidgets()` lists the placed widgets with their
template and family. The id an instance shows lives in its configuration, which
only WidgetKit can decode, so it is not reported.

## Lock Screen and Smart Stack

Six of the seven templates render in the iOS accessory families as well as on
the home screen. Adding one is the same call you already make -- the template
picks its own layout from the family the system asks for:

| Family | Where it appears | What the templates draw |
|--------|------------------|-------------------------|
| `.accessoryCircular` | Lock screen, Smart Stack | One value, or a progress ring |
| `.accessoryRectangular` | Lock screen, Smart Stack | Title plus two lines, a bar, or a sparkline |
| `.accessoryInline` | Beside the lock screen clock | One line of text |

**ImageWidget has no accessory layouts.** The system draws these families in a
single tint at roughly 58pt across; a photo reduced to that is a smear, and
offering the family would put an unreadable widget in the picker. It stays a
home screen template.

Two more things the lock screen changes, both deliberate:

- **`GlanceTheme` colours are ignored.** The system tints an accessory widget
  itself. The templates do not pass `accentColor` through, because doing so
  would read like it worked while changing nothing on screen.
- **The background is transparent.** An accessory widget sits on the user's
  wallpaper. The parts that need a backdrop ask for the system's own dimmed one.

`GlancePreview` renders the home screen layouts. There is no preview for the
accessory families yet -- the tint and vibrancy come from the lock screen
compositor, so a faithful in-app copy is not currently possible.

## Widget push updates (iOS 26+)

On iOS 26 WidgetKit can reload your widgets from a push your server sends,
without the app running. The plugin registers the push handler; send the token
to your server:

```dart
if (await GlanceWidget.isWidgetPushSupported()) {
  final token = await GlanceWidget.getWidgetPushToken();
  if (token != null) {
    await api.registerWidgetPushToken(token);
  }
}
```

This needs the Push Notifications capability on the app, an APNs key on your
server, and a real device: the simulator never issues a token. It has been
verified in the test suite up to the point where the token is stored, not yet
against APNs on a device. Android answers `false` and `null`.
