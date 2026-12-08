import Foundation

/// Raw whole-Mac readings; `lines(_:)` renders them in a chosen language.
struct SystemLoad: Sendable {
    var ramUsedGiB: Double?
    var ramTotalGiB: Double
    var swapUsedGiB: Double?
    var swapTotalGiB: Double?
    var cpuPercent: Int?
    var gpuPercent: Int?
    var diskFreeGiB: Double?
    var pressureLevel: Int?
    var thermal: ProcessInfo.ThermalState

    static func parse(top: String, swap: String, gpu: String, ram: UInt64, disk: Int?, pressure: String, thermal: ProcessInfo.ThermalState) -> Self {
        func groups(_ text: String, _ pattern: String) -> [String] {
            guard let re = try? NSRegularExpression(pattern: pattern), let m = re.matches(in: text, range: NSRange(text.startIndex..., in: text)).last else { return [] }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
        func gib(_ fields: [String]) -> Double? {
            guard fields.count == 2, let n = Double(fields[0]) else { return nil }
            return n * (["B": 1.0 / 1_073_741_824, "K": 1.0 / 1_048_576, "M": 1.0 / 1024, "G": 1.0, "T": 1024][fields[1]] ?? 0)
        }
        let idle = groups(top, #"CPU usage:[^\n]*?([\d.]+)% idle"#).first.flatMap(Double.init)
        return Self(
            ramUsedGiB: gib(groups(top, #"PhysMem:\s*([\d.]+)([BKMGT]) used"#)),
            ramTotalGiB: Double(ram) / 1_073_741_824,
            swapUsedGiB: gib(groups(swap, #"\bused\s*=\s*([\d.]+)([BKMGT])"#)),
            swapTotalGiB: gib(groups(swap, #"\btotal\s*=\s*([\d.]+)([BKMGT])"#)),
            cpuPercent: idle.map { Int((100 - min(100, max(0, $0))).rounded()) },
            gpuPercent: groups(gpu, #""Device Utilization %"\s*=\s*(\d+)"#).first.flatMap { Int($0) },
            diskFreeGiB: disk.map { Double($0) / 1_073_741_824 },
            pressureLevel: Int(pressure.trimmingCharacters(in: .whitespacesAndNewlines)),
            thermal: thermal)
    }

    static func placeholderLines(_ l: Localizer) -> [String] {
        [L10n.metricRAM, .metricPressure, .metricSwap, .metricCPUGPU, .metricSSD, .metricThermal].map { l.format(.metricLine, l[$0], "…") }
    }

    func lines(_ l: Localizer) -> [String] {
        let none = "—"
        let ram: String = ramUsedGiB.flatMap { n in
            ramTotalGiB > 0 ? l.format(.valueRAMUsage, l.decimal(n, digits: n >= 10 ? 0 : 1), l.gib(ramTotalGiB, digits: 0), l.percent(Int((100 * n / ramTotalGiB).rounded()))) : nil
        } ?? none
        let swap: String
        if let u = swapUsedGiB, let t = swapTotalGiB { swap = l.format(.valueOfTotal, l.decimal(u), l.gib(t)) } else { swap = none }
        let pressure = [1: L10n.pressureNormal, 2: .pressureElevated, 4: .pressureCritical][pressureLevel ?? 0].map { l[$0] } ?? none
        let heat: String
        switch thermal {
        case .nominal: heat = l[.thermalNominal]
        case .fair: heat = l[.thermalFair]
        case .serious: heat = l[.thermalSerious]
        case .critical: heat = l[.thermalCritical]
        @unknown default: heat = none
        }
        return [
            l.format(.metricLine, l[.metricRAM], ram),
            l.format(.metricLine, l[.metricPressure], pressure),
            l.format(.metricLine, l[.metricSwap], swap),
            l.format(.metricCPUGPUValue, cpuPercent.map(l.percent) ?? none, gpuPercent.map(l.percent) ?? none),
            l.format(.metricLine, l[.metricSSD], diskFreeGiB.map { l.format(.valueFree, l.gib($0)) } ?? none),
            l.format(.metricLine, l[.metricThermal], heat),
        ]
    }

    static func sample() -> Self {
        func run(_ path: String, _ args: [String]) -> String {
            let p = Process(); let out = Pipe()
            p.executableURL = URL(fileURLWithPath: path); p.arguments = args; p.standardOutput = out; p.standardError = FileHandle.nullDevice
            var env = ProcessInfo.processInfo.environment; env["LC_ALL"] = "C"; p.environment = env
            guard (try? p.run()) != nil else { return "" }
            let data = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
            return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : ""
        }
        let top = run("/usr/bin/top", ["-l", "2", "-s", "1", "-n", "0"])
        let stats = ProcessInfo.processInfo
        let volume = URL(fileURLWithPath: "/System/Volumes/Data")
        return parse(top: top, swap: run("/usr/sbin/sysctl", ["-n", "vm.swapusage"]), gpu: run("/usr/sbin/ioreg", ["-r", "-d", "1", "-c", "AGXAccelerator", "-l"]), ram: stats.physicalMemory, disk: (try? volume.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity, pressure: run("/usr/sbin/sysctl", ["-n", "kern.memorystatus_vm_pressure_level"]), thermal: stats.thermalState)
    }
}
