import Flutter
import Foundation
import Testing
import UIKit
@testable import glance_widget_ios

/// A widget tap reaches Dart as a `glancewidget://action?...` URL that the
/// template builds and the plugin reads. These pin both halves against each
/// other: the template's `GlanceWidgetActionLink` is compiled into this target
/// from the templates directory, the parser comes from the plugin.
///
/// The failures they guard against were all silent. A numeric id came out as
/// an `Int` and the event was dropped; an id with `&` in it was cut in half;
/// and an app on the UIScene lifecycle never got the URL at all.
@Suite(.serialized)
struct GlanceActionURLTests {

    private func parse(_ string: String) throws -> GlanceActionURL? {
        GlanceActionURL.parse(try #require(URL(string: string)))
    }

    // MARK: - Parsing

    @Test("a numeric widgetId stays a String")
    func numericIdIsAString() throws {
        let action = try #require(try parse("glancewidget://action?widgetId=42&type=tap"))

        #expect(action.widgetId == "42")
        #expect(action.type == "tap")
        #expect(action.eventPayload == nil)
    }

    @Test("itemIndex and index become integers, other values stay strings")
    func onlyIndexesAreNumbers() throws {
        let action = try #require(
            try parse("glancewidget://action?widgetId=list&type=itemTap&itemIndex=3&index=1&note=7")
        )

        #expect(action.payload["itemIndex"] == AnyHashable(3))
        #expect(action.payload["index"] == AnyHashable(1))
        #expect(action.payload["note"] == AnyHashable("7"))
    }

    @Test("a URL that is not a widget action is left alone")
    func foreignURLs() throws {
        #expect(try parse("https://example.com/action?widgetId=1&type=tap") == nil)
        #expect(try parse("glancewidget://other?widgetId=1&type=tap") == nil)
        #expect(try parse("glancewidget://action?type=tap") == nil)
        #expect(try parse("glancewidget://action") == nil)
    }

    // MARK: - Template and plugin agree

    @Test("ids with reserved characters survive the round trip", arguments: [
        "a&b", "x y", "50%", "é/ü?#", "widgetId=evil&type=configure",
    ])
    func roundTrip(id: String) throws {
        let url = try #require(GlanceWidgetActionLink.url(widgetId: id, type: "tap"))
        let action = try #require(GlanceActionURL.parse(url))

        #expect(action.widgetId == id)
        #expect(action.type == "tap")
    }

    @Test("the list template's item URL carries its index as a number")
    func itemTapRoundTrip() throws {
        let url = try #require(
            GlanceWidgetActionLink.url(widgetId: "todo", type: "itemTap", extra: ["itemIndex": "2"])
        )
        let action = try #require(GlanceActionURL.parse(url))

        #expect(action.type == "itemTap")
        #expect(action.payload["itemIndex"] == AnyHashable(2))
    }

    @Test("a deep link set by the app wins over the tap action")
    func deepLinkWins() throws {
        let url = GlanceWidgetActionLink.tap(widgetId: "w", deepLinkUri: "myapp://detail/7")
        #expect(url?.absoluteString == "myapp://detail/7")
    }

    // MARK: - Delivery

    @Test("the scene hooks carry the selectors the engine calls")
    func sceneSelectors() {
        let plugin = GlanceWidgetIosPlugin()
        for name in [
            "scene:openURLContexts:",
            "scene:willConnectToSession:options:",
            "sceneDidBecomeActive:",
        ] {
            #expect(plugin.responds(to: NSSelectorFromString(name)), "missing \(name)")
        }
    }

    @Test("a widget URL reaches the event stream as a tap with a String id")
    @MainActor
    func urlReachesDart() async throws {
        let plugin = GlanceWidgetIosPlugin()
        let recorder = EventRecorder()
        _ = plugin.onListen(withArguments: nil, eventSink: recorder.sink)
        defer { _ = plugin.onCancel(withArguments: nil) }

        let url = try #require(GlanceWidgetActionLink.url(widgetId: "42", type: "tap"))
        #expect(plugin.handleWidgetURLs([url]))
        await recorder.settle()

        let event = try #require(recorder.events.last)
        #expect(event["widgetId"] as? String == "42")
        #expect(event["type"] as? String == "tap")
    }

    @Test("a tap that arrives before Dart listens is delivered once it does")
    @MainActor
    func coldStartTapIsKept() async throws {
        let plugin = GlanceWidgetIosPlugin()
        _ = plugin.onCancel(withArguments: nil)

        let url = try #require(GlanceWidgetActionLink.url(widgetId: "cold", type: "tap"))
        plugin.handleWidgetURL(url)

        let recorder = EventRecorder()
        _ = plugin.onListen(withArguments: nil, eventSink: recorder.sink)
        defer { _ = plugin.onCancel(withArguments: nil) }
        await recorder.settle()

        #expect(recorder.events.contains { $0["widgetId"] as? String == "cold" })
    }
}

/// Collects what the plugin sends down the event channel.
@MainActor
private final class EventRecorder {
    private(set) var events: [[String: Any]] = []

    var sink: FlutterEventSink {
        { [weak self] event in
            if let map = event as? [String: Any] { self?.events.append(map) }
        }
    }

    /// Lets the main-queue hop inside `sendActionEvent` run.
    func settle() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
