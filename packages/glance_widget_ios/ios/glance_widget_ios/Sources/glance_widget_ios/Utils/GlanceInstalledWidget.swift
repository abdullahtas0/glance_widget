import Foundation

/// A placed widget, as `getInstalledWidgets` reports it to Dart.
enum GlanceInstalledWidget {

    /// The template name Dart uses for a WidgetKit `kind`, or nil for a kind
    /// that is not one of the plugin's templates.
    static func template(forKind kind: String) -> String? {
        switch kind {
        case "SimpleWidget": return "simple"
        case "ProgressWidget": return "progress"
        case "ListWidget": return "list"
        case "CalendarWidget": return "calendar"
        case "ImageWidget": return "image"
        case "ChartWidget": return "chart"
        case "GaugeWidget": return "gauge"
        default: return nil
        }
    }

    /// The map Dart's `GlanceInstalledWidget.fromMap` reads, or nil for a
    /// widget that is not one of the templates.
    ///
    /// `widgetId` is not included: it lives in the widget's configuration
    /// intent, a type declared in the app's extension that the plugin cannot
    /// name.
    static func map(kind: String, family: String) -> [String: Any]? {
        guard let template = template(forKind: kind) else { return nil }
        return ["template": template, "family": family]
    }
}
