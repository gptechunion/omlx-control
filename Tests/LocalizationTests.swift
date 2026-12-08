import Foundation

@main enum LocalizationTests {
    static var checks = 0
    static func expect(_ ok: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "", line: Int = #line) {
        checks += 1
        if !ok() { FileHandle.standardError.write(Data("FAIL line \(line): \(message())\n".utf8)); exit(1) }
    }

    static func main() {
        resolution()
        preference()
        catalogue()
        formatting()
        infoPlist()
        print("Localization: \(checks) checks passed")
    }

    static func resolution() {
        let r = AppLanguage.resolve
        expect(r(["ru-RU", "en-US"]) == "ru")
        expect(r(["fr-CA"]) == "fr")
        expect(r(["pt-BR"]) == "pt")
        expect(r(["pt-PT"]) == "pt")
        expect(r(["zh-Hans-CN"]) == "zh-Hans")
        expect(r(["zh-Hant-TW"]) == "zh-Hant")
        expect(r(["zh-TW"]) == "zh-Hant")
        expect(r(["zh-HK"]) == "zh-Hant")
        expect(r(["zh-CN"]) == "zh-Hans")
        expect(r(["zh"]) == "zh-Hans")
        expect(r(["uk-UA"]) == "uk")
        expect(r(["nb-NO", "sv-SE", "de-DE"]) == "sv", "first *supported* preferred language wins")
        expect(r(["xx", "ar-SA"]) == "en", "unsupported list falls back to English")
        expect(r([]) == "en")
        expect(r(["en_GB"]) == "en", "underscore identifiers")
        for code in AppLanguage.supported { expect(r([code]) == code, code) }
        expect(AppLanguage.supported.first == "en")
        for code in ["en", "ru", "de", "fr", "es", "it", "pt", "nl", "pl", "uk", "cs", "sv", "tr", "zh-Hans", "zh-Hant"] {
            expect(AppLanguage.supported.contains(code), "required \(code)")
        }
        expect(Set(AppLanguage.supported).count == AppLanguage.supported.count)
        for code in AppLanguage.supported { expect(!(AppLanguage.autonyms[code] ?? "").isEmpty, "autonym \(code)") }
        expect(AppLanguage.autonyms["ru"] == "Русский")
        expect(AppLanguage.autonyms["zh-Hant"] == "繁體中文")
        expect(AppLanguage.effective(.system, preferred: ["de-AT"]) == "de")
        expect(AppLanguage.effective(.fixed("uk"), preferred: ["de-AT"]) == "uk")
        expect(AppLanguage.report(.system, preferred: ["ru-RU"]) == "system\tru\tРусский")
        expect(AppLanguage.report(.fixed("zh-Hant"), preferred: ["ru-RU"]) == "zh-Hant\tzh-Hant\t繁體中文")
    }

    static func preference() {
        let suite = "omlx.control.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let pref = LanguagePreference(defaults: defaults)
        expect(pref.setting == .system, "unset means System Default")
        pref.setting = .fixed("de")
        expect(defaults.string(forKey: LanguagePreference.key) == "de")
        expect(LanguagePreference(defaults: defaults).setting == .fixed("de"), "manual choice persists")
        pref.setting = .system
        expect(defaults.object(forKey: LanguagePreference.key) == nil, "System Default clears the stored override")
        defaults.set("klingon", forKey: LanguagePreference.key)
        expect(pref.setting == .system, "unknown stored code is ignored")
        defaults.set(42, forKey: LanguagePreference.key)
        expect(pref.setting == .system, "non-string value is ignored")
    }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let resources = root.appendingPathComponent("Sources/Resources")

    static func placeholders(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"%(?:\d+\$)?[@dfs%]"#)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { String(s[Range($0.range, in: s)!]) }.sorted()
    }

