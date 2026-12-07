import Flutter
import UIKit
import WidgetKit

/// Flutter plugin for iOS home screen widgets using WidgetKit.
///
/// This plugin provides the native iOS implementation for the glance_widget package,
/// enabling Flutter apps to create and update home screen widgets.
public class GlanceWidgetIosPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
    private var eventSink: FlutterEventSink?
    private let widgetManager: GlanceWidgetManager

    /// The widget tap that launched the app, if one did.
    ///
    /// A URL that arrives before the app first becomes active is the one that
    /// started it; anything later is a tap on an app already running.
    private(set) static var initialLaunchAction: [String: Any]?
    private static var hasBecomeActive = false

    static func recordLaunch(_ event: [String: Any]) {
        guard !hasBecomeActive, initialLaunchAction == nil else { return }
        initialLaunchAction = event
    }

    static func markLaunched() {
        hasBecomeActive = true
    }

    /// Resets the launch record. For tests.
    static func resetLaunchRecord() {
        initialLaunchAction = nil
        hasBecomeActive = false
    }

    /// Delivers queued widget interactions to the Dart interactivity callback.
    var interactivity: GlanceInteractivityBridge?

    override init() {
        self.widgetManager = GlanceWidgetManager.shared
        super.init()
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        let methodChannel = FlutterMethodChannel(
            name: "dev.glance.widget/methods",
            binaryMessenger: registrar.messenger()
        )
        let eventChannel = FlutterEventChannel(
            name: "dev.glance.widget/events",
            binaryMessenger: registrar.messenger()
        )

        let backgroundChannel = FlutterMethodChannel(
            name: "glance_widget/background",
            binaryMessenger: registrar.messenger()
        )

        FlutterEventChannel(
            name: "glance_widget/live_activity_tokens",
            binaryMessenger: registrar.messenger()
        ).setStreamHandler(GlanceLiveActivityStreamHandler())

        let instance = GlanceWidgetIosPlugin()
        registrar.addMethodCallDelegate(instance, channel: methodChannel)
        eventChannel.setStreamHandler(instance)
        instance.attachInteractivity { method, arguments in
            DispatchQueue.main.async {
                backgroundChannel.invokeMethod(method, arguments: arguments)
            }
        }

        // Widget taps arrive as URLs. An app that has adopted UIScene gets
        // them through its scene, never through the app delegate, so both
        // lifecycles are registered for.
        registrar.addApplicationDelegate(instance)
        registerSceneDelegate(instance, with: registrar)
    }

    /// Registers [instance] for scene callbacks where the engine supports it.
    ///
    /// `addSceneDelegate:` and `FlutterSceneLifeCycleDelegate` only exist in
    /// Flutter 3.38 and later, and this plugin still supports older engines.
    /// Naming either directly would stop it compiling there, so the selector is
    /// looked up at runtime and the protocol conformance is added the same way;
    /// the scene methods below carry the exact Objective-C selectors the engine
    /// calls.
    static func registerSceneDelegate(_ instance: GlanceWidgetIosPlugin, with registrar: FlutterPluginRegistrar) {
        let selector = NSSelectorFromString("addSceneDelegate:")
        let target = registrar as AnyObject
        guard target.responds(to: selector) else { return }
        if let proto = objc_getProtocol("FlutterSceneLifeCycleDelegate"),
           !class_conformsToProtocol(GlanceWidgetIosPlugin.self, proto) {
            class_addProtocol(GlanceWidgetIosPlugin.self, proto)
        }
        _ = target.perform(selector, with: instance)
    }

    /// Routes drained widget interactions through a bridge that sends with
    /// [invoke].
    func attachInteractivity(_ invoke: @escaping GlanceInteractivityBridge.Invoke) {
        let bridge = GlanceInteractivityBridge(invoke: invoke)
        interactivity = bridge
        widgetManager.drainedActionObserver = { [weak bridge] event in
            bridge?.deliver(event)
        }
    }

    /// Records the Dart callback and drains the queue to it.
    ///
    /// Drained even with no event stream listener: an app that only uses the
    /// callback never listens, and would otherwise never see a button press.
    func handleRegisterBackgroundCallback(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let handle = (args["callbackHandle"] as? NSNumber)?.int64Value else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing callbackHandle", details: nil))
            return
        }
        interactivity?.register(callbackHandle: handle)
        widgetManager.drainPendingActions(evenWithoutListener: true)
        result(true)
    }

    // MARK: - FlutterPlugin

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "updateBatch":
            handleUpdateBatch(call, result: result)
        case "updateSimpleWidget":
            handleUpdateSimpleWidget(call, result: result)
        case "updateProgressWidget":
            handleUpdateProgressWidget(call, result: result)
        case "updateListWidget":
            handleUpdateListWidget(call, result: result)
        case "updateCalendarWidget":
            handleUpdateCalendarWidget(call, result: result)
        case "updateImageWidget":
            handleUpdateImageWidget(call, result: result)
        case "updateChartWidget":
            handleUpdateChartWidget(call, result: result)
        case "updateGaugeWidget":
            handleUpdateGaugeWidget(call, result: result)
        case "setGlobalTheme":
            handleSetGlobalTheme(call, result: result)
        case "forceRefreshAll":
            handleForceRefreshAll(result: result)
        case "getActiveWidgetIds":
            handleGetActiveWidgetIds(result: result)
        case "getWidgetData":
            handleGetWidgetData(call, result: result)
        case "forgetWidget":
            handleForgetWidget(call, result: result)
        case "getWidgetPushToken":
            handleGetWidgetPushToken(result: result)
        case "isWidgetPushSupported":
            handleIsWidgetPushSupported(result: result)
        case "configureTimelineRefresh":
            handleConfigureTimelineRefresh(call, result: result)
        case "cancelTimelineRefresh":
            handleCancelTimelineRefresh(call, result: result)
        case "startLiveActivity", "updateLiveActivity", "endLiveActivity",
             "areLiveActivitiesEnabled", "isLiveActivityRunning", "endAllLiveActivities":
            handleLiveActivity(call, result: result)
        case "configureBackgroundUpdate", "cancelBackgroundUpdate",
             "getBackgroundUpdateStatus", "testBackgroundUpdate":
            // WorkManager-driven polling is Android only. iOS refreshes
            // through WidgetKit timelines and push updates instead. A typed
            // error rather than `notImplemented`, so Dart can tell "this
            // platform cannot" apart from "the plugin is missing".
            result(FlutterError(
                code: "unsupported",
                message: "\(call.method) is Android only; use configureTimelineRefresh or widget push updates on iOS",
                details: nil
            ))
        case "requestPinWidget":
            // iOS has no API for an app to place a widget; the user adds it
            // from the home screen.
            result(false)
        case "getInstalledWidgets":
            WidgetCenter.shared.getCurrentConfigurations { outcome in
                let widgets: [[String: Any]]
                switch outcome {
                case .success(let infos):
                    widgets = infos.compactMap {
                        GlanceInstalledWidget.map(kind: $0.kind, family: String(describing: $0.family))
                    }
                case .failure:
                    widgets = []
                }
                DispatchQueue.main.async { result(widgets) }
            }
        case "getInitialLaunchAction":
            result(GlanceWidgetIosPlugin.initialLaunchAction)
        case "registerBackgroundCallback":
            handleRegisterBackgroundCallback(call, result: result)
        case "completeWidgetConfiguration":
            // iOS handles configuration differently through the system.
            result(true)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Live Activities

    /// Routes the four Live Activity calls.
    ///
    /// Kept in one handler because they share the same two guards -- the OS
    /// version and the authorization -- and because the whole surface is
    /// unavailable below iOS 16.2, which is easier to state once.
    private func handleLiveActivity(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
#if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else {
            replyUnsupported(call, result: result)
            return
        }
        if call.method == "areLiveActivitiesEnabled" {
            result(GlanceLiveActivityManager.areEnabled)
            return
        }
        let args = call.arguments as? [String: Any]
        if call.method == "endAllLiveActivities" {
            let dismissal = args?["dismissal"] as? String ?? "standard"
            Task {
                await GlanceLiveActivityManager.endAll(dismissal: dismissal)
                result(true)
            }
            return
        }
        let options = GlanceLiveActivityOptions.from(args)
        guard let activityId = args?["activityId"] as? String, !activityId.isEmpty else {
            result(FlutterError(code: "INVALID_ARGS", message: "activityId is required", details: nil))
            return
        }
        if call.method == "isLiveActivityRunning" {
            result(GlanceLiveActivityManager.isRunning(activityId))
            return
        }
        do {
            switch call.method {
            case "startLiveActivity":
                let state = try GlanceActivityAttributes.ContentState.from(args?["content"])
                try GlanceLiveActivityManager.start(activityId: activityId, state: state, options: options)
                result(true)
            case "updateLiveActivity":
                let state = try GlanceActivityAttributes.ContentState.from(args?["content"])
                Task {
                    await self.finish(result) {
                        try await GlanceLiveActivityManager.update(
                            activityId: activityId,
                            state: state,
                            options: options
                        )
                    }
                }
            default:
                // `content` is optional when ending: without one the activity
                // freezes on whatever it last showed.
                let state = args?["content"].map { try? GlanceActivityAttributes.ContentState.from($0) } ?? nil
                let dismissal = args?["dismissal"] as? String ?? "standard"
                Task {
                    await self.finish(result) {
                        try await GlanceLiveActivityManager.end(
                            activityId: activityId,
                            state: state,
                            dismissal: dismissal
                        )
                    }
                }
            }
        } catch let error as GlanceLiveActivityError {
            result(FlutterError(code: error.rawValue, message: error.message, details: nil))
        } catch {
            result(FlutterError(code: "LIVE_ACTIVITY_FAILED", message: "\(error)", details: nil))
        }
