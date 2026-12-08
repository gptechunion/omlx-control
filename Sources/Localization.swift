import Foundation

enum LanguageSetting: Equatable, Sendable {
    case system
    case fixed(String)
}

enum AppLanguage {
    /// Display order of the Language menu. English is the fallback and development region.
    static let supported = ["en", "ru", "de", "fr", "es", "it", "pt", "nl", "pl", "uk", "cs", "sv", "tr", "zh-Hans", "zh-Hant", "ja", "ko"]
    static let fallback = "en"
    /// Each language named in itself, so any reader can find their own.
    static let autonyms = [
        "en": "English", "ru": "Русский", "de": "Deutsch", "fr": "Français", "es": "Español",
        "it": "Italiano", "pt": "Português", "nl": "Nederlands", "pl": "Polski", "uk": "Українська",
        "cs": "Čeština", "sv": "Svenska", "tr": "Türkçe", "zh-Hans": "简体中文", "zh-Hant": "繁體中文",
        "ja": "日本語", "ko": "한국어",
    ]

    /// Maps one BCP 47 / Apple language identifier to a supported catalogue, or nil.
    static func match(_ identifier: String) -> String? {
        let parts = identifier.replacingOccurrences(of: "_", with: "-").split(separator: "-").map(String.init)
        guard let language = parts.first?.lowercased(), !language.isEmpty else { return nil }
        if language == "zh" {
            let rest = parts.dropFirst().map { $0.lowercased() }
            if rest.contains("hant") { return "zh-Hant" }
            if rest.contains("hans") { return "zh-Hans" }
            return rest.contains(where: { ["tw", "hk", "mo"].contains($0) }) ? "zh-Hant" : "zh-Hans"
        }
        return supported.contains(language) ? language : nil
    }

    /// System Default: the first preferred language that has a catalogue, else English.
    static func resolve(_ preferred: [String]) -> String {
        preferred.lazy.compactMap(match).first ?? fallback
    }

    static func effective(_ setting: LanguageSetting, preferred: [String] = Locale.preferredLanguages) -> String {
        switch setting {
        case .system: resolve(preferred)
        case .fixed(let code): supported.contains(code) ? code : resolve(preferred)
        }
    }

    /// `--language` output: stored setting, effective catalogue, autonym (tab-separated, read-only).
    static func report(_ setting: LanguageSetting, preferred: [String] = Locale.preferredLanguages) -> String {
        let resolved = effective(setting, preferred: preferred)
        let stored: String
        switch setting { case .system: stored = "system"; case .fixed(let code): stored = code }
        return [stored, resolved, autonyms[resolved] ?? resolved].joined(separator: "\t")
    }
}

/// Every user-facing catalogue key. Tests require each lproj to define exactly these.
enum L10n: String, CaseIterable, Sendable {
    case actionStart = "action.start", actionStop = "action.stop", actionQuit = "action.quit"
    case statusChecking = "status.checking", statusServerOnNoModel = "status.serverOnNoModel"
    case statusModelLoaded = "status.modelLoaded", statusAPINotResponding = "status.apiNotResponding"
    case statusServerOff = "status.serverOff", statusStarting = "status.starting", statusStopping = "status.stopping"
    case statusError = "status.error", cliNotResponding = "cli.notResponding"
    case menuSystemLoad = "menu.systemLoad", menuLanguage = "menu.language", languageSystem = "language.system"
    case metricLine = "metric.line", metricRAM = "metric.ram", metricPressure = "metric.pressure", metricSwap = "metric.swap"
    case metricCPUGPU = "metric.cpuGpu", metricCPUGPUValue = "metric.cpuGpuValue", metricSSD = "metric.ssd", metricThermal = "metric.thermal"
    case valueRAMUsage = "value.ramUsage", valueOfTotal = "value.ofTotal", valueFree = "value.free", unitGiB = "unit.gib"
    case pressureNormal = "pressure.normal", pressureElevated = "pressure.elevated", pressureCritical = "pressure.critical"
    case thermalNominal = "thermal.nominal", thermalFair = "thermal.fair", thermalSerious = "thermal.serious", thermalCritical = "thermal.critical"
}

/// One resolved language: catalogue strings with English fallback, plus a matching number locale.
struct Localizer: Sendable {
    let language: String
    var strings: [String: String]
    let english: [String: String]
    let locale: Locale

    init(language: String, resources: URL?) {
        let code = AppLanguage.supported.contains(language) ? language : AppLanguage.fallback
        self.language = code
        english = resources.flatMap { Self.table(language: AppLanguage.fallback, resources: $0) } ?? [:]
        strings = code == AppLanguage.fallback ? english : resources.flatMap { Self.table(language: code, resources: $0) } ?? [:]
        locale = Locale(identifier: code)
    }

    /// The app's current language from its stored setting and the macOS preferred languages.
    static func current(defaults: UserDefaults = .standard, preferred: [String] = Locale.preferredLanguages, resources: URL? = Bundle.main.resourceURL) -> Self {
        Self(language: AppLanguage.effective(LanguagePreference(defaults: defaults).setting, preferred: preferred), resources: resources)
    }

    static func table(language: String, resources: URL) -> [String: String]? {
        let url = resources.appendingPathComponent("\(language).lproj/Localizable.strings")
        guard let data = try? Data(contentsOf: url),
              let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else { return nil }
        return table
    }

    subscript(_ key: L10n) -> String { strings[key.rawValue] ?? english[key.rawValue] ?? key.rawValue }

    func format(_ key: L10n, _ args: String...) -> String {
        String(format: self[key], locale: locale, arguments: args.map { $0 as CVarArg })
    }

    func decimal(_ value: Double, digits: Int = 1) -> String {
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .decimal
        f.minimumFractionDigits = digits; f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    func percent(_ value: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .percent; f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: Double(value) / 100)) ?? "\(value)%"
    }

    func gib(_ value: Double, digits: Int = 1) -> String { format(.unitGiB, decimal(value, digits: digits)) }

    /// Localized name with an English hint, so the way back is findable from any language.
    var languageMenuTitle: String {
        let english = self.english[L10n.menuLanguage.rawValue] ?? "Language"
        let local = self[.menuLanguage]
        return local == english ? local : "\(local) · \(english)"
    }

    func systemDefaultTitle(resolved: String) -> String {
        "\(self[.languageSystem]) (\(AppLanguage.autonyms[resolved] ?? resolved))"
    }
}

/// The per-app manual choice, stored in the app's own defaults domain.
struct LanguagePreference: @unchecked Sendable {
    static let key = "OMLXControlLanguage"
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var setting: LanguageSetting {
        get {
            guard let code = defaults.object(forKey: Self.key) as? String, AppLanguage.supported.contains(code) else { return .system }
            return .fixed(code)
        }
        nonmutating set {
            switch newValue {
            case .system: defaults.removeObject(forKey: Self.key)
            case .fixed(let code): defaults.set(code, forKey: Self.key)
            }
        }
    }
}
