import Foundation

@main enum Tests {
    static func main() throws {
        let c = Control(uid: 501, home: URL(fileURLWithPath: "/Users/test"))
        precondition(c.plan(.on, registered: false) == ["bootstrap", "gui/501", "/Users/test/Library/LaunchAgents/org.local.omlx.inference.plist"])
        precondition(c.plan(.on, registered: true) == ["kickstart", "gui/501/org.local.omlx.inference"])
        precondition(c.plan(.off, registered: true) == ["bootout", "gui/501/org.local.omlx.inference"])
        precondition(c.plan(.off, registered: false) == nil)
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Resources")
        let ru = Localizer(language: "ru", resources: resources)
        let en = Localizer(language: "en", resources: resources)
        let loaded = Data(#"{"status":"healthy","engine_pool":{"loaded_count":1,"current_model_memory":21474836480}}"#.utf8)
        let loadedHealth = try Health.decode(loaded)
        precondition(loadedHealth.label(ru) == "Модель в памяти · 20,0 ГиБ", loadedHealth.label(ru))
        precondition(loadedHealth.label(en) == "Model in memory · 20.0 GiB", loadedHealth.label(en))
        let idle = Data(#"{"status":"healthy","engine_pool":{"loaded_count":0,"current_model_memory":0}}"#.utf8)
        let idleHealth = try Health.decode(idle)
        precondition(idleHealth.label(ru) == "Сервер включён · модель не загружена")
        precondition(idleHealth.label(en) == "Server on · no model loaded")
        do { _ = try Health.decode(Data(#"{"status":"healthy"}"#.utf8)); fatalError("Invalid health accepted") } catch is DecodingError {}
        // Status line selection is unchanged; only its wording is localized.
        precondition(Control.statusText(job: (true, true), health: nil, en) == "Server running · API not responding")
        precondition(Control.statusText(job: (true, false), health: nil, en) == "Server off")
        precondition(Control.statusText(job: (false, false), health: nil, ru) == "Сервер выключен")
        precondition(Control.statusText(job: (false, false), health: idleHealth, en) == "Server on · no model loaded")
        precondition(Control.progressText(.on, en) == "Server starting…")
        precondition(Control.progressText(.off, ru) == "Сервер останавливается…")
        precondition(Control.errorText("  boom\n", en) == "Error: boom", "raw OS text is kept, trimmed")
        precondition(Control.errorText("", ru) == "Ошибка: launchctl")
        precondition(Control.errorText(String(repeating: "x", count: 400), en) == "Error: " + String(repeating: "x", count: 160))
        print("Control: 17 checks passed")
    }
}
