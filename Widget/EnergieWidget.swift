import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    var mode: WidgetMode = .now
    var showTodayCost = true
    var showMonthCost = true
    var showLoss = true
}

extension Entry {
    init(_ date: Date, _ snapshot: Snapshot?, _ c: EnergieConfig) {
        self.init(date: date, snapshot: snapshot, mode: c.view,
                  showTodayCost: c.showTodayCost, showMonthCost: c.showMonthCost, showLoss: c.showLoss)
    }
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .placeholder) }

    func snapshot(for configuration: EnergieConfig, in context: Context) async -> Entry {
        Entry(.now, context.isPreview ? .placeholder : Store.load(), configuration)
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
        return Timeline(entries: [Entry(.now, snapshot, configuration)], policy: .after(next))
    }
}

// MARK: - Building blocks

struct Row: View {
    let icon: String
    let color: Color
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 18)
            Text(label).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Text(value).fontWeight(.semibold).monospacedDigit().lineLimit(1)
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
            Label(label, systemImage: icon).font(.caption).foregroundStyle(color).lineLimit(1)
            Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Where today's house energy came from, as one stacked bar.
struct SourceBar: View {
    let parts: [(Double, Color)]
    var body: some View {
        let total = max(parts.map(\.0).reduce(0, +), 0.001)
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    if part.0 > 0 {
                        RoundedRectangle(cornerRadius: 3).fill(part.1)
                            .frame(width: max(3, (geo.size.width - 4) * part.0 / total))
                    }
                }
            }
        }
        .frame(height: 8)
    }
}

struct Values {
    let s: Snapshot
    var exporting: Bool { (s.gridExportW ?? 0) > (s.gridImportW ?? 0) }
    var gridLabel: String { exporting ? L("Export", "Einspeisung") : L("Grid", "Bezug") }
    var grid: String { exporting ? Fmt.kw(s.gridExportW) : Fmt.kw(s.gridImportW) }
    var gridColor: Color { (s.gridImportW ?? 0) > 50 ? .red : .green }
    var batteryLabel: String { (s.batteryW ?? 0) < 0 ? L("Battery charging", "Batterie lädt") : L("Battery", "Batterie") }
}

// MARK: - Now

struct NowView: View {
    let s: Snapshot
    let compact: Bool
    var body: some View {
        let v = Values(s: s)
        if compact {
            VStack(alignment: .leading, spacing: 5) {
                Row(icon: "bolt.fill", color: v.gridColor, label: v.gridLabel, value: v.grid)
                Row(icon: "sun.max.fill", color: .yellow, label: L("Solar", "Sonne"), value: Fmt.kw(s.pvW))
                Row(icon: "battery.75percent", color: .green, label: v.batteryLabel, value: Fmt.kw(s.batteryW))
                Row(icon: "house.fill", color: .blue, label: L("House", "Haus"), value: Fmt.kw(s.houseW))
            }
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
    }
}

// MARK: - Today

struct TodayView: View {
    let t: Snapshot.Today?
    var month: Snapshot.Month? = nil
    var showCost = true
    var showMonth = true
    var showLoss = true
    /// Medium size: today's cost and the month share one row to fit the height.
    var oneCostRow = false
    let compact: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 7) {
            HStack {
                Text(L("Today", "Heute")).font(.caption.weight(.semibold))
                Spacer()
                // House total and conversion loss share the header to save a row.
                let loss = showLoss ? t?.lossKWh : nil
                let house = compact ? nil : t?.houseKWh
                let parts = [house.map { "\(L("House", "Haus")) \(Fmt.kwh($0))" },
                             loss.map { "\(L("Loss", "Verlust")) \(Fmt.kwh($0))" }].compactMap { $0 }
                if !parts.isEmpty {
                    Text(parts.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            SourceBar(parts: [(t?.gridKWh ?? 0, .red), (t?.batteryKWh ?? 0, .green), (t?.pvKWh ?? 0, .yellow)])
            Row(icon: "bolt.fill", color: .red, label: L("Grid", "Bezug"), value: Fmt.kwh(t?.gridKWh))
            Row(icon: "battery.75percent", color: .green, label: L("Battery", "Batterie"), value: Fmt.kwh(t?.batteryKWh))
            Row(icon: "sun.max.fill", color: .yellow, label: L("Solar", "Sonne"), value: Fmt.kwh(t?.pvKWh))
            let today = showCost ? t?.gridCostEUR : nil
            let monthCost = showMonth ? month?.gridCostEUR : nil
            if oneCostRow, let today, let monthCost {
                Row(icon: "eurosign.circle", color: .secondary, label: L("Cost", "Kosten"),
                    value: "\(Fmt.eur(today))  ·  \(L("Month", "Monat")) \(Fmt.eur(monthCost))")
            } else {
                if let today {
                    Row(icon: "eurosign.circle", color: .secondary, label: L("Cost", "Kosten"), value: Fmt.eur(today))
                }
                if let monthCost {
                    Row(icon: "calendar", color: .secondary, label: L("Month", "Monat"), value: Fmt.eur(monthCost))
                }
            }
        }
    }
}

// MARK: - Widget

struct Footer: View {
    let s: Snapshot
    let showPrice: Bool
    var body: some View {
        HStack {
            if let soc = s.soc { Text("\(Int(soc.rounded())) %") }
            if showPrice { Text("· \(Fmt.ct(s.price))/kWh") }
            Spacer()
            Text(s.date.formatted(date: .omitted, time: .standard))
        }
        .font(.caption2).foregroundStyle(.secondary)
    }
}

struct EnergieEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        if let s = entry.snapshot {
            VStack(alignment: .leading, spacing: 8) {
                switch family {
                case .systemLarge, .systemExtraLarge:
                    NowView(s: s, compact: false)
                    Divider()
                    TodayView(t: s.today, month: s.month, showCost: entry.showTodayCost, showMonth: entry.showMonthCost, showLoss: entry.showLoss, compact: false)
                case .systemSmall:
                    if entry.mode == .today { TodayView(t: s.today, month: s.month, showCost: entry.showTodayCost, showMonth: entry.showMonthCost, showLoss: entry.showLoss, compact: true) } else { NowView(s: s, compact: true) }
                default:
                    if entry.mode == .today { TodayView(t: s.today, month: s.month, showCost: entry.showTodayCost, showMonth: entry.showMonthCost, showLoss: entry.showLoss, oneCostRow: true, compact: false) } else { NowView(s: s, compact: false) }
                }
                Spacer(minLength: 0)
                Footer(s: s, showPrice: family != .systemSmall)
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
            EnergieEntryView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Energie")
        .description(L("Grid, solar, battery and house power, now and today.",
                       "Bezug, Sonne, Batterie und Haus – jetzt und heute."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