    static func catalogue() {
        let keys = Set(L10n.allCases.map(\.rawValue))
        guard let english = Localizer.table(language: "en", resources: resources) else { return expect(false, "English catalogue missing") }
        expect(Set(english.keys) == keys, "en keys must equal L10n cases: \(Set(english.keys).symmetricDifference(keys))")
        let lprojs = (try? FileManager.default.contentsOfDirectory(atPath: resources.path)) ?? []
        expect(Set(lprojs.filter { $0.hasSuffix(".lproj") }) == Set(AppLanguage.supported.map { $0 + ".lproj" }), "lproj set == supported: \(lprojs)")
        for code in AppLanguage.supported {
            guard let table = Localizer.table(language: code, resources: resources) else { expect(false, "\(code) catalogue missing or unparsable"); continue }
            expect(Set(table.keys) == keys, "\(code) keys: \(Set(table.keys).symmetricDifference(keys))")
            for (key, value) in table {
                expect(!value.trimmingCharacters(in: .whitespaces).isEmpty, "\(code).\(key) empty")
                expect(placeholders(value) == placeholders(english[key] ?? ""), "\(code).\(key) placeholders \(value)")
            }
            if code != "en" {
                for key in [L10n.actionStart, .actionStop, .actionQuit, .statusServerOff, .menuLanguage, .languageSystem] {
                    expect(table[key.rawValue] != english[key.rawValue], "\(code).\(key.rawValue) looks untranslated")
                }
            }
        }
    }

    static func formatting() {
        let en = Localizer(language: "en", resources: resources)
        let ru = Localizer(language: "ru", resources: resources)
        let de = Localizer(language: "de", resources: resources)
        expect(en[.actionStart] == "Start oMLX", en[.actionStart])
        expect(ru[.actionStart] == "Включить oMLX", ru[.actionStart])
        expect(en.format(.statusError, "boom") == "Error: boom")
        expect(ru.format(.statusError, "boom") == "Ошибка: boom")
        expect(en.decimal(5.5) == "5.5" && ru.decimal(5.5) == "5,5" && de.decimal(5.5) == "5,5", "decimal separators")
        expect(en.decimal(20, digits: 0) == "20")
        expect(en.decimal(1536.27) == "1,536.3", en.decimal(1536.27))
        expect(Localizer(language: "zh-Hans", resources: resources).decimal(5.5) == "5.5")
        expect(en.percent(56) == "56%", en.percent(56))
        expect(Localizer(language: "tr", resources: resources).percent(56).hasPrefix("%"), "Turkish percent sign leads")
        expect(en.gib(5.5) == "5.5 GiB", en.gib(5.5))
        expect(ru.gib(5.5) == "5,5 ГиБ", ru.gib(5.5))
        expect(Localizer(language: "fr", resources: resources).gib(5.5).replacingOccurrences(of: "\u{a0}", with: " ") == "5,5 Gio")
        let unknown = Localizer(language: "xx", resources: resources)
        expect(unknown.language == "en" && unknown[.actionStart] == "Start oMLX", "unsupported language falls back to English")
        let empty = Localizer(language: "de", resources: root.appendingPathComponent("does-not-exist"))
        expect(empty[.actionStart] == L10n.actionStart.rawValue, "missing resources show the key, never crash")
        var partial = Localizer(language: "de", resources: resources)
        partial.strings[L10n.actionQuit.rawValue] = nil
        expect(partial[.actionQuit] == "Quit oMLX Control", "missing key falls back to English")
        expect(en.languageMenuTitle == "Language")
        expect(ru.languageMenuTitle == "Язык · Language", "non-English menus keep an English hint")
        expect(en.systemDefaultTitle(resolved: "ru") == "System Default (Русский)")
    }

    static func infoPlist() {
        guard let plist = NSDictionary(contentsOf: root.appendingPathComponent("Sources/Info.plist")) else { return expect(false, "Info.plist") }
        expect(plist["CFBundleDevelopmentRegion"] as? String == "en")
        expect(plist["CFBundleLocalizations"] as? [String] == AppLanguage.supported, "CFBundleLocalizations")
        expect(plist["CFBundleIdentifier"] as? String == "org.local.omlx.control", "bundle ID unchanged")
        expect(Int(plist["CFBundleVersion"] as? String ?? "") ?? 0 > 5, "build number above the installed build 5")
    }
}
