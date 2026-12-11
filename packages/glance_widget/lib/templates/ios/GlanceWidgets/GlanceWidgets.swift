import WidgetKit
import SwiftUI

/// Main entry point for the Glance Widgets extension.
///
/// This bundle provides three widget types:
/// - **SimpleWidget**: Display a value with title and subtitle
/// - **ProgressWidget**: Show circular or linear progress
/// - **ListWidget**: Display a list of items with optional checkboxes
/// - **CalendarWidget**: Display upcoming events with date header
/// - **ImageWidget**: Display an image with title and subtitle
/// - **ChartWidget**: Display data as line, bar, or sparkline charts
/// - **GaugeWidget**: Display metrics as radial gauges or dashboard grid
///
/// ## Setup Instructions
///
/// 1. Add this widget extension target to your iOS app in Xcode
/// 2. Configure App Groups entitlement with the same ID as your main app
/// 3. Ensure the App Group ID in `AppConfig.appGroupId` matches your configuration
///
/// ## Update Behavior
///
/// Widgets use `.never` timeline policy, meaning they only update when:
/// - The Flutter app calls `GlanceWidget.forceRefreshAll()`
/// - The Flutter app updates a specific widget
///
/// When the app is in foreground, updates are **instant** with no budget limit.
@main
struct GlanceWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SimpleWidget()
        ProgressWidget()
        ListWidget()
        CalendarWidget()
        ImageWidget()
        ChartWidget()
        GaugeWidget()
#if canImport(ActivityKit)
        // `ActivityConfiguration` is iOS 16.2. The guard is what lets this
        // bundle still build for an extension whose deployment target is lower
        // -- everything else here is 17.0.
        if #available(iOS 16.2, *) {
            GlanceLiveActivityWidget()
        }
#endif
    }
}

// MARK: - iOS 26+ Widget Push Updates Support

/// Widget Push Handler for server-triggered updates (iOS 26+)
///
/// This handler receives push tokens that can be sent to your server
/// for triggering widget updates via APNs.
///
/// ## Server-side Implementation
///
/// Guarded by `compiler(>=6.2)` -- the Xcode 26 toolchain that ships the
/// iOS 26 SDK -- rather than `swift(>=…)`, which tests the *language mode*.
/// Flutter projects build in Swift 5 mode, so the old `swift(>=6.0)` guard
/// compiled this handler out of every app that used it.
///
/// Send an APNs request with:
/// ```http
/// POST https://api.push.apple.com/3/device/{widget_push_token}
/// Headers:
///   apns-push-type: widgets
///   apns-topic: com.yourcompany.yourapp.push-type.widgets
/// Body:
///   {"aps": {"content-changed": true}}
/// ```
#if compiler(>=6.2)
@available(iOS 26.0, *)
struct GlanceWidgetPushHandler: WidgetPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {
        GlanceWidgetPushToken.store(pushInfo.token)
    }
}
#endif

/// Where the widget push token is kept for the app to read.
///
/// Separate from the handler so the format can be tested: `WidgetPushInfo`
/// has no public initializer. The key and the App Group are the ones the
/// plugin's `getWidgetPushToken()` reads.
enum GlanceWidgetPushToken {
    static let storageKey = "widgetPushToken"

    /// Stores [token] as lowercase hex, or clears it when nil.
    static func store(_ token: Data?) {
        let defaults = UserDefaults(suiteName: AppConfig.appGroupId)
        if let token {
            defaults?.set(hex(token), forKey: storageKey)
        } else {
            defaults?.removeObject(forKey: storageKey)
        }
    }

    /// The token as APNs expects it in the request path.
    static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}

extension WidgetConfiguration {
    /// Registers [GlanceWidgetPushHandler] on iOS 26 and later.
    ///
    /// Every template's configuration ends with this. Without a
    /// `.pushHandler`, WidgetKit never asks for a push token, so the handler
    /// above was never called and `getWidgetPushToken()` always answered nil.
    ///
    /// The two branches return different types, which an opaque result allows
    /// only behind `if #available` (SE-0360) -- hence a function rather than a
    /// modifier applied inline in each `body`.
    func glancePushUpdates() -> some WidgetConfiguration {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return pushHandler(GlanceWidgetPushHandler.self)
        } else {
            return self
        }
#else
        return self
#endif
    }
}
