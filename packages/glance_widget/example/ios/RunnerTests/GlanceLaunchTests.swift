import Foundation
import Testing
@testable import glance_widget_ios

/// `initialLaunchAction` and `getInstalledWidgets` on iOS.
@Suite(.serialized)
struct GlanceLaunchTests {

    init() {
        GlanceWidgetIosPlugin.resetLaunchRecord()
    }

    @Test("a tap that arrives before the app is active is the launch action")
    func coldStartIsRecorded() throws {
        let plugin = GlanceWidgetIosPlugin()
        let url = try #require(URL(string: "glancewidget://action?widgetId=btc&type=tap"))

        #expect(plugin.handleWidgetURL(url))

        let launch = try #require(GlanceWidgetIosPlugin.initialLaunchAction)
        #expect(launch["widgetId"] as? String == "btc")
        #expect(launch["type"] as? String == "tap")
        GlanceWidgetIosPlugin.resetLaunchRecord()
    }

    @Test("a tap on an app already running is not")
    func warmTapIsNotALaunch() throws {
        let plugin = GlanceWidgetIosPlugin()
        GlanceWidgetIosPlugin.markLaunched()

        _ = plugin.handleWidgetURL(try #require(URL(string: "glancewidget://action?widgetId=btc&type=tap")))

        #expect(GlanceWidgetIosPlugin.initialLaunchAction == nil)
        GlanceWidgetIosPlugin.resetLaunchRecord()
    }

    @Test("only the first tap is the launch action")
    func firstWins() throws {
        let plugin = GlanceWidgetIosPlugin()
        _ = plugin.handleWidgetURL(try #require(URL(string: "glancewidget://action?widgetId=first&type=tap")))
        _ = plugin.handleWidgetURL(try #require(URL(string: "glancewidget://action?widgetId=second&type=tap")))

        #expect(GlanceWidgetIosPlugin.initialLaunchAction?["widgetId"] as? String == "first")
        GlanceWidgetIosPlugin.resetLaunchRecord()
    }

    @Test("installed widgets map WidgetKit kinds to template names")
    func kinds() {
        #expect(GlanceInstalledWidget.map(kind: "GaugeWidget", family: "systemSmall")?["template"] as? String == "gauge")
        #expect(GlanceInstalledWidget.map(kind: "GaugeWidget", family: "systemSmall")?["family"] as? String == "systemSmall")
        #expect(GlanceInstalledWidget.map(kind: "SomeoneElsesWidget", family: "systemSmall") == nil)
        for kind in ["SimpleWidget", "ProgressWidget", "ListWidget", "CalendarWidget", "ImageWidget", "ChartWidget"] {
            #expect(GlanceInstalledWidget.template(forKind: kind) != nil)
        }
    }
}
