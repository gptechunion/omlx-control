import AppKit
import Foundation

@MainActor final class MenuApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    enum StatusState { case checking, progress(Control.Action), probed(job: (registered: Bool, running: Bool), health: Health?), failed(raw: String, active: Bool) }

    let control = Control(uid: getuid(), home: FileManager.default.homeDirectoryForCurrentUser)
    let preference = LanguagePreference()
    var l10n = Localizer.current()
    var item: NSStatusItem!
    let menu = NSMenu()
    let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let heading = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let start = NSMenuItem(title: "", action: #selector(turnOn), keyEquivalent: "")
    let stop = NSMenuItem(title: "", action: #selector(turnOff), keyEquivalent: "")
    let languageItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let languageMenu = NSMenu()
    let quit = NSMenuItem(title: "", action: #selector(quitApp), keyEquivalent: "q")
    var statusState = StatusState.checking
    var lastSample: SystemLoad?
    var busy = false
    var checking = false
    var timer: Timer?
    var sampleTimer: Timer?
    var sampling = false
    let metricRows = (0..<6).map { _ in NSMenuItem(title: "—", action: nil, keyEquivalent: "") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.autoenablesItems = false; menu.delegate = self
        status.isEnabled = false; start.isEnabled = false; stop.isEnabled = false
        menu.addItem(status); menu.addItem(.separator())
        heading.isEnabled = false; menu.addItem(heading)
        for row in metricRows { row.isEnabled = false; menu.addItem(row) }
        menu.addItem(.separator())
        for row in [start, stop] { row.target = self; menu.addItem(row) }
        menu.addItem(.separator())
        languageMenu.autoenablesItems = false
        languageItem.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        languageItem.submenu = languageMenu; menu.addItem(languageItem)
        quit.target = self; menu.addItem(quit); item.menu = menu
        applyLanguage()
        // System Default follows macOS language changes without a restart.
        NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.applyLanguage() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    /// Re-reads the preference and relabels every visible string in place.
    func applyLanguage() {
        l10n = Localizer.current(defaults: preference.defaults)
        heading.title = l10n[.menuSystemLoad]
        start.title = l10n[.actionStart]
        stop.title = l10n[.actionStop]
        quit.title = l10n[.actionQuit]
        languageItem.title = l10n.languageMenuTitle
        rebuildLanguageMenu()
        renderMetrics()
        showState()
    }

    func rebuildLanguageMenu() {
        languageMenu.removeAllItems()
        let setting = preference.setting
        let system = NSMenuItem(title: l10n.systemDefaultTitle(resolved: AppLanguage.resolve(Locale.preferredLanguages)), action: #selector(chooseLanguage(_:)), keyEquivalent: "")
        system.target = self; system.state = setting == .system ? .on : .off
        languageMenu.addItem(system); languageMenu.addItem(.separator())
        for code in AppLanguage.supported {
            let row = NSMenuItem(title: AppLanguage.autonyms[code] ?? code, action: #selector(chooseLanguage(_:)), keyEquivalent: "")
            row.target = self; row.representedObject = code
            row.state = setting == .fixed(code) ? .on : .off
            languageMenu.addItem(row)
        }
    }

    @objc func chooseLanguage(_ sender: NSMenuItem) {
        preference.setting = (sender.representedObject as? String).map { .fixed($0) } ?? .system
        applyLanguage()
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        refresh(); refreshSystem()
        sampleTimer?.invalidate()
        let tick = Timer(timeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshSystem() }
        }
        RunLoop.main.add(tick, forMode: .common)
        RunLoop.main.add(tick, forMode: .eventTracking)
        sampleTimer = tick
    }
    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        sampleTimer?.invalidate(); sampleTimer = nil
    }
    func refreshSystem() {
        guard !sampling else { return }; sampling = true
        Task {
            let sample = await Task.detached(priority: .utility) { SystemLoad.sample() }.value
            lastSample = sample; renderMetrics()
            sampling = false
        }
    }
    func renderMetrics() {
        let titles = lastSample?.lines(l10n) ?? SystemLoad.placeholderLines(l10n)
        for (row, title) in zip(metricRows, titles) { row.title = title }
    }
    func show(_ state: StatusState) { statusState = state; showState() }
    func showState() {
        let text: String, active: Bool
        switch statusState {
        case .checking: text = l10n[.statusChecking]; active = false
        case .progress(let action): text = Control.progressText(action, l10n); active = action == .off
        case .probed(let job, let health): text = Control.statusText(job: job, health: health, l10n); active = health != nil || job.running
        case .failed(let raw, let isActive): text = Control.errorText(raw, l10n); active = isActive
        }
        status.title = text
        item.button?.title = active ? "● oMLX" : "○ oMLX"
        item.button?.toolTip = text
        item.button?.setAccessibilityLabel("oMLX Control: \(text)")
    }
    func render(_ job: (registered: Bool, running: Bool), _ health: Health?) {
        show(.probed(job: job, health: health))
        start.isEnabled = health == nil && !job.running
        stop.isEnabled = job.registered
    }
    func refresh() {
        guard !busy && !checking else { return }; checking = true
        Task {
            let job = await Task.detached { [control] in control.job() }.value
            let health = await control.health(); checking = false
            if !busy { render(job, health) }
        }
    }
    @objc func turnOn() { run(.on) }
    @objc func turnOff() { run(.off) }
    @objc func quitApp() { NSApp.terminate(nil) }
    func run(_ action: Control.Action) {
        guard !busy else { return }; busy = true; start.isEnabled = false; stop.isEnabled = false
        show(.progress(action))
        Task {
            let error: String? = await Task.detached { [control] in
                let job = control.job()
                guard let args = control.plan(action, registered: job.registered) else { return nil }
                do {
                    let result = try control.launchctl(args)
                    return result.code == 0 ? nil : result.output
                } catch { return error.localizedDescription }
            }.value
            if error == nil {
                for _ in 0..<24 {
                    let running = await Task.detached { [control] in control.job().registered }.value
                    let health = await control.health()
                    if (action == .on && health != nil) || (action == .off && !running && health == nil) { break }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            let job = await Task.detached { [control] in control.job() }.value
            let health = await control.health()
            busy = false; render(job, health)
            if let error { show(.failed(raw: error, active: job.running)) }
        }
    }
}

@main enum Main {
    @MainActor static func main() async {
        let args = CommandLine.arguments
        // Read-only CLI: honours the same stored language preference as the menu; never writes it.
        if args.contains("--language") {
            print(AppLanguage.report(LanguagePreference().setting)); return
        }
        if args.contains("--system-status") {
            let l10n = Localizer.current()
            let sample = await Task.detached { SystemLoad.sample() }.value
            print(sample.lines(l10n).joined(separator: "\n")); return
        }
        if args.contains("--status") {
            let l10n = Localizer.current()
            let control = Control(uid: getuid(), home: FileManager.default.homeDirectoryForCurrentUser)
            let job = await Task.detached { control.job() }.value
            guard let health = await control.health(), job.running else {
                print(l10n[.cliNotResponding]); exit(1)
            }
            print("\(control.target): \(health.label(l10n))"); return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = MenuApp(); app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
