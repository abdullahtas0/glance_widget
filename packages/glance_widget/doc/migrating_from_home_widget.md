# Migrating from home_widget

`home_widget` moves data between Dart and widgets you write natively.
`glance_widget` ships the widgets: seven templates drawn with Jetpack Glance and
SwiftUI, filled from typed Dart classes. Migrating pays off when your widgets
fit those templates; it means deleting your native widget code rather than
porting it.

**Stay on home_widget** if a widget needs a layout none of the templates has.
The iOS templates are Swift files in your project and can be edited, but the
Android ones are compiled into the plugin.

## Calls

| home_widget | glance_widget |
|---|---|
| `HomeWidget.setAppGroupId('group.x')` | Nothing to call. `dart run glance_widget:setup --app-group group.x` writes the group into both `Info.plist` files. |
| `saveWidgetData('title', ...)`, `saveWidgetData('value', ...)`, then `updateWidget(...)` | One call: `GlanceWidget.simple(id: 'btc', title: ..., value: ...)`. It applies or throws. |
| `HomeWidget.getWidgetData<String>('value')` | `GlanceWidget.getWidgetData('btc')` returns the whole typed `WidgetData` the widget shows. |
| `HomeWidget.widgetClicked` | `GlanceWidget.onAction` |
| `HomeWidget.initiallyLaunchedFromHomeWidget()` | `GlanceWidget.initialLaunchAction()` |
| `HomeWidget.registerInteractivityCallback(cb)` | `GlanceWidget.registerInteractivityCallback(cb)`. The callback gets a `GlanceWidgetAction` instead of a `Uri`; the pressed button's id is `action.actionId`. |
| `HomeWidget.requestPinWidget(...)` | `GlanceWidget.requestPinWidget(GlanceTemplate.simple)` |
| `HomeWidget.getInstalledWidgets()` | `GlanceWidget.getInstalledWidgets()` |
| `HomeWidget.renderFlutterWidget(...)` | No equivalent. Render to PNG yourself and pass it to `GlanceWidget.image(imageBase64: ...)`. |

## Native code

- **Android:** delete your `AppWidgetProvider`/`GlanceAppWidget` classes, their
  `<receiver>` entries and their widget info XML. The plugin declares its own
  receivers; see [android.md](android.md).
- **iOS:** delete your widget extension's Swift views, or the whole target and
  let `dart run glance_widget:setup` create a new one. If you keep the target,
  copy the template files into it as described in
  [ios.md](ios.md#setting-it-up-by-hand).

Users who had a widget on the home screen have to place it again: the widget is
a different component (Android) or kind (iOS) from the one they placed.

## Behaviour that differs

- **Failures throw.** An update either applies or throws a
  `GlanceWidgetException` that says why. Nothing returns a `bool` to check.
- **Interactivity on iOS runs later.** A button press on iOS is queued by an
  App Intent in the extension, and your callback runs the next time the app
  starts. Android runs it at once. See [interactivity.md](interactivity.md).
- **Ids instead of keys.** Each widget is identified by a `widgetId`. Two
  widgets from one template can show different ids; on iOS the user picks the
  id in *Edit Widget*, on Android your app binds it through the configuration
  screen.