#else
        replyUnsupported(call, result: result)
#endif
    }

    /// Runs an async Live Activity call and answers Dart with its outcome.
    private func finish(_ result: @escaping FlutterResult, _ work: () async throws -> Void) async {
        do {
            try await work()
            result(true)
        } catch let error as GlanceLiveActivityError {
            result(FlutterError(code: error.rawValue, message: error.message, details: nil))
        } catch {
            result(FlutterError(code: "LIVE_ACTIVITY_FAILED", message: "\(error)", details: nil))
        }
    }

    /// An OS too old for `ActivityConfiguration` answers the query with `false`
    /// and refuses the three mutating calls, rather than reporting a success
    /// that put nothing on screen.
    private func replyUnsupported(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        if call.method == "areLiveActivitiesEnabled" || call.method == "isLiveActivityRunning" {
            result(false)
        } else {
            result(FlutterError(
                code: GlanceLiveActivityError.unsupportedVersion.rawValue,
                message: GlanceLiveActivityError.unsupportedVersion.message,
                details: nil
            ))
        }
    }

    // MARK: - Method Handlers

    /// Answers the Dart caller with what the manager actually returned.
    ///
    /// The fire-and-forget `updateXWidget` helpers discard their `GlanceResult`,
    /// so every update used to report success even when App Group storage was
    /// unreachable and nothing was written. Everything routed through here
    /// reports the real outcome instead.
    private func reply(_ result: @escaping FlutterResult, _ outcome: GlanceResult) {
        switch outcome {
        case .success:
            result(true)
        case .failure(let code, let message):
            result(FlutterError(code: code, message: message, details: nil))
        }
    }

    // MARK: - Batch

    /// Entries are applied one after another rather than at once. They all
    /// write to the same App Group container, and the win a batch is after is
    /// the single channel round trip, not parallelism.
    private let batchQueue = DispatchQueue(label: "dev.glance.widget.batch")

    private func handleUpdateBatch(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch GlanceBatchRequest.parse(call.arguments) {
        case .invalid(let reason):
            result(FlutterError(code: "INVALID_ARGS", message: reason, details: nil))
        case .ok(let entries):
            applyBatch(entries, from: 0, failures: [], result: result)
        }
    }

    /// Applies [entries] from [index] on, collecting the ones that failed.
    ///
    /// A batch does not stop at the first failure. One widget missing from the
    /// home screen is not a reason to leave the rest showing stale data, so
    /// every entry is attempted and the failures travel back together; Dart
    /// turns a non-empty list into a `GlanceWidgetBatchException`.
    ///
    /// Each step hops through `batchQueue` rather than calling the next one
    /// directly. Six of the seven templates finish synchronously, so a direct
    /// call would put the whole batch on one stack -- fine for twenty widgets
    /// and not fine for a caller that sends thousands.
    private func applyBatch(
        _ entries: [GlanceBatchEntry],
        from index: Int,
        failures: [[String: Any]],
        result: @escaping FlutterResult
    ) {
        guard index < entries.count else {
            // A FlutterResult must be called on the main thread, and the image
            // template answers from a background queue.
            DispatchQueue.main.async { result(["failures": failures]) }
            return
        }

        let entry = entries[index]
        apply(entry) { outcome in
            var collected = failures
            if case .failure(let code, let message) = outcome {
                collected.append([
                    "widgetId": entry.widgetId,
                    "message": message,
                    "code": code,
                ])
            }
            self.batchQueue.async {
                self.applyBatch(entries, from: index + 1, failures: collected, result: result)
            }
        }
    }

    /// Applies one entry, choosing the template handler by name.
    ///
    /// A template this build does not know is that one widget's failure rather
    /// than the batch's: a newer Dart side talking to an older plugin should
    /// still get its other widgets updated.
    private func apply(_ entry: GlanceBatchEntry, completion: @escaping (GlanceResult) -> Void) {
        switch entry.template {
        case "simple":
            completion(widgetManager.updateSimpleWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "progress":
            completion(widgetManager.updateProgressWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "list":
            completion(widgetManager.updateListWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "calendar":
            completion(widgetManager.updateCalendarWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "chart":
            completion(widgetManager.updateChartWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "gauge":
            completion(widgetManager.updateGaugeWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme))
        case "image":
            // The only template that needs the network, so the only one that
            // cannot answer synchronously.
            widgetManager.updateImageWidgetWithResult(
                widgetId: entry.widgetId, data: entry.data, theme: entry.theme,
                completion: completion)
        default:
            completion(.failure(
                code: "UNKNOWN_TEMPLATE",
                message: "This version of glance_widget_ios does not know the template '\(entry.template)'"))
        }
    }

    private func handleUpdateSimpleWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateSimpleWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleUpdateProgressWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateProgressWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleUpdateListWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateListWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleUpdateCalendarWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateCalendarWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleUpdateImageWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        // Answers on a background queue once the image has been fetched and
        // downsampled, so the reply is hopped back to the main thread: a
        // FlutterResult must be called there.
        widgetManager.updateImageWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ) { outcome in
            DispatchQueue.main.async { self.reply(result, outcome) }
        }
    }

    private func handleUpdateChartWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateChartWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleUpdateGaugeWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let data = args["data"] as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or data", details: nil))
            return
        }

        let theme = args["theme"] as? [String: Any]
        reply(result, widgetManager.updateGaugeWidgetWithResult(
            widgetId: widgetId, data: data, theme: theme
        ))
    }

    private func handleSetGlobalTheme(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let theme = call.arguments as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing theme data", details: nil))
            return
        }

        widgetManager.setGlobalTheme(theme)
        result(true)
    }

    private func handleForceRefreshAll(result: @escaping FlutterResult) {
        // This is the key insight from WWDC 2025:
        // When called while app is in foreground, this has NO budget limit!
        widgetManager.forceRefreshAll()
        result(true)
    }

    private func handleGetActiveWidgetIds(result: @escaping FlutterResult) {
        let ids = widgetManager.getActiveWidgetIds()
        result(ids)
    }

    /// Answers with the record of what one widget is showing, as text.
    ///
    /// A JSON string rather than a dictionary: the standard codec would nest it
    /// as `Map<Object?, Object?>` on the Dart side, and Android's JSON reader
    /// hands back every number as a `Double`. One string both platforms write
    /// the same way leaves Dart with one parser instead of two.
    ///
    /// `nil` means there is no record -- never written, or forgotten. It is not
    /// the answer for a record that cannot be read; that one reaches Dart
    /// intact and fails there, loudly.
    private func handleGetWidgetData(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              !widgetId.isEmpty else {
            result(FlutterError(
                code: "INVALID_ARGUMENTS",
                message: "getWidgetData requires a non-empty widgetId",
                details: nil
            ))
            return
        }

        result(widgetManager.widgetRecord(widgetId))
    }

    private func handleForgetWidget(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              !widgetId.isEmpty else {
            result(FlutterError(
                code: "INVALID_ARGUMENTS",
                message: "forgetWidget requires a non-empty widgetId",
                details: nil
            ))
            return
        }

        widgetManager.forgetWidget(widgetId)
        result(true)
    }

    private func handleGetWidgetPushToken(result: @escaping FlutterResult) {
        let token = widgetManager.getWidgetPushToken()
        result(token)
    }

    private func handleIsWidgetPushSupported(result: @escaping FlutterResult) {
        // Widget Push Updates are only available on iOS 26+
        if #available(iOS 26.0, *) {
            result(true)
        } else {
            result(false)
        }
    }

    private func handleConfigureTimelineRefresh(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String,
              let intervalMinutes = args["intervalMinutes"] as? Int else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId or intervalMinutes", details: nil))
            return
        }

        widgetManager.configureTimelineRefresh(widgetId: widgetId, intervalMinutes: intervalMinutes)
        result(true)
    }

    private func handleCancelTimelineRefresh(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let widgetId = args["widgetId"] as? String else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing widgetId", details: nil))
            return
        }

        widgetManager.cancelTimelineRefresh(widgetId: widgetId)
        result(true)
    }

    // MARK: - FlutterStreamHandler

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        widgetManager.setEventSink(events)
        // Anything the widget extension handled while the app was closed has
        // been waiting for a listener; this is the first moment it has one.
        widgetManager.drainPendingActions()
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        widgetManager.setEventSink(nil)
        return nil
    }
}

