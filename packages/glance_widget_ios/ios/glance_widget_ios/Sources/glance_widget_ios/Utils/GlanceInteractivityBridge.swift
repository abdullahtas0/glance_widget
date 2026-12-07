import Foundation

/// Hands interactions the widget extension queued to the Dart callback
/// registered with `GlanceWidget.registerInteractivityCallback`.
///
/// iOS has no way to start a Flutter isolate from a widget button: the button's
/// `AppIntent` runs in the extension. So the callback runs in the app's own
/// isolate, the next time the app is running and has registered it -- Dart
/// installs the `glance_widget/background` handler before it tells the plugin
/// the handle, which is what makes it safe to send from then on.
///
/// Actions drained before that moment (the queue is drained as soon as the
/// event stream gets a listener, which can come first) are held here in memory
/// and sent once the registration arrives.
public final class GlanceInteractivityBridge {

    /// Sends `onInteraction` with its arguments to Dart.
    public typealias Invoke = (_ method: String, _ arguments: [String: Any]) -> Void

    /// The most actions held while no callback is registered.
    public static let backlogCapacity = 32

    private let invoke: Invoke
    private let lock = NSLock()
    private var callbackHandle: Int64?
    private var backlog: [[String: Any]] = []

    /// Creates a bridge that sends through `invoke`.
    public init(invoke: @escaping Invoke) {
        self.invoke = invoke
    }

    /// Whether a callback has been registered by the running app.
    public var isRegistered: Bool {
        lock.lock()
        defer { lock.unlock() }
        return callbackHandle != nil
    }

    /// Records the callback Dart registered and sends anything held for it.
    public func register(callbackHandle: Int64) {
        lock.lock()
        self.callbackHandle = callbackHandle
        let held = backlog
        backlog.removeAll()
        lock.unlock()
        held.forEach { send($0, handle: callbackHandle) }
    }

    /// Passes [event] to the callback, or holds it until there is one.
    public func deliver(_ event: [String: Any]) {
        lock.lock()
        guard let handle = callbackHandle else {
            backlog.append(event)
            if backlog.count > GlanceInteractivityBridge.backlogCapacity {
                backlog.removeFirst(backlog.count - GlanceInteractivityBridge.backlogCapacity)
            }
            lock.unlock()
            return
        }
        lock.unlock()
        send(event, handle: handle)
    }

    private func send(_ event: [String: Any], handle: Int64) {
        invoke("onInteraction", ["callbackHandle": NSNumber(value: handle), "action": event])
    }
}
