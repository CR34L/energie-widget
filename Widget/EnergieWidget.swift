import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .placeholder) }

    func snapshot(for configuration: EnergieConfig, in context: Context) async -> Entry {
        Entry(date: .now, snapshot: context.isPreview ? .placeholder : Store.load())
    }

    func timeline(for configuration: EnergieConfig, in context: Context) async -> Timeline<Entry> {
        // Fresh from the endpoint if the extension may reach it, else what the app stored.
        var snapshot = Store.load()
        if let (fresh, data) = try? await Store.fetch() {
            snapshot = fresh
            Store.save(data)
        }
        // macOS may redraw less often than asked; the app also triggers reloads
        // at this interval while it runs.
        let next = Date.now.addingTimeInterval(configuration.interval.seconds)
        return Timeline(entries: [Entry(date: .now, snapshot: snapshot)], policy: .after(next))
    }
}

struct Row: View {
    let icon: String
    let color: Color
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 18)
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(size: 13))
    }
}

struct Tile: View {
    let icon: String
    let color: Color
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(label, systemImage: icon).font(.caption).foregroundStyle(color)
            Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Values {
    let s: Snapshot
    var gridLabel: String { (s.gridExportW ?? 0) > (s.gridImportW ?? 0) ? L("Export", "Einspeisung") : L("Grid", "Bezug") }
    var grid: String {
        (s.gridExportW ?? 0) > (s.gridImportW ?? 0) ? Fmt.kw(s.gridExportW) : Fmt.kw(s.gridImportW)
    }
    var batteryLabel: String { (s.batteryW ?? 0) < 0 ? L("Battery charging", "Batterie lädt") : L("Battery", "Batterie") }
    var gridColor: Color { (s.gridImportW ?? 0) > 50 ? .red : .green }
}

struct EnergieView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        if let s = entry.snapshot {
            let v = Values(s: s)
            VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : 8) {
                if family == .systemSmall {
                    Row(icon: "bolt.fill", color: v.gridColor, label: v.gridLabel, value: v.grid)
                    Row(icon: "sun.max.fill", color: .yellow, label: L("Solar", "Sonne"), value: Fmt.kw(s.pvW))
                    Row(icon: "battery.75percent", color: .green, label: v.batteryLabel, value: Fmt.kw(s.batteryW))
                    Row(icon: "house.fill", color: .blue, label: L("House", "Haus"), value: Fmt.kw(s.houseW))
                } else {
                    Grid(horizontalSpacing: 12, verticalSpacing: 8) {
                        GridRow {
                            Tile(icon: "bolt.fill", color: v.gridColor, label: v.gridLabel, value: v.grid)
                            Tile(icon: "sun.max.fill", color: .yellow, label: L("Solar", "Sonne"), value: Fmt.kw(s.pvW))
                        }
                        GridRow {
                            Tile(icon: "battery.75percent", color: .green, label: v.batteryLabel, value: Fmt.kw(s.batteryW))
                            Tile(icon: "house.fill", color: .blue, label: L("House", "Haus"), value: Fmt.kw(s.houseW))
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    if let soc = s.soc { Text("\(Int(soc.rounded())) %") }
                    if family != .systemSmall { Text("· \(Fmt.ct(s.price))/kWh") }
                    Spacer()
                    Text(s.date.formatted(date: .omitted, time: .standard))
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "bolt.slash").font(.title2)
                Text(L("No data", "Keine Daten")).font(.caption)
            }
            .foregroundStyle(.secondary)
        }
    }
}

@main
struct EnergieWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "EnergieWidget", intent: EnergieConfig.self, provider: Provider()) { entry in
            EnergieView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Energie")
        .description(L("Grid, solar, battery and house power.", "Bezug, Sonne, Batterie und Hausverbrauch."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
