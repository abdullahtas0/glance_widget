import 'package:flutter/foundation.dart';
import 'package:glance_widget/src/platform_guard.dart';

/// Package-wide configuration and platform capability checks.
class GlanceConfig {
  GlanceConfig._();

  /// Whether home screen widgets are available on the current platform.
  ///
  /// Only Android and iOS have a home screen widget system. On every other
  /// platform -- web, desktop, tests running on the default host platform --
  /// widget calls are no-ops, so guard optional UI with this getter:
  ///
  /// ```dart
  /// if (GlanceWidget.isSupported) {
  ///   await GlanceWidget.simple(id: 'btc', title: 'Bitcoin', value: r'$94,532');
  /// }
  /// ```
  static bool get isSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}

/// Guards platform calls so they degrade to a no-op off Android and iOS.
///
/// An internal helper that was exported by accident. It is kept, unchanged in
/// behaviour, so that no 2.x app breaks; it will stop being exported in 3.0.0.
@Deprecated(
  'Internal helper, to be removed from the public API in 3.0.0. '
  'Branch on GlanceWidget.isSupported instead.',
)
class PlatformGuard {
  PlatformGuard._();

  /// Runs [action] on a supported platform, or answers [fallback] elsewhere.
  static Future<T> guard<T>(Future<T> Function() action, T fallback) =>
      GlancePlatformGuard.guard(action, fallback);

  /// Runs [action] on a supported platform, or does nothing elsewhere.
  static Future<void> guardVoid(Future<void> Function() action) =>
      GlancePlatformGuard.guardVoid(action);

  /// Returns the stream from [action] on a supported platform, or an empty
  /// stream elsewhere.
  static Stream<T> guardStream<T>(Stream<T> Function() action) =>
      GlancePlatformGuard.guardStream(action);

  /// Resets the one-shot warning latch. Visible for testing only.
  @visibleForTesting
  static void resetWarningLatch() =>
      // ignore: invalid_use_of_visible_for_testing_member
      GlancePlatformGuard.resetWarningLatch();
}
