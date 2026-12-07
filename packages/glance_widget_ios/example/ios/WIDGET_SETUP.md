# iOS Widget Extension Setup Guide

This guide explains how to add the Glance Widgets extension to your Flutter iOS app.

**`dart run glance_widget:setup` does every step below for you.** This guide is
for doing it by hand, and for understanding what the command changed.

## Prerequisites

- Xcode 15.0 or higher
- iOS 17.0+ deployment target
- Apple Developer account (for App Groups)

Set the deployment target to 17.0 in Xcode (Runner → General → Minimum
Deployments), then run `flutter build ios --config-only` before you build from
Xcode. `flutter pub get` regenerates `FlutterGeneratedPluginSwiftPackage` at
Flutter's 15.0 default and only a build propagates the Xcode value, so without
that step `glance_widget_ios` fails to resolve against the generated package.

## Choosing What Each Widget Shows

The templates use `AppIntentConfiguration`, so a placed widget carries the
`widgetId` it renders. Someone with two widgets from the same template
long-presses one, taps **Edit Widget**, and picks an id under **Widget**; the
list offers the ids your app has sent data for. An instance that has not been
configured shows whichever id was updated most recently.

`StaticConfiguration` has no per-instance parameter, so a template built on it
makes every placed widget show the same payload. If you write your own template,
keep the intent and pass `configuration.widgetId` into `load...Widget(widgetId:)`.

The plugin's own example app has this extension already wired up. If a step
below is ambiguous, `packages/glance_widget/example/ios/Runner.xcodeproj` is a
worked answer: it builds, installs and runs the same twelve template files this
guide asks you to copy, and CI builds it on every push.

## Step 1: Create Widget Extension Target

1. Open your iOS project in Xcode:
   ```bash
   open ios/Runner.xcworkspace
   ```

