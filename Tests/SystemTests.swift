import Foundation

@main enum SystemTests {
    static func main() {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Resources")
        func l(_ code: String) -> Localizer { Localizer(language: code, resources: resources) }
        // ICU puts (narrow) no-break spaces before % in some locales; compare them as plain spaces.
        func plain(_ lines: [String]) -> [String] { lines.map { $0.replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ") } }
        let top = "CPU usage: 0% user, 0% sys, 100% idle\nCPU usage: 12.53% user, 7.3% sys, 80.43% idle\nPhysMem: 20G used (4466M wired, 1957M compressor), 15G unused."
        let s = SystemLoad.parse(top: top, swap: "total = 7168.00M  used = 5599.44M  free = 1568.56M", gpu: #""Device Utilization %"=78"#, ram: 38_654_705_664, disk: 107_374_182_400, pressure: "1\n", thermal: .nominal)
        var n = 0
        func check(_ got: [String], _ want: [String]) { n += 1; precondition(plain(got) == want, "\(plain(got))") }
        check(s.lines(l("en")), ["RAM: ≈20 of 36 GiB · 56%", "Memory pressure: normal", "Swap: 5.5 of 7.0 GiB", "CPU: 20% · GPU: 78%", "SSD: 100.0 GiB free", "Thermal state: normal"])
        check(s.lines(l("ru")), ["ОЗУ: ≈20 из 36 ГиБ · 56 %", "Давление памяти: нормальное", "Swap: 5,5 из 7,0 ГиБ", "CPU: 20 % · GPU: 78 %", "SSD: 100,0 ГиБ свободно", "Нагрев: в норме"])
        check(s.lines(l("de")), ["RAM: ≈20 von 36 GiB · 56 %", "Speicherdruck: normal", "Swap: 5,5 von 7,0 GiB", "CPU: 20 % · GPU: 78 %", "SSD: 100,0 GiB frei", "Temperatur: normal"])
        check(s.lines(l("zh-Hans")), ["内存：≈20 / 36 GiB · 56%", "内存压力：正常", "交换空间：5.5 / 7.0 GiB", "CPU：20% · GPU：78%", "SSD：可用 100.0 GiB", "温度：正常"])
        check(s.lines(l("tr")).prefix(1).map { $0 }, ["RAM: ≈20 / 36 GiB · %56"])
        let missing = SystemLoad.parse(top: "", swap: "", gpu: "", ram: 0, disk: nil, pressure: "", thermal: .critical)
        check(missing.lines(l("en")), ["RAM: —", "Memory pressure: —", "Swap: —", "CPU: — · GPU: —", "SSD: —", "Thermal state: critical"])
        check(missing.lines(l("ru")).suffix(1).map { $0 }, ["Нагрев: критический"])
        check(SystemLoad.placeholderLines(l("en")), ["RAM: …", "Memory pressure: …", "Swap: …", "CPU and GPU: …", "SSD: …", "Thermal state: …"])
        check(SystemLoad.placeholderLines(l("fr")).prefix(1).map { $0 }, ["RAM : …"])
        // Every language renders all six rows without leaking catalogue keys.
        for code in AppLanguage.supported {
            let lines = s.lines(l(code)) + missing.lines(l(code)) + SystemLoad.placeholderLines(l(code))
            n += 1; precondition(lines.count == 18 && !lines.contains { $0.contains("metric.") || $0.contains("value.") || $0.contains("%@") }, "\(code): \(lines)")
        }
        print("System metrics: \(n) checks passed")
    }
}
