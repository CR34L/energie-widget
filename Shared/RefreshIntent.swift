import AppIntents
import WidgetKit

/// Refresh interval, chosen in the widget's "Edit Widget" panel.
enum RefreshInterval: Int, AppEnum, CaseIterable {
    case s1 = 1, s2 = 2, s5 = 5, s10 = 10, s30 = 30

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Refresh"
    static var caseDisplayRepresentations: [RefreshInterval: DisplayRepresentation] = [
        .s1: "1 s", .s2: "2 s", .s5: "5 s", .s10: "10 s", .s30: "30 s",
    ]
    var seconds: TimeInterval { TimeInterval(rawValue) }
}

/// What a small or medium widget shows. The large size shows both.
enum WidgetMode: String, AppEnum, CaseIterable {
    case now, today

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "View"
    static var caseDisplayRepresentations: [WidgetMode: DisplayRepresentation] = [
        .now: "Now", .today: "Today",
    ]
}

struct EnergieConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Energie"
    static var description = IntentDescription("Grid, solar, battery and house power.")

    @Parameter(title: "Refresh", default: .s5)
    var interval: RefreshInterval

    @Parameter(title: "View", default: .now)
    var view: WidgetMode

    @Parameter(title: "Show today's cost", default: true)
    var showTodayCost: Bool

    @Parameter(title: "Show month cost", default: true)
    var showMonthCost: Bool

    @Parameter(title: "Show conversion loss", default: true)
    var showLoss: Bool
}

extension WidgetCenter {
    /// Shortest interval chosen across all placed Energie widgets.
    func energieInterval() async -> RefreshInterval? {
        let infos: [WidgetInfo] = await withCheckedContinuation { done in
            getCurrentConfigurations { result in done.resume(returning: (try? result.get()) ?? []) }
        }
        return infos.filter { $0.kind == "EnergieWidget" }
            .compactMap { $0.widgetConfigurationIntent(of: EnergieConfig.self)?.interval }
            .min { $0.rawValue < $1.rawValue }
    }
}