// MARK: - URL Handling for Widget Actions

extension GlanceWidgetIosPlugin {
    /// Drains queued widget interactions each time the app comes forward.
    ///
    /// `onListen` covers the launch; this covers the app being backgrounded,
    /// the user ticking a box on the lock screen, and the app being resumed
    /// with the same Dart listener still attached.
    public func applicationDidBecomeActive(_ application: UIApplication) {
        GlanceWidgetIosPlugin.markLaunched()
        widgetManager.drainPendingActions()
    }

    public func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        handleWidgetURL(url)
    }

    /// Turns a `glancewidget://action?...` URL into an event for Dart.
    ///
    /// Answers whether the URL was a widget action, so that a URL meant for
    /// some other part of the app is left to whoever owns it.
    @discardableResult
    func handleWidgetURL(_ url: URL) -> Bool {
        guard let action = GlanceActionURL.parse(url) else { return false }
        GlanceWidgetIosPlugin.recordLaunch(
            GlanceWidgetManager.actionEvent(
                widgetId: action.widgetId,
                actionType: action.type,
                payload: action.eventPayload,
                occurredAt: Date()
            )
        )
        widgetManager.sendActionEvent(
            widgetId: action.widgetId,
            actionType: action.type,
            payload: action.eventPayload
        )
        return true
    }

    /// Handles every widget URL in [urls]; answers whether any was one.
    @discardableResult
    func handleWidgetURLs<S: Sequence>(_ urls: S) -> Bool where S.Element == URL {
        var handled = false
        for url in urls where handleWidgetURL(url) {
            handled = true
        }
        return handled
    }
}

