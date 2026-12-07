import 'package:glance_widget/src/json_path_validator.dart';
import 'package:glance_widget/src/platform_guard.dart';
import 'package:glance_widget_platform_interface/glance_widget_platform_interface.dart';

/// Background update and timeline refresh operations.
///
/// This class is isolate-compatible — does NOT use AppLifecycleListener
/// or WidgetsBinding.
///
/// **Important:** In background handlers (e.g., Android WorkManager callback),
/// you must call:
/// ```dart
/// WidgetsFlutterBinding.ensureInitialized();
/// DartPluginRegistrant.ensureInitialized();
/// ```
class GlanceBackground {
  GlanceBackground._();

  /// The templates [configureUpdate] can render from an API response.
  ///
  /// [GlanceTemplate.list] reads an array at `valuePath`: each element is a
  /// string, or an object with `text` (or `title`/`name`), an optional
  /// `secondaryText` (or `subtitle`) and `checked`.
  static const List<GlanceTemplate> supportedTemplates = [
    GlanceTemplate.simple,
    GlanceTemplate.progress,
    GlanceTemplate.list,
  ];

  /// Configures periodic background updates (Android: WorkManager).
  ///
  /// [template] specifies which widget template the native side should render;
  /// it must be one of [supportedTemplates], or an [ArgumentError] is thrown.
  /// [intervalMinutes] minimum 15 (Android WorkManager constraint).
  /// [valuePath] JSONPath expression — e.g., `$.bitcoin.usd`
  /// [subtitlePath] optional JSONPath — e.g., `$.bitcoin.change_24h`
  ///
  /// **Android only.** iOS has no equivalent; there the call throws a
  /// [GlanceWidgetException] whose `isUnsupported` is true. Use
  /// [configureTimelineRefresh] or widget push updates on iOS.
  static Future<void> configureUpdate({
    required String widgetId,
    required GlanceTemplate template,
    required String apiUrl,
    required String title,
    required String valuePath,
    Map<String, String> headers = const {},
    int intervalMinutes = 15,
    String? subtitlePath,
    String? valuePrefix,
    String? valueSuffix,
  }) async {
    // Checked before the platform guard: asking for a template the worker
    // cannot render is a mistake in the calling code on every platform, and
    // the native side used to accept it and then do nothing, every interval.
    if (!supportedTemplates.contains(template)) {
      throw ArgumentError.value(
        template,
        'template',
        'cannot be updated in the background; supported templates are '
            '${supportedTemplates.map((t) => t.name).join(', ')}',
      );
    }
    return GlancePlatformGuard.guardVoid(() async {
      JsonPathValidator.validate(valuePath);
      if (subtitlePath != null) JsonPathValidator.validate(subtitlePath);

      final clampedInterval = intervalMinutes < 15 ? 15 : intervalMinutes;

      await GlanceWidgetPlatform.instance.configureBackgroundUpdate(
        widgetId: widgetId,
        template: template.name,
        apiUrl: apiUrl,
        headers: headers,
        intervalMinutes: clampedInterval,
        title: title,
        valuePath: valuePath,
        subtitlePath: subtitlePath,
        valuePrefix: valuePrefix,
        valueSuffix: valueSuffix,
      );
    });
  }

  /// Cancels background updates for a widget.
  ///
  /// **Android only.** iOS has no equivalent; there the call throws a
  /// [GlanceWidgetException] whose `isUnsupported` is true. Use
  /// [configureTimelineRefresh] or widget push updates on iOS.
  static Future<void> cancelUpdate(String widgetId) =>
      GlancePlatformGuard.guardVoid(
        () => GlanceWidgetPlatform.instance.cancelBackgroundUpdate(widgetId),
      );

  /// Gets the status of background updates for a widget.
  ///
  /// **Android only.** iOS has no equivalent; there the call throws a
  /// [GlanceWidgetException] whose `isUnsupported` is true. Use
  /// [configureTimelineRefresh] or widget push updates on iOS.
  static Future<Map<String, dynamic>> getUpdateStatus(String widgetId) =>
      GlancePlatformGuard.guard(
        () => GlanceWidgetPlatform.instance.getBackgroundUpdateStatus(widgetId),
        <String, dynamic>{'widgetId': widgetId, 'isConfigured': false},
      );

  /// Triggers a one-time background update immediately (for testing).
  ///
  /// **Android only.** iOS has no equivalent; there the call throws a
  /// [GlanceWidgetException] whose `isUnsupported` is true. Use
  /// [configureTimelineRefresh] or widget push updates on iOS.
  static Future<void> testUpdate(String widgetId) =>
      GlancePlatformGuard.guardVoid(
        () => GlanceWidgetPlatform.instance.testBackgroundUpdate(widgetId),
      );

  /// Configures iOS timeline-based refresh for a widget.
  ///
  /// [intervalMinutes] is a suggestion — WidgetKit may delay refreshes
  /// to optimise battery life. Minimum 5 minutes.
  static Future<void> configureTimelineRefresh({
    required String widgetId,
    int intervalMinutes = 30,
  }) => GlancePlatformGuard.guardVoid(
    () => GlanceWidgetPlatform.instance.configureTimelineRefresh(
      widgetId: widgetId,
      intervalMinutes: intervalMinutes < 5 ? 5 : intervalMinutes,
    ),
  );

  /// Cancels iOS timeline-based refresh for a widget.
  static Future<void> cancelTimelineRefresh(String widgetId) =>
      GlancePlatformGuard.guardVoid(
        () => GlanceWidgetPlatform.instance.cancelTimelineRefresh(widgetId),
      );
}
