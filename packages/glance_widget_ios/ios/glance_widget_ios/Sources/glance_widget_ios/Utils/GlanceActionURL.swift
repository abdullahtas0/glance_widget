import Foundation

/// A widget interaction carried in a `glancewidget://action?...` URL.
///
/// The templates build these with `URLComponents`, so every value arrives
/// percent-encoded and is read back by name here. Two things used to go wrong
/// with the old parser:
///
///  - every value that looked like a number was turned into an `Int`, so a
///    widget called `"42"` produced an event whose `widgetId` was not a
///    `String` -- and was then dropped without a word;
///  - the templates interpolated the id into the URL unescaped, so an id such
///    as `"a&b"` was cut in two at the `&`.
///
/// `widgetId` and `type` are always strings. Only the two index parameters are
/// numbers; everything else is passed through as the string it was.
struct GlanceActionURL: Equatable {
    static let scheme = "glancewidget"
    static let host = "action"

    /// Query parameters whose values are integers on the Dart side.
    static let integerParameters: Set<String> = ["itemIndex", "index"]

    let widgetId: String
    let type: String
    let payload: [String: AnyHashable]

    /// Reads [url], or answers `nil` for a URL that is not a widget action.
    static func parse(_ url: URL) -> GlanceActionURL? {
        guard url.scheme == scheme, url.host == host,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }

        var widgetId: String?
        var type: String?
        var payload: [String: AnyHashable] = [:]
        for item in components.queryItems ?? [] {
            guard let value = item.value else { continue }
            switch item.name {
            case "widgetId":
                widgetId = value
            case "type":
                type = value
            case let name where integerParameters.contains(name):
                if let number = Int(value) { payload[name] = number }
            default:
                payload[item.name] = value
            }
        }

        guard let widgetId, !widgetId.isEmpty, let type, !type.isEmpty else { return nil }
        return GlanceActionURL(widgetId: widgetId, type: type, payload: payload)
    }

    /// The payload as the event channel sends it, or `nil` when empty.
    var eventPayload: [String: Any]? {
        payload.isEmpty ? nil : payload.mapValues { $0 as Any }
    }
}
