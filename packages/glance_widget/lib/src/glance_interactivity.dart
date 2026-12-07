import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:glance_widget/src/platform_guard.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';
import 'package:logging/logging.dart';

/// A function run when a widget is interacted with, even while the app is
/// closed.
///
/// It must be a top-level or static function: it is looked up by handle in a
/// background isolate that has none of the app's state. Do your work through
/// the `GlanceWidget` API (or your own storage) and return; the widget is
/// redrawn with whatever you write.
typedef GlanceInteractionCallback =
    Future<void> Function(GlanceWidgetAction action);

/// The channel the native side uses to hand interactions to the background
/// isolate.
const MethodChannel glanceBackgroundChannel = MethodChannel(
  'glance_widget/background',
);

final _log = Logger('GlanceWidget.Interactivity');

/// Registers [callback] to run on widget interactions.
///
/// On Android the callback runs in a background isolate as soon as the widget
/// is pressed, even with the app closed. On iOS a widget button runs inside the
/// widget extension, which cannot start Dart: the press is queued and the
/// callback runs in the app's isolate the next time the app is opened or woken
/// in the background, after this has been called again. A change the widget
/// must show at once has to be made by the extension itself, from App Group
/// data (see `GlanceIntentState` in the iOS templates).
///
/// Throws [ArgumentError] when [callback] is a closure or an instance method:
/// only top-level and static functions have a handle another isolate can
/// resolve.
Future<void> registerGlanceInteractivityCallback(
  GlanceInteractionCallback callback,
) async {
  final callbackHandle = PluginUtilities.getCallbackHandle(callback);
  if (callbackHandle == null) {
    throw ArgumentError.value(
      callback,
      'callback',
      'must be a top-level or static function; closures and instance '
          'methods cannot be called from a background isolate',
    );
  }
  final dispatcherHandle = PluginUtilities.getCallbackHandle(
    glanceInteractivityDispatcher,
  )!;
  // iOS cannot start an isolate from a widget button, so it hands queued
  // presses to this isolate instead. The handler has to be in place before
  // the native side learns the handle, which is its signal to start sending.
  glanceBackgroundChannel.setMethodCallHandler(handleGlanceBackgroundCall);
  await GlancePlatformGuard.guardVoid(
    () => GlanceWidgetPlatform.instance.registerBackgroundCallback(
      dispatcherHandle: dispatcherHandle.toRawHandle(),
      callbackHandle: callbackHandle.toRawHandle(),
    ),
  );
}

/// The background isolate's entry point.
///
/// Started by the native side in a headless engine. It installs the handler
/// for [glanceBackgroundChannel] and then tells the native side it is ready,
/// which is the signal to start sending interactions.
@pragma('vm:entry-point')
Future<void> glanceInteractivityDispatcher() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  glanceBackgroundChannel.setMethodCallHandler(handleGlanceBackgroundCall);
  await glanceBackgroundChannel.invokeMethod<void>('backgroundReady');
}

/// Handles one message on [glanceBackgroundChannel].
///
/// `onInteraction` carries `callbackHandle` and `action`; the callback the
/// handle names is run with the action and the reply is sent once it
/// completes, so the native side knows when it may shut the engine down.
@visibleForTesting
Future<Object?> handleGlanceBackgroundCall(MethodCall call) async {
  if (call.method != 'onInteraction') {
    throw MissingPluginException('Unknown background method ${call.method}');
  }
  final args = Map<String, Object?>.from(call.arguments as Map);
  final rawHandle = args['callbackHandle'] as int?;
  final rawAction = args['action'];
  if (rawHandle == null || rawAction is! Map) {
    throw ArgumentError('onInteraction needs callbackHandle and action');
  }
  final callback = PluginUtilities.getCallbackFromHandle(
    CallbackHandle.fromRawHandle(rawHandle),
  );
  if (callback is! GlanceInteractionCallback) {
    _log.warning('No interactivity callback found for handle $rawHandle');
    return false;
  }
  final action = GlanceWidgetAction.fromMap(
    Map<String, dynamic>.from(rawAction),
  );
  await callback(action);
  return true;
}
