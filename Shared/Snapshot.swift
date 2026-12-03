import Foundation

/// One reading from the /now endpoint (JSON, see README).
/// Grid is the utility meter (e.g. Tibber Pulse); PV, battery and house come
/// from the inverter (e.g. Victron). All values in watts.
struct Snapshot: Codable, Equatable {
    var time: Int
    var gridImportW: Double?
    var gridExportW: Double?
    var gridSource: String?
    var pvW: Double?
    var batteryW: Double?      // + = Entnahme (discharge), - = Laden
    var houseW: Double?
    var soc: Double?
    var price: Double?         // EUR/kWh
    var today: Today?
    var month: Month?

    /// Month to date (e.g. from the electricity supplier). Optional in the JSON.
    struct Month: Codable, Equatable {
        var gridKWh: Double?
        var gridCostEUR: Double?
        enum CodingKeys: String, CodingKey { case gridKWh = "grid_kwh", gridCostEUR = "grid_cost_eur" }
    }

    /// Energy since local midnight, kWh. Optional in the JSON.
    struct Today: Codable, Equatable {
        var gridKWh: Double?
        var batteryKWh: Double?
        var pvKWh: Double?
        var houseKWh: Double?
        var gridCostEUR: Double?
        var lossKWh: Double?       // inverter/charger conversion loss

        enum CodingKeys: String, CodingKey {
            case gridKWh = "grid_kwh", batteryKWh = "battery_kwh", pvKWh = "pv_kwh"
            case houseKWh = "house_kwh", gridCostEUR = "grid_cost_eur", lossKWh = "loss_kwh"
        }
    }

    enum CodingKeys: String, CodingKey {
        case time, soc, price, today, month
        case gridImportW = "grid_import_w", gridExportW = "grid_export_w", gridSource = "grid_source"
        case pvW = "pv_w", batteryW = "battery_w", houseW = "house_w"
    }

    var date: Date { Date(timeIntervalSince1970: TimeInterval(time)) }

    static let placeholder = Snapshot(time: Int(Date().timeIntervalSince1970), gridImportW: 120,
                                      gridExportW: 0, gridSource: "tibber", pvW: 1850, batteryW: 640,
                                      houseW: 2400, soc: 78, price: 0.31,
                                      today: Today(gridKWh: 4.7, batteryKWh: 2.5, pvKWh: 2.2,
                                                   houseKWh: 5.9, gridCostEUR: 2.32, lossKWh: 0.74),
                                      month: Month(gridKWh: 55.5, gridCostEUR: 25.81))
}

enum Store {
    /// "<TEAMID>.<bundle prefix>", filled in from the build settings.
    static let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String ?? ""
    static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// Set from the menu bar; falls back to ENERGIE_DEFAULT_ENDPOINT from the build.
    static var endpoint: URL? {
        get {
            let stored = defaults?.string(forKey: "endpoint")
            let builtIn = Bundle.main.object(forInfoDictionaryKey: "DefaultEndpoint") as? String
            let text = (stored?.isEmpty == false ? stored : builtIn) ?? ""
            return text.isEmpty ? nil : URL(string: text)
        }
        set { defaults?.set(newValue?.absoluteString, forKey: "endpoint") }
    }

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("now.json")
    }

    static func load() -> Snapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    static func save(_ data: Data) {
        guard let url = fileURL else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Fetch the endpoint. Returns the raw JSON too so it can be stored as-is.
    static func fetch() async throws -> (Snapshot, Data) {
        guard let endpoint else { throw URLError(.badURL) }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return (try JSONDecoder().decode(Snapshot.self, from: data), data)
    }
}

enum Fmt {
    static func kw(_ w: Double?) -> String {
        guard let w else { return "–" }
        let a = abs(w)
        if a < 1000 { return "\(Int(a.rounded())) W" }
        return String(format: "%.1f kW", a / 1000).replacingOccurrences(of: ".", with: ",")
    }
    static func kwh(_ v: Double?) -> String {
        guard let v else { return "–" }
        return String(format: "%.1f kWh", v).replacingOccurrences(of: ".", with: ",")
    }
    static func eur(_ v: Double?) -> String {
        guard let v else { return "–" }
        return String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
    static func ct(_ eur: Double?) -> String {
        guard let eur else { return "–" }
        return String(format: "%.1f ct", eur * 100).replacingOccurrences(of: ".", with: ",")
    }
}

/// German when the system prefers German, English otherwise.
func L(_ en: String, _ de: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("de") == true ? de : en
}
