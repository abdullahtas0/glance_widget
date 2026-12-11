import Foundation
import Testing
@testable import glance_widget_ios

/// The widget extension's push handler and the plugin share the token through
/// the App Group. They are written on two sides of a process boundary with no
/// shared code, so a renamed key or a different suite would leave
/// `getWidgetPushToken()` answering nil forever. This target compiles both.
///
/// The handler itself cannot be driven here -- `WidgetPushInfo` has no public
/// initializer -- so these go through the same `GlanceWidgetPushToken.store`
/// it calls.
@Suite(.serialized)
struct GlancePushTokenTests {

    @Test("a token the handler stores is what the plugin reads back")
    func tokenRoundTrip() {
        GlanceWidgetPushToken.store(Data([0x00, 0x0F, 0xA0, 0xFF]))

        #expect(glance_widget_ios.GlanceWidgetManager.shared.getWidgetPushToken() == "000fa0ff")
    }

    @Test("a cleared token is cleared for the plugin too")
    func tokenCleared() {
        GlanceWidgetPushToken.store(Data([0x01]))
        GlanceWidgetPushToken.store(nil)

        #expect(glance_widget_ios.GlanceWidgetManager.shared.getWidgetPushToken() == nil)
    }

    @Test("every template registers the push handler")
    func templatesRegister() throws {
        // A configuration without `.pushHandler` is never given a token, which
        // is how this went unnoticed: nothing fails, the token is just nil.
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../glance_widget_ios/example/ios/GlanceWidgets")
            .standardized
        for name in ["Simple", "Progress", "List", "Calendar", "Image", "Chart", "Gauge"] {
            let source = try String(
                contentsOf: directory.appendingPathComponent("\(name)Widget.swift"),
                encoding: .utf8
            )
            #expect(source.contains(".glancePushUpdates()"), "\(name)Widget does not register it")
        }
    }
}
