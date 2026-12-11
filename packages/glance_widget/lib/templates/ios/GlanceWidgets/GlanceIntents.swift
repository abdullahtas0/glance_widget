import AppIntents
import Foundation
import SwiftUI
import WidgetKit

// MARK: - Intent

/// Runs when a `GlanceButton` on a widget is pressed, without opening the app.
///
/// The intent runs inside this extension, which cannot reach the Flutter
/// isolate: the app may not be running at all. So it does two things here and
/// leaves the rest to the app:
///
/// 1. It applies the change the widget should show right away, through
///    `GlanceIntentState`, so the tap does not look ignored.
/// 2. It queues the press. The plugin hands the queue to the callback
///    registered with `GlanceWidget.registerInteractivityCallback` -- and to
///    `GlanceWidget.onAction` -- the next time the app runs. On iOS that is the
///    next launch or background wake, never "instantly"; Android can start a
///    background isolate on the spot, iOS cannot.
struct GlanceActionIntent: AppIntent {
    static var title: LocalizedStringResource { "Widget Button" }

    /// A widget's button, not something to offer in Shortcuts or Spotlight.
    static var isDiscoverable: Bool { false }

    /// The point of a widget button is that the app stays closed.
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "Widget")
    var widgetId: String

    @Parameter(title: "Action")
    var actionId: String

    init() {}

    /// Builds the intent the button `actionId` on `widgetId` runs.
    init(widgetId: String, actionId: String) {
        self.widgetId = widgetId
        self.actionId = actionId
    }

    func perform() async throws -> some IntentResult {
        WidgetStorage.shared.pressButton(widgetId: widgetId, actionId: actionId)
        // The intent does not know which template the button sits on, and the
        // two that carry buttons are cheap to reload.
        WidgetCenter.shared.reloadTimelines(ofKind: "SimpleWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "ProgressWidget")
        return .result()
    }
}

// MARK: - State

/// The changes a button can make to stored widget data on its own.
///
/// Kept as plain functions so they can be checked without an App Group or a
/// widget host. Anything not covered here is the app's job, in its callback;
/// edit `counterValue(after:current:)` or add your own case for the presses
/// your widget should reflect before the app runs.
enum GlanceIntentState {

    /// The queue entry for a press of `actionId` on `widgetId`.
    ///
    /// The type is `tap` with the button's id in the payload -- the same shape
    /// Android reports -- so one Dart callback handles both platforms.
    static func buttonPress(widgetId: String, actionId: String, at timestamp: Double) -> GlancePendingAction {
        GlancePendingAction(
            widgetId: widgetId,
            type: "tap",
            payload: ["actionId": actionId],
            timestamp: timestamp
        )
    }

    /// The value a counter shows after `actionId`, or `nil` when the press is
    /// not a counter step or `current` is not a whole number.
    ///
    /// `increment`, `decrement` and `reset` are the ids the example's counter
    /// uses; the app's callback makes the same change when it runs, so the two
    /// agree.
    static func counterValue(after actionId: String, current: String) -> String? {
        if actionId == "reset" { return "0" }
        guard let value = Int(current.trimmingCharacters(in: .whitespaces)) else { return nil }
        switch actionId {
        case "increment": return String(value + 1)
        case "decrement": return String(value - 1)
        default: return nil
        }
    }

    /// `data` showing `value` instead of its own, stamped `timestamp`.
    static func simple(_ data: SimpleWidgetData, showing value: String, at timestamp: Double) -> SimpleWidgetData {
        SimpleWidgetData(
            widgetId: data.widgetId,
            title: data.title,
            value: value,
            subtitle: data.subtitle,
            subtitleColor: data.subtitleColor,
            iconName: data.iconName,
            iconBase64: data.iconBase64,
            deepLinkUri: data.deepLinkUri,
            timestamp: timestamp,
            theme: data.theme,
            actions: data.actions
        )
    }
}

extension WidgetStorage {

    /// Applies what `GlanceIntentState` can of a press, then queues it.
    func pressButton(widgetId: String, actionId: String) {
        let now = Date().timeIntervalSince1970
        if let defaults = userDefaults,
           let data = loadSimpleWidget(widgetId: widgetId),
           data.widgetId == widgetId,
           let next = GlanceIntentState.counterValue(after: actionId, current: data.value),
           let encoded = try? JSONEncoder().encode(GlanceIntentState.simple(data, showing: next, at: now)) {
            defaults.set(encoded, forKey: "simpleWidgetData_\(widgetId)")
        }
        enqueue(GlanceIntentState.buttonPress(widgetId: widgetId, actionId: actionId, at: now))
    }
}

// MARK: - View

/// The row of buttons a Simple or Progress widget shows under its content.
struct GlanceButtonRow: View {
    let widgetId: String
    let buttons: [GlanceButtonData]
    let theme: WidgetThemeData

    var body: some View {
        HStack(spacing: 6) {
            ForEach(buttons, id: \.id) { button in
                Button(intent: GlanceActionIntent(widgetId: widgetId, actionId: button.id)) {
                    HStack(spacing: 3) {
                        if let iconName = button.iconName {
                            Image(systemName: iconName)
                        }
                        Text(button.label)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .foregroundColor(Color(argb: theme.textColor))
                    .background(
                        Capsule().fill(Color(argb: theme.accentColor).opacity(0.25))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
