import AppKit
import ServiceManagement
import WidgetKit

/// Background agent: fetches the /now endpoint every 30 s into the shared app-group
/// file and asks WidgetKit to refresh. macOS still decides how often the
/// desktop widget actually redraws (typically every few minutes).
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? SMAppService.mainApp.register()   // start at login
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item?.button?.image = NSImage(systemSymbolName: "bolt.circle", accessibilityDescription: "Energie")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: L("Refresh now", "Jetzt aktualisieren"), action: #selector(refresh), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: L("Endpoint…", "Endpoint…"), action: #selector(editEndpoint), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit", "Beenden"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for entry in menu.items where entry.action != #selector(NSApplication.terminate(_:)) { entry.target = self }
        item?.menu = menu
        Task { await loop() }
    }

    /// Polls at the interval chosen in the widget settings (default 5 s).
    private func loop() async {
        var interval = RefreshInterval.s5
        var tick = 0
        while true {
            if tick % 10 == 0, let chosen = await WidgetCenter.shared.energieInterval() { interval = chosen }
            tick += 1
            await refreshNow()
            try? await Task.sleep(for: .seconds(interval.seconds))
        }
    }

    @objc func editEndpoint() {
        let alert = NSAlert()
        alert.messageText = L("Endpoint URL", "Endpoint-URL")
        alert.informativeText = L("URL that returns the /now JSON, e.g. http://192.168.0.10:5080/now",
                                  "URL, die das /now-JSON liefert, z. B. http://192.168.0.10:5080/now")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = Store.endpoint?.absoluteString ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: L("Cancel", "Abbrechen"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespaces)
        Store.endpoint = text.isEmpty ? nil : URL(string: text)
        refresh()
    }

    @objc func refresh() { Task { await refreshNow() } }

    private func refreshNow() async {
        guard let (s, data) = try? await Store.fetch() else {
            await MainActor.run { self.item?.button?.title = " –" }
            return
        }
        Store.save(data)
        WidgetCenter.shared.reloadTimelines(ofKind: "EnergieWidget")
        await MainActor.run { self.item?.button?.title = " " + Fmt.kw(s.houseW) }
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
