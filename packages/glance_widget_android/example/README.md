# Example

This package is the Android implementation of
[`glance_widget`](https://pub.dev/packages/glance_widget), and it is
[endorsed](https://flutter.dev/docs/development/packages-and-plugins/developing-packages#endorsed-federated-plugin):
depending on `glance_widget` pulls it in, and there is no separate API to call.
So the runnable example is the one in the app-facing package —
[`glance_widget/example`](https://github.com/abdullahtas0/glance_widget/tree/master/packages/glance_widget/example),
which exercises all seven templates against this implementation on a device.

```dart
// Nothing here mentions this package. That is the point of endorsement.
import 'package:glance_widget/glance_widget.dart';

await GlanceWidget.simple(
  id: 'crypto_btc',
  title: 'Bitcoin',
  value: r'$67,432',
  subtitle: '+2.4%',
);
```

## What is worth looking at here instead

Nothing has to be added to an app's manifest any more: this package declares
the seven widget receivers itself, with `android:exported="true"`, their widget
info and their picker previews, and the manifest merger puts them in the app.
The example app's
[manifest](https://github.com/abdullahtas0/glance_widget/blob/master/packages/glance_widget/example/android/app/src/main/AndroidManifest.xml)
has no widget entries for that reason.

What an app can still change is which templates appear in the picker, by
overriding a flag such as `<bool name="glance_enable_gauge">false</bool>` in its
own `res/values`. `dart run glance_widget:doctor` reports receivers an app
still declares from an older version as `info`.
