import Foundation
import Testing
@testable import glance_widget_ios

private typealias PluginQueue = glance_widget_ios.GlanceActionQueue

/// The widget button path on iOS 17: `GlanceActionIntent` in the extension,
/// the queue in between, and `GlanceInteractivityBridge` handing it to Dart.
///
/// `GlanceIntents.swift` is compiled into this target straight from the
/// templates directory, so the intent tested here is the one that ships.
/// Serialized: the intent writes to the shared App Group store.
@Suite(.serialized)
struct GlanceIntentsTests {

    private let defaults = UserDefaults(suiteName: AppConfig.appGroupId)!

    private func clearQueue() {
        defaults.removeObject(forKey: "pendingWidgetActions")
    }

    private func queued() -> [glance_widget_ios.GlancePendingAction] {
        PluginQueue.decode(defaults.array(forKey: "pendingWidgetActions") as? [Data] ?? [])
    }

    private func storeCounter(_ id: String, value: String) throws {
        let data = SimpleWidgetData(
            widgetId: id,
            title: "Counter",
            value: value,
            subtitle: nil,
            subtitleColor: nil,
            iconName: nil,
            iconBase64: nil,
            deepLinkUri: nil,
            timestamp: 1,
            theme: nil,
            actions: [GlanceButtonData(id: "increment", label: "+1", iconName: nil)]
        )
        defaults.set(try JSONEncoder().encode(data), forKey: "simpleWidgetData_\(id)")
    }

    // MARK: - perform()

    @Test("perform() queues the press for the app")
    func performQueues() async throws {
        clearQueue()
        defer { clearQueue() }

        _ = try await GlanceActionIntent(widgetId: "intent-test", actionId: "save").perform()

        let action = try #require(queued().last)
        #expect(action.widgetId == "intent-test")
        #expect(action.type == "tap")
        #expect(action.payload == ["actionId": "save"])
    }

    @Test("perform() steps a counter the widget shows, before the app runs")
    func performStepsCounter() async throws {
        clearQueue()
        let id = "intent-counter-test"
        try storeCounter(id, value: "4")
        defer {
            clearQueue()
            defaults.removeObject(forKey: "simpleWidgetData_\(id)")
        }

        _ = try await GlanceActionIntent(widgetId: id, actionId: "increment").perform()

        let stored = try #require(WidgetStorage.shared.loadSimpleWidget(widgetId: id))
        #expect(stored.value == "5")
        #expect(stored.actions?.map(\.id) == ["increment"])
        #expect(queued().count == 1)
    }

    // MARK: - State

    @Test("counter steps", arguments: [
        ("increment", "4", "5"),
        ("decrement", "0", "-1"),
        ("reset", "17", "0"),
        ("reset", "not a number", "0"),
    ])
    func counterSteps(actionId: String, current: String, expected: String) {
        #expect(GlanceIntentState.counterValue(after: actionId, current: current) == expected)
    }

    @Test("a press that is not a counter step, or a value that is not a number, changes nothing")
    func counterLeavesOthersAlone() {
        #expect(GlanceIntentState.counterValue(after: "share", current: "4") == nil)
        #expect(GlanceIntentState.counterValue(after: "increment", current: "$4") == nil)
    }

    @Test("a queued press reaches Dart as a tap carrying the button id")
    func pressShape() throws {
        let press = GlanceIntentState.buttonPress(widgetId: "w", actionId: "increment", at: 5)
        let encoded = try JSONEncoder().encode(press)
        let decoded = try #require(PluginQueue.decode([encoded]).first)

        #expect(decoded.type == "tap")
        #expect(PluginQueue.eventPayload(for: decoded)?["actionId"] as? String == "increment")
    }

    // MARK: - Bridge

    @Test("presses drained before the callback registers are sent once it does")
    func bridgeHoldsUntilRegistered() {
        var sent: [(String, [String: Any])] = []
        let bridge = GlanceInteractivityBridge { sent.append(($0, $1)) }

        bridge.deliver(["widgetId": "a"])
        bridge.deliver(["widgetId": "b"])
        #expect(sent.isEmpty)

        bridge.register(callbackHandle: 42)

        #expect(sent.count == 2)
        #expect(sent.allSatisfy { $0.0 == "onInteraction" })
        #expect((sent[0].1["callbackHandle"] as? NSNumber)?.int64Value == 42)
        #expect((sent[1].1["action"] as? [String: Any])?["widgetId"] as? String == "b")

        bridge.deliver(["widgetId": "c"])
        #expect(sent.count == 3)
    }

    @Test("the backlog keeps only the most recent presses")
    func bridgeBacklogIsCapped() {
        var sent: [[String: Any]] = []
        let bridge = GlanceInteractivityBridge { _, args in sent.append(args) }

        for index in 0..<(GlanceInteractivityBridge.backlogCapacity + 5) {
            bridge.deliver(["index": index])
        }
        bridge.register(callbackHandle: 1)

        #expect(sent.count == GlanceInteractivityBridge.backlogCapacity)
        #expect((sent.first?["action"] as? [String: Any])?["index"] as? Int == 5)
    }

    @Test("registering drains the queue even with no stream listener")
    func registerDrainsWithoutListener() throws {
        clearQueue()
        defer { clearQueue() }
        let press = GlanceIntentState.buttonPress(widgetId: "drain-test", actionId: "go", at: 1)
        defaults.set([try JSONEncoder().encode(press)], forKey: "pendingWidgetActions")

        var seen: [[String: Any]] = []
        let manager = glance_widget_ios.GlanceWidgetManager.shared
        let previous = manager.drainedActionObserver
        manager.drainedActionObserver = { seen.append($0) }
        defer { manager.drainedActionObserver = previous }

        manager.drainPendingActions(evenWithoutListener: true)

        #expect(seen.count == 1)
        #expect(seen.first?["widgetId"] as? String == "drain-test")
        #expect((seen.first?["payload"] as? [String: Any])?["actionId"] as? String == "go")
        #expect(queued().isEmpty)
    }
}