// MARK: - UIScene lifecycle

/// The same three hooks for an app that has adopted UIScene. Under a scene
/// lifecycle UIKit never calls `application(_:open:options:)`: a tap on a
/// widget that opens the app reaches the scene instead, and before this the
/// event never got to Dart at all.
///
/// The selectors are spelled out because the protocol is attached at runtime
/// (see `registerSceneDelegate`) and the engine finds these by selector.
extension GlanceWidgetIosPlugin {
    /// A cold start from a widget tap: the URL arrives with the connection.
    @objc(scene:willConnectToSession:options:)
    public func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions?
    ) -> Bool {
        guard let contexts = connectionOptions?.urlContexts else { return false }
        return handleWidgetURLs(contexts.map(\.url))
    }

    /// A tap while the app is already running.
    @objc(scene:openURLContexts:)
    public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
        handleWidgetURLs(URLContexts.map(\.url))
    }

    /// The scene counterpart of `applicationDidBecomeActive(_:)`.
    @objc(sceneDidBecomeActive:)
    public func sceneDidBecomeActive(_ scene: UIScene) {
        GlanceWidgetIosPlugin.markLaunched()
        widgetManager.drainPendingActions()
    }
}

/// Streams Live Activity push tokens and state changes to Dart.
final class GlanceLiveActivityStreamHandler: NSObject, FlutterStreamHandler {
    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
#if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            GlanceLiveActivityObserver.shared.setSink { events($0) }
        }
#endif
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
#if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            GlanceLiveActivityObserver.shared.setSink(nil)
        }
#endif
        return nil
    }
}
