import Foundation

struct Health: Decodable {
    struct Pool: Decodable { let loaded_count: Int; let current_model_memory: UInt64 }
    let status: String
    let engine_pool: Pool
    static func decode(_ data: Data) throws -> Self { try JSONDecoder().decode(Self.self, from: data) }
    var loaded: Bool { engine_pool.loaded_count > 0 }
    func label(_ l: Localizer) -> String {
        guard loaded else { return l[.statusServerOnNoModel] }
        return l.format(.statusModelLoaded, l.gib(Double(engine_pool.current_model_memory) / 1_073_741_824))
    }
}

extension Control {
    /// Status line for a probe result; the same decision table as before localization.
    static func statusText(job: (registered: Bool, running: Bool), health: Health?, _ l: Localizer) -> String {
        health?.label(l) ?? (job.running ? l[.statusAPINotResponding] : l[.statusServerOff])
    }
    static func progressText(_ action: Action, _ l: Localizer) -> String {
        action == .on ? l[.statusStarting] : l[.statusStopping]
    }
    /// Raw launchctl/OS error text stays as the OS produced it; only the prefix is localized.
    static func errorText(_ raw: String, _ l: Localizer) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return l.format(.statusError, text.isEmpty ? "launchctl" : String(text.prefix(160)))
    }
}

struct Control: Sendable {
    enum Action: Sendable { case on, off }
    let uid: UInt32
    let home: URL
    let label = "org.local.omlx.inference"
    var domain: String { "gui/\(uid)" }
    var target: String { "\(domain)/\(label)" }
    var plist: String { home.appendingPathComponent("Library/LaunchAgents/\(label).plist").path }
    let healthURL = URL(string: "http://127.0.0.1:8000/health")!
    func plan(_ action: Action, registered: Bool) -> [String]? {
        switch (action, registered) {
        case (.on, false): ["bootstrap", domain, plist]
        case (.on, true): ["kickstart", target]
        case (.off, true): ["bootout", target]
        case (.off, false): nil
        }
    }
    struct CommandResult { let code: Int32; let output: String }
    func launchctl(_ args: [String]) throws -> CommandResult {
        let task = Process(); let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl"); task.arguments = args
        task.standardOutput = pipe; task.standardError = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return CommandResult(code: task.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
    func job() -> (registered: Bool, running: Bool) {
        guard let r = try? launchctl(["print", target]), r.code == 0 else { return (false, false) }
        return (true, r.output.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == "state = running" })
    }
    func health() async -> Health? {
        let req = URLRequest(url: healthURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let health = try? Health.decode(data), health.status == "healthy" else { return nil }
        return health
    }
}