2. In Xcode:
   - File → New → Target
   - Select "Widget Extension"
   - Product Name: `GlanceWidgets`
   - **Uncheck** "Include Configuration App Intent" (not needed)
   - **Uncheck** "Include Live Activity" (optional, for iOS 16.1+)
   - Click "Finish"
   - When asked to activate the scheme, click "Cancel" (we'll build with Flutter)

## Step 2: Configure App Groups

### Main App Target

1. Select the `Runner` target
2. Go to "Signing & Capabilities" tab
3. Click "+ Capability" → "App Groups"
4. Click "+" and add: `group.com.yourcompany.yourapp`

### Widget Extension Target

1. Select the `GlanceWidgets` target
2. Go to "Signing & Capabilities" tab
3. Click "+ Capability" → "App Groups"
4. Add the **same** App Group ID: `group.com.yourcompany.yourapp`

## Step 3: Copy Widget Files

Copy these files from the `glance_widget_ios/example/ios/GlanceWidgets/` directory to your widget extension:

Copy **all** of them. The templates share the last three files, so a build
that omits one fails to compile rather than quietly losing a feature.

```
GlanceWidgets/
├── GlanceWidgets.swift      # Widget bundle entry point
├── SharedModels.swift       # Data models (reads the App Group from Info.plist)
├── SimpleWidget.swift       # Simple widget template
├── ProgressWidget.swift     # Progress widget template
├── ListWidget.swift         # List widget template
├── CalendarWidget.swift     # Calendar widget template
├── ImageWidget.swift        # Image widget template
├── ChartWidget.swift        # Chart widget template
├── GaugeWidget.swift        # Gauge widget template
├── GlanceFamily.swift       # Widget family classification (shared)
├── AccessoryViews.swift     # Lock screen building blocks (shared)
├── GlanceInteractive.swift  # App Intents for in-place taps (shared)
├── GlanceIntents.swift      # Widget buttons: GlanceActionIntent + GlanceIntentState (shared)
├── GlanceLiveActivityWidget.swift  # Live Activity (optional, iOS 16.2+)
├── Info.plist               # Extension info
└── GlanceWidgets.entitlements
```

## Step 4: Name the App Group in both Info.plists

The entitlement grants access to the group; it does not say which group to use.
Both targets have to be told, and they have to agree.

Add to `ios/Runner/Info.plist` **and** to the widget extension's `Info.plist`:

```xml
<key>GlanceWidgetAppGroup</key>
<string>group.com.yourcompany.yourapp</string>
```

Nothing in Swift needs editing. `SharedModels.swift` reads this key, and so
does the plugin.

> Earlier versions of this guide told you to edit `AppConfig.appGroupId` in
> `SharedModels.swift` *and* `GlanceWidgetManager.appGroupId` in the plugin's
> own source. The second is inside the pub cache -- `flutter pub get` throws
> the edit away, and the widget goes back to reading a store nobody writes to.
> Neither edit is needed now.

## Step 4b: Live Activities (optional)

Skip this if you are not using `GlanceWidget.startLiveActivity`.

1. Copy `GlanceLiveActivityWidget.swift` into the extension along with the
   other templates, and add `GlanceLiveActivityWidget()` to your
   `WidgetBundle`, guarded by `if #available(iOS 16.2, *)` if your extension
   targets anything lower.
2. Add `NSSupportsLiveActivities` to your **app's** `Info.plist` (not the
   extension's):

   ```xml
   <key>NSSupportsLiveActivities</key>
   <true/>
   ```

   Without it you can build the presentation, request an activity, and get an
   error at runtime with nothing on screen.

The file declares its own copy of `GlanceActivityAttributes`, because an
extension cannot import the plugin's Swift package. **Keep the type name and
the fields of `ContentState` exactly as they are.** ActivityKit matches a
running activity to the presentation that draws it by that name and shape;
change one and nothing fails to compile -- the activity simply never appears.

Everything above the `// MARK: - Presentation` line is that contract. Below it
is yours to restyle.

## Step 5: No URL scheme

Earlier versions asked for a `glancewidget` entry in `CFBundleURLTypes`. It is
not needed: a widget's tap URL always opens the app that contains it. Remove
the entry if you added it; a registered scheme lets any other app send yours
fake widget taps.

## Step 6: Build and Test

1. Build your Flutter app:
   ```bash
   flutter build ios --debug
   ```

2. Run on a simulator or device

3. Add widget to home screen:
   - Long press on home screen
   - Tap "+" in top left
   - Search for your app name
   - Select "Simple Widget", "Progress Widget", or "List Widget"

## Usage in Flutter

```dart
import 'package:glance_widget/glance_widget.dart';

// Update a simple widget
await GlanceWidget.simple(
  id: 'price',
  title: 'Bitcoin',
  value: '\$45,000',
  subtitle: '+2.5%',
);

// Update a progress widget
await GlanceWidget.progress(
  id: 'goal',
  title: 'Daily Steps',
  progress: 0.75,
  subtitle: '7,500 / 10,000',
);

// Update a list widget
await GlanceWidget.list(
  id: 'todos',
  title: 'Tasks',
  items: [
    GlanceListItem(text: 'Buy groceries', checked: false),
    GlanceListItem(text: 'Call mom', checked: true),
  ],
  showCheckboxes: true,
);

// Force refresh all widgets (instant when app is in foreground!)
await GlanceWidget.forceRefreshAll();

// Listen to widget tap events
GlanceWidgetController().onAction.listen((action) {
  print('Widget ${action.widgetId} tapped: ${action.type}');
  if (action.payload?['index'] != null) {
    print('Item index: ${action.payload['index']}');
  }
});
```

## Troubleshooting

### Widget shows placeholder data
- Check that `GlanceWidgetAppGroup` is present in **both** Info.plists and that
  the two spellings match exactly. If the app writes to one group and the
  extension reads another, both calls succeed and nothing is shared.
- Check that both targets carry the App Groups entitlement for that identifier.
  Without it `UserDefaults(suiteName:)` returns nil and every write is dropped
  with no error. The plugin logs this at startup -- filter Console.app on
  subsystem `dev.glance.widget`.
- Try calling `GlanceWidget.forceRefreshAll()` from your app

### Widget doesn't update
- When app is in foreground, updates should be instant
- Check Xcode console for error messages
- Verify UserDefaults data is being written correctly

### Tap events not received
- Ensure URL scheme is configured in `Info.plist`
- Check that `GlanceWidgetIosPlugin` is handling URL callbacks

### A Live Activity starts but nothing appears
- Check `NSSupportsLiveActivities` is in the **app's** Info.plist.
- Check the extension's `WidgetBundle` actually lists
  `GlanceLiveActivityWidget()`.
- Check `GlanceActivityAttributes` in your copy still has the same name and
  the same `ContentState` fields as the plugin's. This is the failure with no
  error message anywhere: ActivityKit finds no presentation for the type and
  draws nothing.
- `Settings → your app → Live Activities` -- the user can turn them off.
  `GlanceWidget.areLiveActivitiesEnabled()` reports that.

### Install fails: "bundleVersion must be set in placeholder attributes"
An app extension cannot be installed with an empty `CFBundleVersion`, and a
Flutter app has no version unless its `pubspec.yaml` names one. The app alone
installs with a warning, so this appears only once you add the extension. Add a
`version:` line to `pubspec.yaml` (for example `version: 1.0.0+1`), which
Flutter turns into `FLUTTER_BUILD_NAME` and `FLUTTER_BUILD_NUMBER`.

### Install fails: "Undefined variable FLUTTER_BUILD_NUMBER"
The extension target has to include `Flutter/Generated.xcconfig` as its base
configuration, the way `Runner` does; Xcode does not set one up for a target it
created itself. Without it the target cannot see the values above, whatever
`pubspec.yaml` says.

### Build errors
- Clean build folder: Product → Clean Build Folder
- Delete derived data and rebuild
- Ensure all Swift files are added to the widget target
- `#if DEBUG` blocks -- the SwiftUI previews at the bottom of each template --
  are only compiled when the target defines `DEBUG` in
  `SWIFT_ACTIVE_COMPILATION_CONDITIONS`. Xcode's own Debug configuration does;
  a hand-made target may not, and then a stale preview compiles nowhere and
  breaks the day someone turns it on.

## iOS 26+ Widget Push Updates

For server-triggered updates on iOS 26+:

1. Get the push token in Flutter:
   ```dart
   final token = await GlanceWidget.getWidgetPushToken();
   if (token != null) {
     // Send to your server
     await api.registerWidgetPushToken(token);
   }
   ```

2. Send APNs push from server:
   ```http
   POST https://api.push.apple.com/3/device/{token}
   Headers:
     apns-push-type: widgets
     apns-topic: com.yourcompany.yourapp.push-type.widgets
   Body:
     {"aps": {"content-changed": true}}
   ```
