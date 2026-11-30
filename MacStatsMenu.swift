import AppKit
import CoreLocation
import CoreWLAN
import Darwin
import IOKit
import IOKit.ps
import ServiceManagement
import SystemConfiguration

/// Panel de la barra de menú: procesador, memoria, disco, red, papelera y tiempo encendido.

private enum Prefs {
    static var colorName: String {
        get { UserDefaults.standard.string(forKey: "accentName") ?? "Cian" }
        set { UserDefaults.standard.set(newValue, forKey: "accentName") }
    }
    static var chartStyle: String {
        get { UserDefaults.standard.string(forKey: "chartStyle") ?? "Área" }
        set { UserDefaults.standard.set(newValue, forKey: "chartStyle") }
    }
    static var usageColors: Bool {
        get { UserDefaults.standard.bool(forKey: "usageColors") }
        set { UserDefaults.standard.set(newValue, forKey: "usageColors") }
    }
    static var staticIcon: Bool {
        get { UserDefaults.standard.bool(forKey: "staticIcon") }
        set { UserDefaults.standard.set(newValue, forKey: "staticIcon") }
    }
    static func barShows(_ key: String) -> Bool {
        if UserDefaults.standard.object(forKey: key) == nil { return true }
        return UserDefaults.standard.bool(forKey: key)
    }
    static func setBar(_ key: String, _ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
    }
    static func sectionVisible(_ id: String) -> Bool {
        let hidden = UserDefaults.standard.stringArray(forKey: "hiddenSections") ?? []
        return !hidden.contains(id)
    }
    static func setSection(_ id: String, visible: Bool) {
        var hidden = UserDefaults.standard.stringArray(forKey: "hiddenSections") ?? []
        hidden.removeAll { $0 == id }
        if !visible { hidden.append(id) }
        UserDefaults.standard.set(hidden, forKey: "hiddenSections")
    }
}

private let barCPU = "barCPU"
private let barMemory = "barMemory"
private let barDisk = "barDisk"
private let barNetwork = "barNetwork"
private let sectionOrder = ["Procesador", "Memoria", "GPU", "Disco", "Red", "Papelera", "Encendido"]

private func usageColor(_ percent: Double) -> NSColor {
    if percent >= 85 { return NSColor(srgbRed: 1, green: 0.32, blue: 0.28, alpha: 1) }
    if percent >= 60 { return NSColor(srgbRed: 1, green: 0.62, blue: 0.25, alpha: 1) }
    return NSColor(srgbRed: 0.30, green: 0.87, blue: 0.40, alpha: 1)
}

private func indicatorColor(_ percent: Double?) -> NSColor {
    guard Prefs.usageColors, let percent else { return accent }
    return usageColor(percent)
}

private let accentChoices: [(name: String, color: NSColor)] = [
    ("Cian", NSColor(srgbRed: 0.29, green: 0.86, blue: 0.82, alpha: 1)),
    ("Rosa", NSColor(srgbRed: 1.00, green: 0.45, blue: 0.85, alpha: 1)),
    ("Verde", NSColor(srgbRed: 0.30, green: 0.87, blue: 0.40, alpha: 1)),
    ("Naranja", NSColor(srgbRed: 1.00, green: 0.62, blue: 0.25, alpha: 1)),
    ("Morado", NSColor(srgbRed: 0.72, green: 0.45, blue: 1.00, alpha: 1)),
]

private var accent: NSColor {
    accentChoices.first { $0.name == Prefs.colorName }?.color ?? accentChoices[0].color
}
private let muted = NSColor(white: 1, alpha: 0.58)
private let panelWidth: CGFloat = 308

private struct ProcRow {
    var name: String
    var cpu: Double
    var memory: UInt64
    var iconPath: String
}

private struct FastSnapshot {
    var cpu: Double?
    var load: [Double]
    var cores: [Double]
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var memoryActive: UInt64
    var memoryWired: UInt64
    var memoryCompressed: UInt64
    var swapUsed: UInt64
    var pressure: Int32
    var topCPU: [ProcRow]
    var topMemory: [ProcRow]
    var diskName: String?
    var diskFree: Int64?
    var diskTotal: Int64?
    var wifiPower: Bool
    var wifiConnected: Bool
    var ssid: String?
    var ip: String?
    var downBps: Double?
    var upBps: Double?
    var linkPercent: Double?
    var battery: Double?
    var boot: Date?
    var gpu: Double? = nil
    var selfCPU: Double? = nil
    var selfMemory: UInt64 = 0
    var sessionDown: UInt64 = 0
    var sessionUp: UInt64 = 0
    var interfaceName: String? = nil
    var linkMbps: Double = 0
    var efficiencyCores: Int = 0
    var diskRead: Double? = nil
    var diskWrite: Double? = nil
    var volumes: [VolumeRow] = []
    var thermal: Int = 0
}

private struct VolumeRow {
    var name: String
    var free: Int64
    var total: Int64
    var kind: String
}

private struct TrashSnapshot {
    var bytes: Int64
    var items: Int
    var readable: Bool
}

private enum Sampler {
    static var cpu: (UInt32, UInt32, UInt32, UInt32)?
    static var cores: [[UInt32]] = []
    static var netRx: UInt64?
    static var netTx: UInt64?
    static var netTime: TimeInterval?
    static var netName: String?
    static var sessionRx: UInt64 = 0
    static var sessionTx: UInt64 = 0
    static var selfCPUSeconds: Double?
    static var selfWall: TimeInterval?
    static var diskRead: UInt64?
    static var diskWrite: UInt64?
    static var diskTime: TimeInterval?
}

// MARK: - Lecturas

private func collectFast() -> FastSnapshot {
    let memory = memoryStats()
    let procs = readProcesses()
    let network = readNetwork()
    let cpu = cpuPercent()
    let rates = networkRates(interface: network.interface)
    let usage = selfUsage()
    let disk = diskRates()
    var link: Double?
    if let down = rates.down, let up = rates.up, network.linkMbps > 1 {
        let bits = (down + up) * 8
        link = min(100, bits / (network.linkMbps * 1_000_000) * 100)
    }
    let topCPU = procs.filter { $0.cpu >= 0.5 }.sorted { $0.cpu > $1.cpu }.prefix(6)
    let topMemory = procs.filter { $0.memory >= 40 * 1024 * 1024 }.sorted { $0.memory > $1.memory }.prefix(6)
    return FastSnapshot(
        cpu: cpu,
        load: loadAverages(),
        cores: corePercents(),
        memoryUsed: memory.used,
        memoryTotal: memory.total,
        memoryActive: memory.active,
        memoryWired: memory.wired,
        memoryCompressed: memory.compressed,
        swapUsed: swapUsed(),
        pressure: memoryPressure(),
        topCPU: Array(topCPU),
        topMemory: Array(topMemory),
        diskName: memory.diskName,
        diskFree: memory.diskFree,
        diskTotal: memory.diskTotal,
        wifiPower: network.power,
        wifiConnected: network.connected,
        ssid: network.ssid,
        ip: network.ip,
        downBps: rates.down,
        upBps: rates.up,
        linkPercent: link,
        battery: batteryPercent(),
        boot: bootTime(),
        gpu: gpuUtilization(),
        selfCPU: usage.cpu,
        selfMemory: usage.memory,
        sessionDown: Sampler.sessionRx,
        sessionUp: Sampler.sessionTx,
        interfaceName: network.interface,
        linkMbps: network.linkMbps,
        efficiencyCores: sysctlInt("hw.perflevel1.physicalcpu"),
        diskRead: disk.read,
        diskWrite: disk.write,
        volumes: otherVolumes(),
        thermal: ProcessInfo.processInfo.thermalState.rawValue
    )
}

private func memoryStats() -> (used: UInt64, total: UInt64, active: UInt64, wired: UInt64, compressed: UInt64, diskName: String?, diskFree: Int64?, diskTotal: Int64?) {
    let total = ProcessInfo.processInfo.physicalMemory
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &stats) { pointer -> kern_return_t in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
            host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
        }
    }
    var used: UInt64 = 0
    var active: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    if result == KERN_SUCCESS {
        var page: vm_size_t = 0
        if host_page_size(mach_host_self(), &page) == KERN_SUCCESS, page > 0 {
            let pageSize = UInt64(page)
            let app = UInt64(stats.internal_page_count) * pageSize
            wired = UInt64(stats.wire_count) * pageSize
            compressed = UInt64(stats.compressor_page_count) * pageSize
            active = UInt64(stats.active_count) * pageSize
            let purgeable = UInt64(stats.purgeable_count) * pageSize
            let occupied = app + wired + compressed
            used = occupied > purgeable ? occupied - purgeable : 0
            if used > total { used = total }
        }
    }

    var diskName: String?
    var diskFree: Int64?
    var diskTotal: Int64?
    let root = URL(fileURLWithPath: "/")
    let keys: Set<URLResourceKey> = [
        .volumeNameKey,
        .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey,
        .volumeTotalCapacityKey,
    ]
    if let values = try? root.resourceValues(forKeys: keys) {
        diskName = values.volumeName
        if let important = values.volumeAvailableCapacityForImportantUsage {
            diskFree = important
        } else if let basic = values.volumeAvailableCapacity {
            diskFree = Int64(basic)
        }
        if let capacity = values.volumeTotalCapacity {
            diskTotal = Int64(capacity)
        }
    }
    return (used, total, active, wired, compressed, diskName, diskFree, diskTotal)
}

private func diskCounters() -> (UInt64, UInt64) {
    let match = IOServiceMatching("IOBlockStorageDriver")
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, match, &iterator) == KERN_SUCCESS else { return (0, 0) }
    defer { IOObjectRelease(iterator) }
    var read: UInt64 = 0
    var write: UInt64 = 0
    while case let service = IOIteratorNext(iterator), service != 0 {
        if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
            read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            write += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        IOObjectRelease(service)
    }
    return (read, write)
}

private func diskRates() -> (read: Double?, write: Double?) {
    let now = Date().timeIntervalSinceReferenceDate
    let bytes = diskCounters()
    defer {
        Sampler.diskRead = bytes.0
        Sampler.diskWrite = bytes.1
        Sampler.diskTime = now
    }
    guard let previousRead = Sampler.diskRead, let previousWrite = Sampler.diskWrite, let previousTime = Sampler.diskTime, now - previousTime > 0.2 else {
        return (nil, nil)
    }
    let elapsed = now - previousTime
    let read = bytes.0 >= previousRead ? Double(bytes.0 - previousRead) / elapsed : 0
    let write = bytes.1 >= previousWrite ? Double(bytes.1 - previousWrite) / elapsed : 0
    return (read, write)
}

private func otherVolumes() -> [VolumeRow] {
    let keys: Set<URLResourceKey> = [
        .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey, .volumeIsLocalKey,
    ]
    let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
    var rows: [VolumeRow] = []
    for url in urls where url.path != "/" {
        guard let values = try? url.resourceValues(forKeys: keys),
              let name = values.volumeName, !name.isEmpty,
              let total = values.volumeTotalCapacity, total > 1_000_000_000 else { continue }
        let important = values.volumeAvailableCapacityForImportantUsage ?? 0
        let basic = Int64(values.volumeAvailableCapacity ?? 0)
        let free = important > 0 ? important : basic
        let kind: String
        if values.volumeIsInternal == true {
            kind = "Interno"
        } else if values.volumeIsLocal == false {
            kind = "Red"
        } else {
            kind = "Externo"
        }
        rows.append(VolumeRow(name: name, free: free, total: Int64(total), kind: kind))
    }
    return rows
}

private func thermalPresentation(_ raw: Int) -> (String, NSColor) {
    switch raw {
    case ProcessInfo.ThermalState.fair.rawValue:
        return ("Estado térmico: Moderado", .systemOrange)
    case ProcessInfo.ThermalState.serious.rawValue:
        return ("Estado térmico: Alto", NSColor(srgbRed: 1, green: 0.45, blue: 0.2, alpha: 1))
    case ProcessInfo.ThermalState.critical.rawValue:
        return ("Estado térmico: Crítico", NSColor(srgbRed: 1, green: 0.32, blue: 0.28, alpha: 1))
    default:
        return ("Estado térmico: Normal", NSColor(srgbRed: 0.30, green: 0.87, blue: 0.40, alpha: 1))
    }
}

private func cpuPercent() -> Double? {
    var info = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
            host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
        }
    }
    guard result == KERN_SUCCESS else { return nil }
    let ticks = info.cpu_ticks
    let now = (UInt32(ticks.0), UInt32(ticks.1), UInt32(ticks.2), UInt32(ticks.3))
    defer { Sampler.cpu = now }
    guard let previous = Sampler.cpu else { return nil }
    let user = tickDelta(now.0, previous.0)
    let system = tickDelta(now.1, previous.1)
    let idle = tickDelta(now.2, previous.2)
    let nice = tickDelta(now.3, previous.3)
    let total = user + system + idle + nice
    guard total > 0 else { return nil }
    return Double(user + system + nice) / Double(total) * 100
}

private func corePercents() -> [Double] {
    var cpuCount: natural_t = 0
    var info: processor_info_array_t?
    var infoCount: mach_msg_type_number_t = 0
    let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
    guard result == KERN_SUCCESS, let info else { return [] }
    defer {
        let size = vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
    }
    let states = 4
    var current: [[UInt32]] = []
    for cpu in 0..<Int(cpuCount) {
        let base = cpu * states
        current.append([
            UInt32(info[base]),
            UInt32(info[base + 1]),
            UInt32(info[base + 2]),
            UInt32(info[base + 3]),
        ])
    }
    let previous = Sampler.cores
    Sampler.cores = current
    guard previous.count == current.count else { return [] }
    return zip(current, previous).map { now, before in
        let user = tickDelta(now[0], before[0])
        let system = tickDelta(now[1], before[1])
        let idle = tickDelta(now[2], before[2])
        let nice = tickDelta(now[3], before[3])
        let total = user + system + idle + nice
        return total > 0 ? Double(user + system + nice) / Double(total) : 0
    }
}

private func tickDelta(_ now: UInt32, _ before: UInt32) -> UInt64 {
    if now >= before { return UInt64(now - before) }
    return UInt64(UInt32.max - before) + UInt64(now) + 1
}

private func loadAverages() -> [Double] {
    var values = [Double](repeating: 0, count: 3)
    guard getloadavg(&values, 3) == 3 else { return [] }
    return values
}

private func swapUsed() -> UInt64 {
    var swap = xsw_usage()
    var size = MemoryLayout<xsw_usage>.stride
    guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return 0 }
    return swap.xsu_used
}

private func memoryPressure() -> Int32 {
    var level: Int32 = -1
    var size = MemoryLayout<Int32>.stride
    guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return -1 }
    return level
}

private func bootTime() -> Date? {
    var boot = timeval()
    var size = MemoryLayout<timeval>.stride
    guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 else { return nil }
    return Date(timeIntervalSince1970: TimeInterval(boot.tv_sec) + TimeInterval(boot.tv_usec) / 1_000_000)
}

private func batteryPercent() -> Double? {
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return nil }
    guard let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [Any] else { return nil }
    for item in list {
        guard let desc = IOPSGetPowerSourceDescription(blob, item as CFTypeRef)?.takeUnretainedValue() as? [String: Any] else { continue }
        guard (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
        let current = number(desc[kIOPSCurrentCapacityKey])
        let max = number(desc[kIOPSMaxCapacityKey])
        guard let current, let max, max > 0 else { continue }
        return current / max * 100
    }
    return nil
}

private func number(_ value: Any?) -> Double? {
    if let value = value as? Double { return value }
    if let value = value as? Int { return Double(value) }
    if let value = value as? NSNumber { return value.doubleValue }
    return nil
}

private func readNetwork() -> (power: Bool, connected: Bool, ssid: String?, ip: String?, interface: String?, linkMbps: Double) {
    let primary = primaryIPv4()
    guard let iface = CWWiFiClient.shared().interface() else {
        return (false, false, nil, primary.address ?? anyIPv4(), primary.interface, 0)
    }
    let name = iface.interfaceName
    let power = iface.powerOn()
    let ssid = cleanedSSID(iface.ssid()) ?? name.flatMap(ssidFromStore)
    let linked = iface.interfaceMode() != .none || iface.rssiValue() != 0 || iface.transmitRate() > 0
    let connected = power && (ssid != nil || linked)
    let ip = primary.address ?? name.flatMap(ipv4Address(interface:)) ?? anyIPv4()
    let interface = primary.interface ?? name
    let link = iface.transmitRate()
    return (power, connected, ssid, ip, interface, link)
}

private func networkRates(interface: String?) -> (down: Double?, up: Double?) {
    guard let interface, let bytes = interfaceBytes(interface) else { return (nil, nil) }
    let now = Date().timeIntervalSince1970
    defer {
        Sampler.netRx = bytes.rx
        Sampler.netTx = bytes.tx
        Sampler.netTime = now
        Sampler.netName = interface
    }
    guard Sampler.netName == interface, let rx = Sampler.netRx, let tx = Sampler.netTx, let then = Sampler.netTime else {
        return (nil, nil)
    }
    let elapsed = now - then
    guard elapsed > 0.2 else { return (nil, nil) }
    let deltaRx = byteDelta(bytes.rx, rx)
    let deltaTx = byteDelta(bytes.tx, tx)
    Sampler.sessionRx += deltaRx
    Sampler.sessionTx += deltaTx
    return (Double(deltaRx) / elapsed, Double(deltaTx) / elapsed)
}

private func byteDelta(_ now: UInt64, _ before: UInt64) -> UInt64 {
    if now >= before { return now - before }
    return (UInt64(UInt32.max) - before) + now + 1
}

private func interfaceBytes(_ name: String) -> (rx: UInt64, tx: UInt64)? {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0, let list else { return nil }
    defer { freeifaddrs(list) }
    var cursor: UnsafeMutablePointer<ifaddrs>? = list
    while let current = cursor {
        let node = current.pointee
        cursor = node.ifa_next
        guard String(cString: node.ifa_name) == name, let data = node.ifa_data else { continue }
        let info = data.assumingMemoryBound(to: if_data.self).pointee
        return (UInt64(info.ifi_ibytes), UInt64(info.ifi_obytes))
    }
    return nil
}

private func gpuUtilization() -> Double? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
        return nil
    }
    defer { IOObjectRelease(iterator) }
    var best: Double?
    while true {
        let service = IOIteratorNext(iterator)
        if service == 0 { break }
        defer { IOObjectRelease(service) }
        guard let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any],
            let value = number(stats["Device Utilization %"]) else { continue }
        best = max(best ?? 0, value)
    }
    return best.map { min(100, max(0, $0)) }
}

private func selfUsage() -> (cpu: Double?, memory: UInt64) {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), rebound, &count)
        }
    }
    let memory = result == KERN_SUCCESS ? UInt64(info.resident_size) : 0
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let seconds = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
        + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
    let now = Date().timeIntervalSince1970
    defer {
        Sampler.selfCPUSeconds = seconds
        Sampler.selfWall = now
    }
    guard let previousSeconds = Sampler.selfCPUSeconds, let previousWall = Sampler.selfWall, now - previousWall > 0.2 else {
        return (nil, memory)
    }
    return ((seconds - previousSeconds) / (now - previousWall) * 100, memory)
}

private func sysctlInt(_ name: String) -> Int {
    var value: Int32 = 0
    var size = MemoryLayout<Int32>.stride
    guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return 0 }
    return Int(value)
}

private func readProcesses() -> [ProcRow] {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/ps")
    process.arguments = ["-axo", "pid=,pcpu=,rss="]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()
    do {
        try process.run()
    } catch {
        return []
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard let text = String(data: data, encoding: .utf8) else { return [] }
    var grouped: [String: ProcRow] = [:]
    for line in text.split(separator: "\n") {
        guard let sample = parseProcess(String(line)), sample.pid != process.processIdentifier else { continue }
        let identity = appIdentity(pid: sample.pid)
        if identity.name == "ps" { continue }
        if var existing = grouped[identity.key] {
            existing.cpu += sample.cpu
            existing.memory += sample.memory
            grouped[identity.key] = existing
        } else {
            grouped[identity.key] = ProcRow(name: identity.name, cpu: sample.cpu, memory: sample.memory, iconPath: identity.iconPath)
        }
    }
    return Array(grouped.values)
}

private func parseProcess(_ line: String) -> (pid: Int32, cpu: Double, memory: UInt64)? {
    var rest = Substring(line.trimmingCharacters(in: .whitespaces))
    func token() -> Substring? {
        rest = rest.drop(while: { $0 == " " })
        guard !rest.isEmpty else { return nil }
        let end = rest.firstIndex(where: { $0 == " " }) ?? rest.endIndex
        let value = rest[..<end]
        rest = rest[end...]
        return value
    }
    guard let pidToken = token(), let cpuToken = token(), let rssToken = token(),
          let pid = Int32(pidToken),
          let cpu = Double(cpuToken.replacingOccurrences(of: ",", with: ".")),
          let rssKB = UInt64(rssToken) else { return nil }
    return (pid, cpu, rssKB * 1024)
}

private func processPath(_ pid: Int32) -> String? {
    var buffer = [CChar](repeating: 0, count: 4096)
    let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
    guard length > 0 else { return nil }
    return String(cString: buffer)
}

/// Agrupa los procesos de una misma app para mostrar un icono y un total.
private func appIdentity(pid: Int32) -> (key: String, name: String, iconPath: String) {
    guard let path = processPath(pid), !path.isEmpty else {
        return ("pid:\(pid)", "Proceso \(pid)", "")
    }
    if let range = path.range(of: ".app/") {
        let bundle = String(path[..<range.upperBound].dropLast())
        let url = URL(fileURLWithPath: bundle)
        var name = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName)
            ?? url.deletingPathExtension().lastPathComponent
        if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
        return (bundle, name, bundle)
    }
    let url = URL(fileURLWithPath: path)
    return (path, url.lastPathComponent, path)
}

private func collectTrash() -> TrashSnapshot {
    let source = """
    tell application "Finder"
      set totalSize to 0
      set theItems to items of trash
      repeat with f in theItems
        try
          set totalSize to totalSize + (size of f)
        end try
      end repeat
      return (count of theItems as text) & linefeed & (totalSize as text)
    end tell
    """
    guard let output = runOSA(source) else {
        return TrashSnapshot(bytes: 0, items: 0, readable: false)
    }
    let lines = output.split(separator: "\n", omittingEmptySubsequences: false)
    let items = lines.first.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
    let bytes = lines.dropFirst().first.flatMap { parseFinderNumber(String($0)) } ?? 0
    return TrashSnapshot(bytes: bytes, items: items, readable: true)
}

private func emptyFinderTrash() -> String? {
    let source = "tell application \"Finder\" to empty trash"
    if runOSA(source) != nil { return nil }
    return "Finder no dejó vaciar la papelera. Revisa Automatización en Ajustes del Sistema."
}

private func runOSA(_ source: String) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", source]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()
    do {
        try process.run()
    } catch {
        return nil
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func parseFinderNumber(_ raw: String) -> Int64? {
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    guard let value = Double(cleaned), value >= 0, value < Double(Int64.max) else { return nil }
    return Int64(value)
}

private func primaryIPv4() -> (interface: String?, address: String?) {
    guard let store = SCDynamicStoreCreate(nil, "xyz.jokerlight.mac-stats" as CFString, nil, nil),
          let dict = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any] else {
        return (nil, nil)
    }
    return (dict["PrimaryInterface"] as? String, (dict["Addresses"] as? [String])?.first)
}

private func ssidFromStore(_ interface: String) -> String? {
    guard let store = SCDynamicStoreCreate(nil, "xyz.jokerlight.mac-stats" as CFString, nil, nil) else { return nil }
    let key = "State:/Network/Interface/\(interface)/AirPort" as CFString
    guard let dict = SCDynamicStoreCopyValue(store, key) as? [String: Any] else { return nil }
    if let text = cleanedSSID(dict["SSID_STR"] as? String) { return text }
    if let data = dict["SSID"] as? Data { return cleanedSSID(String(data: data, encoding: .utf8)) }
    return nil
}

private func cleanedSSID(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    if text.isEmpty || text == "<redacted>" { return nil }
    return text
}

private func ipv4Address(interface: String) -> String? {
    addresses().first { $0.interface == interface }?.address
}

private func anyIPv4() -> String? {
    addresses().first?.address
}

private func addresses() -> [(interface: String, address: String)] {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0, let list else { return [] }
    defer { freeifaddrs(list) }
    var found: [(String, String)] = []
    var cursor: UnsafeMutablePointer<ifaddrs>? = list
    while let current = cursor {
        let node = current.pointee
        cursor = node.ifa_next
        guard let sa = node.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
        let name = String(cString: node.ifa_name)
        if name == "lo0" { continue }
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
        let ip = String(cString: buffer)
        if ip.hasPrefix("127.") { continue }
        found.append((name, ip))
    }
    return found
}

// MARK: - Formato

private func formatMemory(_ bytes: UInt64) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .memory
    formatter.allowedUnits = bytes >= 1_073_741_824 ? .useGB : .useMB
    formatter.includesUnit = true
    formatter.allowedUnits = bytes >= 10 * 1_073_741_824 ? [.useGB] : formatter.allowedUnits
    return formatter.string(fromByteCount: Int64(bytes))
}

private func formatFile(_ bytes: Int64) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .file
    if bytes >= 1_000_000_000_000 {
        formatter.allowedUnits = .useTB
    } else if bytes >= 1_000_000_000 {
        formatter.allowedUnits = .useGB
    } else if bytes >= 1_000_000 {
        formatter.allowedUnits = .useMB
    } else {
        formatter.allowedUnits = .useKB
    }
    formatter.includesUnit = true
    return formatter.string(fromByteCount: max(0, bytes))
}

private func formatRate(_ bytesPerSec: Double) -> (String, String) {
    if bytesPerSec >= 1_000_000 {
        return (String(format: "%.1f", bytesPerSec / 1_000_000), "MB/s")
    }
    if bytesPerSec >= 1_000 {
        return (String(format: "%.1f", bytesPerSec / 1_000), "KB/s")
    }
    return (String(format: "%.0f", bytesPerSec), "B/s")
}

private func formatUptime(_ interval: TimeInterval) -> String {
    let total = max(0, Int(interval))
    let days = total / 86_400
    let hours = (total % 86_400) / 3_600
    let minutes = (total % 3_600) / 60
    var parts: [String] = []
    if days > 0 { parts.append("\(days) \(days == 1 ? "día" : "días")") }
    if hours > 0 || days > 0 { parts.append("\(hours) \(hours == 1 ? "hora" : "horas")") }
    parts.append("\(minutes) \(minutes == 1 ? "minuto" : "minutos")")
    return parts.joined(separator: ", ")
}

// kern.memorystatus_vm_pressure_level entrega los niveles de usuario, no el
// enumerado interno: 1 normal, 2 aviso (incluye urgente) y 4 crítica.
private func pressureName(_ level: Int32) -> String {
    switch level {
    case 1: return "Normal"
    case 2: return "Aviso"
    case 4: return "Crítica"
    default: return "Sin dato"
    }
}

private func pressureColor(_ level: Int32) -> NSColor {
    switch level {
    case 1: return NSColor.systemGreen
    case 2: return NSColor.systemOrange
    case 4: return NSColor.systemRed
    default: return muted
    }
}

private func percentText(_ value: Double?) -> String {
    guard let value else { return "—" }
    return "\(Int(value.rounded().clamped(to: 0...100)))%"
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Dibujo

private final class PanelBackground: NSView {
    var arrowX: CGFloat = 154

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let arrowH: CGFloat = 9
        let body = NSRect(x: 0.5, y: 0.5, width: bounds.width - 1, height: bounds.height - arrowH - 0.5)
        let path = NSBezierPath(roundedRect: body, xRadius: 14, yRadius: 14)
        let mid = min(max(arrowX, 20), bounds.width - 20)
        path.move(to: NSPoint(x: mid - 8, y: body.maxY - 1))
        path.line(to: NSPoint(x: mid, y: bounds.maxY - 0.5))
        path.line(to: NSPoint(x: mid + 8, y: body.maxY - 1))
        path.close()
        NSColor(srgbRed: 0.12, green: 0.12, blue: 0.13, alpha: 0.98).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.08).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

private final class UsageBar: NSView {
    var fraction: CGFloat = 0 { didSet { needsDisplay = true } }
    var color: NSColor = accent { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 6) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 1, alpha: 0.12).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3).fill()
        let width = min(1, max(0, fraction)) * bounds.width
        guard width > 1 else { return }
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: width, height: bounds.height), xRadius: 3, yRadius: 3).fill()
    }
}

private final class HistoryChart: NSView {
    var values: [Double] = [] { didSet { needsDisplay = true } }
    var bars = false { didSet { needsDisplay = true } }
    var color: NSColor = accent { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 28) }

    override func draw(_ dirtyRect: NSRect) {
        guard values.count >= 2, bounds.width > 2 else { return }
        if bars {
            let slot = bounds.width / CGFloat(values.count)
            color.setFill()
            for (index, value) in values.enumerated() {
                let height = max(1, CGFloat(min(1, max(0, value))) * bounds.height)
                NSBezierPath(rect: NSRect(x: CGFloat(index) * slot, y: 0, width: max(1, slot - 1.5), height: height)).fill()
            }
            return
        }
        let path = NSBezierPath()
        let step = bounds.width / CGFloat(max(values.count - 1, 1))
        path.move(to: NSPoint(x: 0, y: 0))
        for (index, value) in values.enumerated() {
            let y = CGFloat(min(1, max(0, value))) * (bounds.height - 1)
            path.line(to: NSPoint(x: CGFloat(index) * step, y: y))
        }
        path.line(to: NSPoint(x: bounds.width, y: 0))
        path.close()
        color.withAlphaComponent(0.92).setFill()
        path.fill()
    }
}

private final class CoreStrip: NSView {
    var values: [Double] = [] { didSet { needsDisplay = true } }
    var efficiencyCount = 0 { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 34) }

    override func draw(_ dirtyRect: NSRect) {
        guard !values.isEmpty else { return }
        let gap: CGFloat = 3
        let width = (bounds.width - gap * CGFloat(values.count - 1)) / CGFloat(values.count)
        let numberAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8, weight: .regular),
            .foregroundColor: muted,
        ]
        for (index, value) in values.enumerated() {
            let x = CGFloat(index) * (width + gap)
            let track = NSRect(x: x, y: 12, width: max(2, width), height: 12)
            NSColor(white: 1, alpha: 0.12).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            let fillH = max(2, 12 * CGFloat(min(1, max(0, value))))
            accent.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: 12, width: max(2, width), height: fillH), xRadius: 2, yRadius: 2).fill()
            let number = "\(index + 1)" as NSString
            let size = number.size(withAttributes: numberAttrs)
            number.draw(at: NSPoint(x: x + (width - size.width) / 2, y: 0), withAttributes: numberAttrs)
            if index < efficiencyCount {
                drawBolt(NSRect(x: x + width / 2 - 3, y: 26, width: 6, height: 8))
            }
        }
    }

    private func drawBolt(_ r: NSRect) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: r.minX + r.width * 0.6, y: r.maxY))
        path.line(to: NSPoint(x: r.minX + r.width * 0.1, y: r.minY + r.height * 0.45))
        path.line(to: NSPoint(x: r.minX + r.width * 0.5, y: r.minY + r.height * 0.45))
        path.line(to: NSPoint(x: r.minX + r.width * 0.4, y: r.minY))
        path.line(to: NSPoint(x: r.minX + r.width * 0.9, y: r.minY + r.height * 0.6))
        path.line(to: NSPoint(x: r.minX + r.width * 0.5, y: r.minY + r.height * 0.6))
        path.close()
        NSColor(white: 0.8, alpha: 1).setFill()
        path.fill()
    }
}

private final class PressureStrip: NSView {
    var values: [Int32] = [] { didSet { needsDisplay = true } }
    private let capacity = 60

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 8) }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3)
        NSColor(white: 1, alpha: 0.08).setFill()
        shape.fill()
        guard !values.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        let slot = bounds.width / CGFloat(capacity)
        let offset = capacity - values.count
        for (index, level) in values.enumerated() where level >= 0 {
            pressureColor(level).setFill()
            NSBezierPath(rect: NSRect(x: CGFloat(offset + index) * slot, y: 0, width: slot + 0.5, height: bounds.height)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

private final class PercentPill: NSView {
    let text = NSTextField(labelWithString: "—")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        text.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        text.textColor = .black
        text.alignment = .center
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 18),
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }

    func show(_ value: Double?) {
        text.stringValue = percentText(value)
        if Prefs.usageColors, let value {
            layer?.backgroundColor = usageColor(value).cgColor
        } else {
            layer?.backgroundColor = NSColor.white.cgColor
        }
        text.textColor = .black
    }
}

private final class ValuePill: NSView {
    let text = NSTextField(labelWithString: "—")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        text.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        text.textColor = .black
        text.alignment = .center
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 18),
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }
}

private final class DiskCard {
    let box = NSView()
    let icon = NSImageView()
    let name = NSTextField(labelWithString: "")
    let meta = NSTextField(labelWithString: "")
    let free = NSTextField(labelWithString: "")
    let bar = UsageBar()

    init() {
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor(white: 1, alpha: 0.06).cgColor
        box.layer?.cornerRadius = 8
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        icon.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: nil)?.withSymbolConfiguration(config)
        icon.contentTintColor = .white
        icon.setContentHuggingPriority(.required, for: .horizontal)
        name.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        name.textColor = .white
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        meta.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        meta.textColor = muted
        meta.lineBreakMode = .byTruncatingTail
        free.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        free.textColor = .white
        free.alignment = .right
        free.setContentHuggingPriority(.required, for: .horizontal)
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.heightAnchor.constraint(equalToConstant: 5).isActive = true

        let titles = NSStackView(views: [name, meta])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        let top = NSStackView(views: [icon, titles, free])
        top.orientation = .horizontal
        top.alignment = .centerY
        top.spacing = 8
        let body = NSStackView(views: [top, bar])
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = 6
        body.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        body.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(body)
        NSLayoutConstraint.activate([
            body.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            body.topAnchor.constraint(equalTo: box.topAnchor),
            body.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            top.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -16),
            bar.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -16),
        ])
    }
}

private struct PanelBlock {
    var id: String
    var section: NSView
    var separator: NSView
    var header: NSView
    var reserve: NSLayoutConstraint
}

// MARK: - Panel

private final class StatsPanelController: NSObject {
    let panel: NSPanel
    let background = PanelBackground()
    private let stack = NSStackView()

    private let cpuPill = PercentPill()
    private let cpuChart = HistoryChart()
    private let cpuChevron = NSButton()
    private let cpuExpanded = NSStackView()
    private let loadPills = [ValuePill(), ValuePill(), ValuePill()]
    private let coreStrip = CoreStrip()
    private let cpuIcons = (0..<6).map { _ in NSImageView() }
    private let cpuNames = (0..<6).map { _ in NSTextField(labelWithString: "") }
    private let cpuValues = (0..<6).map { _ in NSTextField(labelWithString: "") }
    private let cpuAppsChevron = NSButton()
    private let cpuAppsList = NSStackView()
    private var cpuRows: [NSStackView] = []

    private let memoryPill = PercentPill()
    private let memoryBar = UsageBar()
    private let memoryLine = NSTextField(labelWithString: "")
    private let memoryChevron = NSButton()
    private let memoryExpanded = NSStackView()
    private let pressureStrip = PressureStrip()
    private let pressureLabel = NSTextField(labelWithString: "")
    private let swapLabel = NSTextField(labelWithString: "")
    private let breakdownLabel = NSTextField(labelWithString: "")
    private let memoryIcons = (0..<6).map { _ in NSImageView() }
    private let memoryNames = (0..<6).map { _ in NSTextField(labelWithString: "") }
    private let memoryValues = (0..<6).map { _ in NSTextField(labelWithString: "") }
    private let memoryAppsChevron = NSButton()
    private let memoryAppsList = NSStackView()
    private var memoryRows: [NSStackView] = []

    private let gpuPill = PercentPill()
    private let gpuBar = UsageBar()
    private let diskChevron = NSButton()
    private let diskExpanded = NSStackView()
    private let otherDisksCaption = NSTextField(labelWithString: "Otros discos")
    private let noOtherDisks = NSTextField(labelWithString: "No hay otros discos conectados.")
    private let diskCards = (0..<4).map { _ in DiskCard() }
    private var shownVolumes = -1
    private let diskPill = PercentPill()
    private let diskBar = UsageBar()
    private let diskLine = NSTextField(labelWithString: "")
    private let diskReadValue = ValuePill()
    private let diskReadUnit = NSTextField(labelWithString: "KB/s")
    private let diskWriteValue = ValuePill()
    private let diskWriteUnit = NSTextField(labelWithString: "KB/s")

    private let netChevron = NSButton()
    private let netExpanded = NSStackView()
    private let netDetail = NSTextField(labelWithString: "")
    private let netPill = PercentPill()
    private let downValue = ValuePill()
    private let downUnit = NSTextField(labelWithString: "KB/s")
    private let upValue = ValuePill()
    private let upUnit = NSTextField(labelWithString: "KB/s")
    private let wifiName = NSTextField(labelWithString: "")
    private let nameButton = NSButton()
    private let ipValue = NSTextField(labelWithString: "")
    private let copyButton = NSButton()

    private let batterySection = NSStackView()
    private let batterySeparator = NSView()
    private let batteryPill = PercentPill()
    private let batteryBar = UsageBar()

    private let trashSection = NSStackView()
    private let trashSize = NSTextField(labelWithString: "")
    private let trashDetail = NSTextField(labelWithString: "")
    private let emptyButton = NSButton()

    private let uptimeLabel = NSTextField(labelWithString: "")
    private let thermalLabel = NSTextField(labelWithString: "")
    private let selfLabel = NSTextField(labelWithString: "")
    private let toolRow = NSStackView()
    private var toolsCenter: NSLayoutConstraint?
    private var toolsAnchor: NSView?
    private var blocks: [PanelBlock] = []

    private let pinButton = NSButton()
    private(set) var isPinned = false
    var onLayout: (() -> Void)?
    var onClose: (() -> Void)?
    var onGear: ((NSButton) -> Void)?
    var onWiFiName: (() -> Void)?
    var onEmptyTrash: (() -> Void)?
    var onRetryTrash: (() -> Void)?
    private var currentIP: String?

    override init() {
        let style: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 520), styleMask: style, backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.contentView = background

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(stack)

        let cpuHeader = header(symbol: "cpu", title: "Procesador", pill: cpuPill, chevron: cpuChevron)
        configureChevron(cpuChevron, action: #selector(toggleCPU))
        let memoryHeader = header(symbol: "memorychip", title: "Memoria", pill: memoryPill, chevron: memoryChevron)
        configureChevron(memoryChevron, action: #selector(toggleMemory))
        let gpuHeader = header(symbol: "cube", title: "GPU", pill: gpuPill, chevron: nil)
        let diskHeader = header(symbol: "internaldrive", title: "Disco", pill: diskPill, chevron: diskChevron)
        let netHeader = header(symbol: "wifi", title: "Red", pill: netPill, chevron: netChevron)
        configureChevron(diskChevron, action: #selector(toggleDisk))
        configureChevron(netChevron, action: #selector(toggleNet))
        let batteryHeader = header(symbol: "battery.100percent", title: "Batería", pill: batteryPill, chevron: nil)

        buildCPUExpanded()
        buildMemoryExpanded()
        buildDetailStacks()
        styleBody(memoryLine)
        styleBody(diskLine)
        styleBody(uptimeLabel)
        styleBody(thermalLabel)
        memoryLine.maximumNumberOfLines = 2
        diskLine.maximumNumberOfLines = 2

        let speeds = speedRow()
        let wifiRow = infoRow(caption: "Wi-Fi", value: wifiName, extra: nameButton)
        let ipRow = infoRow(caption: "Local", value: ipValue, extra: copyButton)
        configureTextButton(nameButton, title: "Nombre", action: #selector(askWiFiName))
        configureIconButton(copyButton, symbol: "doc.on.doc", action: #selector(copyIP))
        nameButton.isHidden = true

        let trashHeader = header(symbol: "trash", title: "Papelera", pill: nil, chevron: nil)
        styleBody(trashDetail)
        trashSize.font = NSFont.systemFont(ofSize: 18, weight: .semibold)
        trashSize.textColor = .systemOrange
        trashSize.lineBreakMode = .byTruncatingTail
        configureTextButton(emptyButton, title: "Vaciar", action: #selector(emptyTrash))
        let trashNumbers = NSStackView(views: [trashSize, trashDetail])
        trashNumbers.orientation = .vertical
        trashNumbers.alignment = .leading
        trashNumbers.spacing = 1
        let trashBody = NSStackView(views: [trashNumbers, emptyButton])
        trashBody.orientation = .horizontal
        trashBody.alignment = .centerY
        trashBody.spacing = 8
        emptyButton.setContentHuggingPriority(.required, for: .horizontal)

        let uptimeHeader = header(symbol: "clock", title: "Encendido", pill: nil, chevron: nil)

        batterySection.orientation = .vertical
        batterySection.alignment = .leading
        batterySection.spacing = 6
        batterySection.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        batterySection.addArrangedSubview(batteryHeader.row)
        batterySection.addArrangedSubview(batteryBar)
        batterySection.isHidden = true
        batterySeparator.wantsLayer = true
        batterySeparator.layer?.backgroundColor = NSColor(white: 1, alpha: 0.10).cgColor
        batterySeparator.isHidden = true

        let diskIO = ioRow(read: diskReadValue, readUnit: diskReadUnit, write: diskWriteValue, writeUnit: diskWriteUnit)
        addBlock("Procesador", makeSection([cpuHeader.row, cpuChart, cpuExpanded]), cpuHeader)
        addBlock("Memoria", makeSection([memoryHeader.row, memoryBar, memoryLine, memoryExpanded]), memoryHeader)
        addBlock("GPU", makeSection([gpuHeader.row, gpuBar]), gpuHeader)
        addBlock("Disco", makeSection([diskHeader.row, diskBar, diskLine, diskIO, diskExpanded]), diskHeader)
        let netSection = makeSection([netHeader.row, speeds, wifiRow, ipRow, netExpanded])
        addFull(netSection)
        addFull(batterySeparator)
        addFull(batterySection)
        let netLine = makeHairline()
        blocks.append(PanelBlock(id: "Red", section: netSection, separator: netLine, header: netHeader.row, reserve: netHeader.reserve))
        addBlock("Papelera", makeSection([trashHeader.row, trashBody]), trashHeader)
        addBlock("Encendido", makeSection([uptimeHeader.row, uptimeLabel, thermalLabel]), uptimeHeader)
        addFull(makeSection([selfLabel]))

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -6),
            cpuChart.heightAnchor.constraint(equalToConstant: 28),
            memoryBar.heightAnchor.constraint(equalToConstant: 6),
            diskBar.heightAnchor.constraint(equalToConstant: 6),
            batteryBar.heightAnchor.constraint(equalToConstant: 6),
            batterySeparator.heightAnchor.constraint(equalToConstant: 1),
            coreStrip.heightAnchor.constraint(equalToConstant: 34),
        ])
        stretch(cpuHeader.row)
        stretch(memoryHeader.row)
        stretch(diskHeader.row)
        stretch(netHeader.row)
        stretch(batteryHeader.row)
        stretch(trashHeader.row)
        stretch(uptimeHeader.row)
        stretch(cpuChart)
        stretch(memoryBar)
        stretch(diskBar)
        stretch(batteryBar)
        stretch(memoryLine)
        stretch(diskLine)
        stretch(diskIO)
        stretch(uptimeLabel)
        stretch(thermalLabel)
        stretch(breakdownLabel)
        stretch(cpuExpanded)
        stretch(memoryExpanded)
        stretch(speeds)
        stretch(wifiRow)
        stretch(ipRow)
        stretch(trashBody)
        stretch(gpuHeader.row)
        stretch(gpuBar)
        stretch(diskExpanded)
        stretch(netExpanded)
        stretch(selfLabel)

        toolRow.orientation = .horizontal
        toolRow.spacing = 2
        toolRow.translatesAutoresizingMaskIntoConstraints = false
        toolRow.addArrangedSubview(pinButton)
        toolRow.addArrangedSubview(gearButton())
        toolRow.addArrangedSubview(closeButton())
        background.addSubview(toolRow)
        toolsCenter = toolRow.centerYAnchor.constraint(equalTo: cpuHeader.row.centerYAnchor)
        toolsAnchor = cpuHeader.row
        NSLayoutConstraint.activate([
            toolsCenter!,
            toolRow.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -8),
        ])
        configureIconButton(pinButton, symbol: "pin", action: #selector(togglePin))
        pinButton.toolTip = "Mantener abierto"

        cpuExpanded.isHidden = true
        memoryExpanded.isHidden = true
        stack.detachesHiddenViews = true
    }

    func show() {
        fit()
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    func fit() {
        var size = NSSize(width: panelWidth, height: max(panel.frame.height, 200))
        panel.setContentSize(size)
        background.layoutSubtreeIfNeeded()
        let measured = stack.fittingSize.height + 16
        if measured > 80 { size.height = measured }
        panel.setContentSize(size)
    }

    func place(under button: NSStatusBarButton) {
        guard let window = button.window else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let size = panel.frame.size
        var x = rect.midX - size.width / 2
        let screen = NSScreen.screens.first { NSMouseInRect(rect.origin, $0.frame, false) } ?? button.window?.screen ?? NSScreen.main
        if let area = screen?.visibleFrame {
            x = min(max(x, area.minX + 8), area.maxX - size.width - 8)
        }
        let y = rect.minY - size.height + 2
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        background.arrowX = rect.midX - x
        background.needsDisplay = true
    }

    func apply(fast: FastSnapshot, history: [Double], pressures: [Int32], trash: TrashSnapshot?, emptying: Bool, locationDenied: Bool) {
        cpuPill.show(fast.cpu)
        cpuChart.values = history
        cpuChart.bars = Prefs.chartStyle == "Barras"
        cpuChart.color = indicatorColor(fast.cpu)
        coreStrip.efficiencyCount = fast.efficiencyCores
        gpuPill.show(fast.gpu)
        gpuBar.fraction = CGFloat((fast.gpu ?? 0) / 100)
        gpuBar.color = indicatorColor(fast.gpu)
        for (index, pill) in loadPills.enumerated() {
            pill.text.stringValue = index < fast.load.count ? String(format: "%.2f", fast.load[index]) : "—"
        }
        coreStrip.values = fast.cores
        coreStrip.isHidden = fast.cores.isEmpty
        fill(icons: cpuIcons, names: cpuNames, values: cpuValues, rows: cpuRows, items: fast.topCPU) { formatCPU($0.cpu) }

        let memoryPercent = fast.memoryTotal > 0 ? Double(fast.memoryUsed) / Double(fast.memoryTotal) * 100 : nil
        memoryPill.show(memoryPercent)
        memoryBar.fraction = CGFloat((memoryPercent ?? 0) / 100)
        memoryBar.color = indicatorColor(memoryPercent)
        if fast.memoryTotal > 0 {
            memoryLine.stringValue = "\(formatMemory(fast.memoryUsed)) de \(formatMemory(fast.memoryTotal)) en uso."
        } else {
            memoryLine.stringValue = "Sin dato de memoria."
        }
        pressureLabel.stringValue = "Presión: \(pressureName(fast.pressure))"
        pressureLabel.textColor = pressureColor(fast.pressure)
        pressureStrip.values = pressures
        swapLabel.stringValue = "\(formatMemory(fast.swapUsed)) de intercambio"
        breakdownLabel.stringValue = "\(formatMemory(fast.memoryActive)) activa, \(formatMemory(fast.memoryCompressed)) comprimida, \(formatMemory(fast.memoryWired)) reservada"
        fill(icons: memoryIcons, names: memoryNames, values: memoryValues, rows: memoryRows, items: fast.topMemory) { formatMemory($0.memory) }

        if let free = fast.diskFree, let total = fast.diskTotal, total > 0 {
            let used = max(0, total - free)
            let fraction = min(1, Double(used) / Double(total))
            diskPill.show(fraction * 100)
            diskBar.fraction = CGFloat(fraction)
            diskBar.color = indicatorColor(fraction * 100)
            diskLine.stringValue = "\(formatFile(free)) de \(formatFile(total)) libres."
            fillVolumes(fast.volumes)
        } else {
            diskPill.show(nil)
            diskBar.fraction = 0
            diskBar.color = accent
            diskLine.stringValue = "Sin dato de disco."
            fillVolumes([])
        }
        applyRate(fast.diskRead, value: diskReadValue, unit: diskReadUnit)
        applyRate(fast.diskWrite, value: diskWriteValue, unit: diskWriteUnit)

        netPill.show(fast.linkPercent)
        netPill.isHidden = (fast.linkPercent ?? 0) < 1
        var netLines = ["Interfaz: \(fast.interfaceName ?? "—")"]
        if fast.linkMbps > 0 { netLines.append("Velocidad de enlace: \(Int(fast.linkMbps)) Mb/s") }
        netLines.append("Desde que se abrió: ↓ \(formatFile(Int64(fast.sessionDown))) · ↑ \(formatFile(Int64(fast.sessionUp)))")
        netDetail.stringValue = netLines.joined(separator: "\n")
        applyRate(fast.downBps, value: downValue, unit: downUnit)
        applyRate(fast.upBps, value: upValue, unit: upUnit)
        if let ssid = fast.ssid {
            wifiName.stringValue = ssid
            nameButton.isHidden = true
        } else if fast.wifiConnected {
            wifiName.stringValue = "Conectado"
            nameButton.isHidden = false
            nameButton.title = locationDenied ? "Ajustes" : "Nombre"
        } else if !fast.wifiPower {
            wifiName.stringValue = "Apagado"
            nameButton.isHidden = true
        } else {
            wifiName.stringValue = "Sin conexión"
            nameButton.isHidden = true
        }
        currentIP = fast.ip
        ipValue.stringValue = fast.ip ?? "Sin dirección"
        copyButton.isHidden = fast.ip == nil

        let hasBattery = fast.battery != nil
        batterySection.isHidden = !hasBattery
        batterySeparator.isHidden = !hasBattery
        if let battery = fast.battery {
            batteryPill.show(battery)
            batteryBar.fraction = CGFloat(min(100, max(0, battery)) / 100)
        }

        if emptying {
            trashSize.stringValue = "Vaciando…"
            trashSize.textColor = muted
            trashDetail.stringValue = ""
            emptyButton.isHidden = false
            emptyButton.isEnabled = false
        } else if let trash {
            emptyButton.isEnabled = true
            if trash.readable {
                if trash.items == 0 {
                    trashSize.stringValue = "Vacía"
                    trashSize.textColor = muted
                    trashDetail.stringValue = "Nada para borrar"
                    emptyButton.isHidden = true
                } else {
                    trashSize.stringValue = formatFile(trash.bytes)
                    trashSize.textColor = .systemOrange
                    let noun = trash.items == 1 ? "elemento" : "elementos"
                    trashDetail.stringValue = "\(trash.items) \(noun)"
                    emptyButton.isHidden = false
                    setCapsule(emptyButton, "Vaciar")
                }
            } else {
                trashSize.stringValue = "Sin permiso"
                trashSize.textColor = muted
                trashDetail.stringValue = "Finder tiene que autorizar la lectura"
                emptyButton.isHidden = false
                setCapsule(emptyButton, "Permitir")
            }
        } else {
            trashSize.stringValue = "…"
            trashSize.textColor = muted
            trashDetail.stringValue = ""
            emptyButton.isHidden = true
        }

        if let boot = fast.boot {
            uptimeLabel.stringValue = formatUptime(Date().timeIntervalSince(boot))
        } else {
            uptimeLabel.stringValue = "Sin dato"
        }
        let thermal = thermalPresentation(fast.thermal)
        thermalLabel.stringValue = thermal.0
        thermalLabel.textColor = thermal.1
        applySections()
        if let cpu = fast.selfCPU {
            selfLabel.stringValue = "Uso de Mac Stats: \(String(format: "%.1f", cpu))% CPU · \(formatFile(Int64(fast.selfMemory)))"
        } else {
            selfLabel.stringValue = "Uso de Mac Stats: calculando…"
        }
    }

    private func applySections() {
        var firstHeader: NSView?
        for block in blocks {
            let visible = Prefs.sectionVisible(block.id)
            block.section.isHidden = !visible
            block.separator.isHidden = !visible
            block.reserve.constant = 0
            if visible, firstHeader == nil {
                firstHeader = block.header
                block.reserve.constant = 76
            }
        }
        guard let header = firstHeader, header !== toolsAnchor else { return }
        toolsCenter?.isActive = false
        toolsCenter = toolRow.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        toolsCenter?.isActive = true
        toolsAnchor = header
    }

    private func applyRate(_ rate: Double?, value: ValuePill, unit: NSTextField) {
        guard let rate else {
            value.text.stringValue = "—"
            unit.stringValue = "KB/s"
            return
        }
        let parts = formatRate(rate)
        value.text.stringValue = parts.0
        unit.stringValue = parts.1
    }

    private func fill(icons: [NSImageView], names: [NSTextField], values: [NSTextField], rows: [NSStackView], items: [ProcRow], value: (ProcRow) -> String) {
        for index in 0..<rows.count {
            let visible = index < items.count
            rows[index].isHidden = !visible
            guard visible else { continue }
            let item = items[index]
            names[index].stringValue = item.name
            values[index].stringValue = value(item)
            icons[index].image = appIcon(item.iconPath)
        }
    }

    private func appIcon(_ path: String) -> NSImage {
        let image: NSImage
        if path.isEmpty {
            image = NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        } else {
            image = NSWorkspace.shared.icon(forFile: path)
        }
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    @objc private func toggleCPUApps() {
        cpuAppsList.isHidden.toggle()
        setChevron(cpuAppsChevron, expanded: !cpuAppsList.isHidden)
        onLayout?()
    }

    @objc private func toggleMemoryApps() {
        memoryAppsList.isHidden.toggle()
        setChevron(memoryAppsChevron, expanded: !memoryAppsList.isHidden)
        onLayout?()
    }

    @objc private func toggleCPU() {
        cpuExpanded.isHidden.toggle()
        setChevron(cpuChevron, expanded: !cpuExpanded.isHidden)
        onLayout?()
    }

    @objc private func toggleMemory() {
        memoryExpanded.isHidden.toggle()
        setChevron(memoryChevron, expanded: !memoryExpanded.isHidden)
        onLayout?()
    }

    @objc private func toggleDisk() {
        diskExpanded.isHidden.toggle()
        setChevron(diskChevron, expanded: !diskExpanded.isHidden)
        onLayout?()
    }

    @objc private func toggleNet() {
        netExpanded.isHidden.toggle()
        setChevron(netChevron, expanded: !netExpanded.isHidden)
        onLayout?()
    }

    @objc private func togglePin() {
        isPinned.toggle()
        let name = isPinned ? "pin.fill" : "pin"
        pinButton.image = NSImage(systemSymbolName: name, accessibilityDescription: "Fijar")
        pinButton.contentTintColor = isPinned ? accent : NSColor(white: 0.82, alpha: 1)
    }

    @objc private func gear(_ sender: NSButton) { onGear?(sender) }

    @objc private func closePanel() { onClose?() }

    @objc private func askWiFiName() { onWiFiName?() }

    @objc private func copyIP() {
        guard let currentIP else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentIP, forType: .string)
        copyButton.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Copiado")
        copyButton.contentTintColor = accent
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.copyButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copiar")
            self?.copyButton.contentTintColor = NSColor(white: 0.82, alpha: 1)
        }
    }

    @objc private func emptyTrash() {
        if emptyButton.title == "Permitir" {
            onRetryTrash?()
        } else {
            onEmptyTrash?()
        }
    }

    private func setCapsule(_ button: NSButton, _ title: String) {
        button.title = title
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: accent,
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
        ])
    }

    private func buildCPUExpanded() {
        cpuExpanded.orientation = .vertical
        cpuExpanded.alignment = .leading
        cpuExpanded.spacing = 6
        let loadRow = NSStackView()
        loadRow.orientation = .horizontal
        loadRow.alignment = .centerY
        loadRow.spacing = 6
        let caption = captionLabel("Carga")
        loadRow.addArrangedSubview(caption)
        for pill in loadPills { loadRow.addArrangedSubview(pill) }
        cpuExpanded.addArrangedSubview(loadRow)
        let coreCaption = captionLabel("Núcleos")
        cpuExpanded.addArrangedSubview(coreCaption)
        cpuExpanded.addArrangedSubview(coreStrip)
        let cpuAppsHeader = appsHeader(cpuAppsChevron, action: #selector(toggleCPUApps))
        cpuExpanded.addArrangedSubview(cpuAppsHeader)
        cpuAppsHeader.widthAnchor.constraint(equalTo: cpuExpanded.widthAnchor).isActive = true
        cpuAppsList.orientation = .vertical
        cpuAppsList.alignment = .leading
        cpuAppsList.spacing = 4
        cpuAppsList.isHidden = true
        cpuExpanded.addArrangedSubview(cpuAppsList)
        cpuAppsList.widthAnchor.constraint(equalTo: cpuExpanded.widthAnchor).isActive = true
        cpuRows = (0..<cpuNames.count).map { index in
            let row = appRow(icon: cpuIcons[index], name: cpuNames[index], value: cpuValues[index])
            row.isHidden = true
            cpuAppsList.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: cpuAppsList.widthAnchor).isActive = true
            return row
        }
    }

    private func buildMemoryExpanded() {
        memoryExpanded.orientation = .vertical
        memoryExpanded.alignment = .leading
        memoryExpanded.spacing = 4
        styleBody(pressureLabel)
        styleBody(swapLabel)
        styleBody(breakdownLabel)
        pressureLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        breakdownLabel.maximumNumberOfLines = 2
        memoryExpanded.addArrangedSubview(pressureLabel)
        memoryExpanded.addArrangedSubview(pressureStrip)
        pressureStrip.widthAnchor.constraint(equalTo: memoryExpanded.widthAnchor).isActive = true
        memoryExpanded.addArrangedSubview(swapLabel)
        memoryExpanded.addArrangedSubview(breakdownLabel)
        let memoryAppsHeader = appsHeader(memoryAppsChevron, action: #selector(toggleMemoryApps))
        memoryExpanded.addArrangedSubview(memoryAppsHeader)
        memoryAppsHeader.widthAnchor.constraint(equalTo: memoryExpanded.widthAnchor).isActive = true
        memoryAppsList.orientation = .vertical
        memoryAppsList.alignment = .leading
        memoryAppsList.spacing = 4
        memoryAppsList.isHidden = true
        memoryExpanded.addArrangedSubview(memoryAppsList)
        memoryAppsList.widthAnchor.constraint(equalTo: memoryExpanded.widthAnchor).isActive = true
        memoryRows = (0..<memoryNames.count).map { index in
            let row = appRow(icon: memoryIcons[index], name: memoryNames[index], value: memoryValues[index])
            row.isHidden = true
            memoryAppsList.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: memoryAppsList.widthAnchor).isActive = true
            return row
        }
    }

    private func buildDetailStacks() {
        diskExpanded.orientation = .vertical
        diskExpanded.alignment = .leading
        diskExpanded.spacing = 8
        diskExpanded.isHidden = true
        otherDisksCaption.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        otherDisksCaption.textColor = .white
        styleBody(noOtherDisks)
        diskExpanded.addArrangedSubview(otherDisksCaption)
        diskExpanded.addArrangedSubview(noOtherDisks)
        for card in diskCards {
            card.box.isHidden = true
            diskExpanded.addArrangedSubview(card.box)
            card.box.widthAnchor.constraint(equalTo: diskExpanded.widthAnchor).isActive = true
        }

        netExpanded.orientation = .vertical
        netExpanded.alignment = .leading
        netExpanded.spacing = 4
        netExpanded.isHidden = true
        styleBody(netDetail)
        netDetail.maximumNumberOfLines = 0
        netExpanded.addArrangedSubview(netDetail)
        netDetail.widthAnchor.constraint(equalTo: netExpanded.widthAnchor).isActive = true
        styleBody(selfLabel)
    }

    private func fillVolumes(_ volumes: [VolumeRow]) {
        let shown = Array(volumes.prefix(diskCards.count))
        noOtherDisks.isHidden = !shown.isEmpty
        for (index, card) in diskCards.enumerated() {
            guard index < shown.count else {
                card.box.isHidden = true
                continue
            }
            let volume = shown[index]
            card.box.isHidden = false
            card.name.stringValue = volume.name
            card.meta.stringValue = "\(volumeKind(volume.kind)) · \(formatFile(volume.total))"
            card.free.stringValue = "\(formatFile(volume.free)) libres"
            let symbol = volume.kind == "Red" ? "externaldrive.connected.to.line.below" : (volume.kind == "Interno" ? "internaldrive" : "externaldrive")
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            card.icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: volume.name)?.withSymbolConfiguration(config)
            let fraction = volume.total > 0 ? min(1, Double(max(0, volume.total - volume.free)) / Double(volume.total)) : 0
            card.bar.fraction = CGFloat(fraction)
            card.bar.color = indicatorColor(fraction * 100)
        }
        if !diskExpanded.isHidden, shownVolumes != shown.count {
            shownVolumes = shown.count
            onLayout?()
        } else {
            shownVolumes = shown.count
        }
    }

    private func volumeKind(_ kind: String) -> String {
        switch kind {
        case "Interno": return "Disco interno"
        case "Red": return "Disco en red"
        default: return "Disco externo"
        }
    }

    private func addFull(_ view: NSView) {
        stack.addArrangedSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func makeHairline() -> NSView {
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor(white: 1, alpha: 0.10).cgColor
        addFull(line)
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return line
    }

    private func addBlock(_ id: String, _ section: NSView, _ header: (row: NSStackView, reserve: NSLayoutConstraint)) {
        addFull(section)
        let line = makeHairline()
        blocks.append(PanelBlock(id: id, section: section, separator: line, header: header.row, reserve: header.reserve))
    }

    private func makeSection(_ views: [NSView]) -> NSStackView {
        let section = NSStackView(views: views)
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 6
        section.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        return section
    }

    private func stretch(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        if let section = view.superview as? NSStackView {
            view.widthAnchor.constraint(equalTo: section.widthAnchor, constant: -24).isActive = true
        }
    }

    private func header(symbol: String, title: String, pill: NSView?, chevron: NSButton?) -> (row: NSStackView, reserve: NSLayoutConstraint) {
        let icon = NSImageView()
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(config)
        icon.contentTintColor = .white
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        var views: [NSView] = [icon, label, spacer]
        if let pill { views.append(pill) }
        if let chevron { views.append(chevron) }
        let gap = NSView()
        let reserve = gap.widthAnchor.constraint(equalToConstant: 0)
        reserve.isActive = true
        views.append(gap)
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        return (row, reserve)
    }

    private func ioRow(read: ValuePill, readUnit: NSTextField, write: ValuePill, writeUnit: NSTextField) -> NSStackView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [
            captionLabel("Lectura"),
            read,
            readUnit,
            spacer,
            captionLabel("Escritura"),
            write,
            writeUnit,
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 4
        readUnit.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        readUnit.textColor = muted
        writeUnit.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        writeUnit.textColor = muted
        return row
    }

    private func speedRow() -> NSStackView {
        let row = NSStackView(views: [
            speedGroup(arrow: "arrow.down", value: downValue, unit: downUnit),
            NSView(),
            speedGroup(arrow: "arrow.up", value: upValue, unit: upUnit),
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .equalSpacing
        return row
    }

    private func speedGroup(arrow: String, value: ValuePill, unit: NSTextField) -> NSStackView {
        let icon = NSImageView()
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
        icon.image = NSImage(systemSymbolName: arrow, accessibilityDescription: nil)?.withSymbolConfiguration(config)
        icon.contentTintColor = accent
        unit.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        unit.textColor = muted
        let group = NSStackView(views: [icon, value, unit])
        group.orientation = .horizontal
        group.alignment = .centerY
        group.spacing = 4
        return group
    }

    private func infoRow(caption: String, value: NSTextField, extra: NSView) -> NSStackView {
        let captionField = captionLabel(caption)
        captionField.widthAnchor.constraint(equalToConstant: 42).isActive = true
        value.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        value.textColor = .white
        value.lineBreakMode = .byTruncatingTail
        value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [captionField, value, extra])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        return row
    }

    private func appsHeader(_ chevron: NSButton, action: Selector) -> NSStackView {
        let button = NSButton(title: "Apps", target: self, action: action)
        button.isBordered = false
        button.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        button.contentTintColor = .white
        button.alignment = .left
        button.setContentHuggingPriority(.required, for: .horizontal)
        configureChevron(chevron, action: action)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [button, spacer, chevron])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func appRow(icon: NSImageView, name: NSTextField, value: NSTextField) -> NSStackView {
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 16).isActive = true
        name.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        name.textColor = NSColor(white: 1, alpha: 0.92)
        name.lineBreakMode = .byTruncatingTail
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        value.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        value.textColor = .white
        value.alignment = .right
        value.setContentHuggingPriority(.required, for: .horizontal)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [icon, name, spacer, value])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func captionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.textColor = muted
        return label
    }

    private func styleBody(_ label: NSTextField) {
        label.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        label.textColor = muted
        label.lineBreakMode = .byWordWrapping
    }

    private func configureChevron(_ button: NSButton, action: Selector) {
        button.isBordered = false
        button.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Detalle")
        button.imageScaling = .scaleProportionallyDown
        button.contentTintColor = NSColor(white: 0.82, alpha: 1)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 16).isActive = true
        button.heightAnchor.constraint(equalToConstant: 16).isActive = true
    }

    private func setChevron(_ button: NSButton, expanded: Bool) {
        let name = expanded ? "chevron.down" : "chevron.right"
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: "Detalle")
    }

    private func configureIconButton(_ button: NSButton, symbol: String, action: Selector) {
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imageScaling = .scaleProportionallyDown
        button.contentTintColor = NSColor(white: 0.82, alpha: 1)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        button.heightAnchor.constraint(equalToConstant: 22).isActive = true
    }

    private func configureTextButton(_ button: NSButton, title: String, action: Selector) {
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor(white: 1, alpha: 0.12).cgColor
        button.layer?.cornerRadius = 9
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: accent,
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
        ])
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 18).isActive = true
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
    }

    private func gearButton() -> NSButton {
        let button = NSButton()
        configureIconButton(button, symbol: "gearshape", action: #selector(gear(_:)))
        button.toolTip = "Ajustes"
        return button
    }

    private func closeButton() -> NSButton {
        let button = NSButton()
        configureIconButton(button, symbol: "xmark", action: #selector(closePanel))
        button.toolTip = "Cerrar"
        return button
    }

    private func formatCPU(_ value: Double) -> String {
        if value >= 10 { return "\(Int(value.rounded()))%" }
        return String(format: "%.1f%%", value)
    }
}

// MARK: - Localización

private final class LocationAccess: NSObject, CLLocationManagerDelegate {
    let manager = CLLocationManager()
    var onUpdate: (() -> Void)?
    private(set) var status: CLAuthorizationStatus = .notDetermined
    private var primed = false

    func prepare() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        status = manager.authorizationStatus
    }

    var isGranted: Bool { status == .authorizedAlways }

    func ask() {
        status = manager.authorizationStatus
        guard status == .notDetermined else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        manager.requestWhenInUseAuthorization()
    }

    func primeOnce() {
        guard isGranted, !primed else { return }
        primed = true
        manager.startUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        if status != .notDetermined { NSApp.setActivationPolicy(.accessory) }
        onUpdate?()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        manager.stopUpdatingLocation()
        onUpdate?()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        manager.stopUpdatingLocation()
        onUpdate?()
    }
}

// MARK: - App

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let location = LocationAccess()
    private var panel = StatsPanelController()
    private var statusItem: NSStatusItem!
    private var fast = FastSnapshot(
        cpu: nil, load: [], cores: [], memoryUsed: 0, memoryTotal: 0,
        memoryActive: 0, memoryWired: 0, memoryCompressed: 0, swapUsed: 0,
        pressure: -1, topCPU: [], topMemory: [], diskName: nil, diskFree: nil,
        diskTotal: nil, wifiPower: false, wifiConnected: false, ssid: nil, ip: nil,
        downBps: nil, upBps: nil, linkPercent: nil, battery: nil, boot: nil
    )
    private var history = Array(repeating: 0.0, count: 40)
    private var pressures: [Int32] = []
    private var trash: TrashSnapshot?
    private var fastBusy = false
    private var trashBusy = false
    private var emptying = false
    private var monitors: [Any] = []
    private var ignoreCloseUntil = Date.distantPast
    private var menuOpen = false
    private var fastTimer: Timer?
    private var trashTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        location.onUpdate = { [weak self] in self?.pollFast() }
        location.prepare()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePanel)
        }

        wirePanel()

        apply()
        pollFast()
        pollTrash()
        fastTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.pollFast()
        }
        trashTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.pollTrash()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(refreshNow), name: NSWorkspace.didWakeNotification, object: nil
        )
    }

    private func wirePanel() {
        panel.onLayout = { [weak self] in self?.relayout() }
        panel.onClose = { [weak self] in self?.closePanel() }
        panel.onGear = { [weak self] button in self?.showGear(button) }
        panel.onWiFiName = { [weak self] in self?.revealWiFiName() }
        panel.onEmptyTrash = { [weak self] in self?.confirmEmptyTrash() }
        panel.onRetryTrash = { [weak self] in self?.pollTrash() }
    }

    /// Los colores se fijan al crear las vistas, así que al cambiarlos se reconstruye el panel.
    private func rebuildPanel() {
        let wasVisible = panel.panel.isVisible
        panel.panel.orderOut(nil)
        removeMonitors()
        panel = StatsPanelController()
        wirePanel()
        apply()
        if wasVisible { openPanel() }
    }

    @objc private func togglePanel() {
        if panel.panel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    private func openPanel() {
        ignoreCloseUntil = Date().addingTimeInterval(0.25)
        panel.fit()
        if let button = statusItem.button { panel.place(under: button) }
        panel.show()
        installMonitors()
        pollFast()
        pollTrash()
    }

    private func closePanel() {
        panel.panel.orderOut(nil)
        removeMonitors()
    }

    private func relayout() {
        panel.fit()
        if let button = statusItem.button, panel.panel.isVisible {
            panel.place(under: button)
        }
    }

    private func installMonitors() {
        removeMonitors()
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            self?.closeFromOutside()
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            guard let self else { return event }
            if self.shouldIgnore(event) { return event }
            self.closeFromOutside()
            return event
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            if event.keyCode == 53 {
                self?.closePanel()
                return nil
            }
            return event
        }) { monitors.append(monitor) }
    }

    private func removeMonitors() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
    }

    private func shouldIgnore(_ event: NSEvent) -> Bool {
        if Date() < ignoreCloseUntil || panel.isPinned || menuOpen { return true }
        if event.window == panel.panel { return true }
        if let button = statusItem.button, event.window == button.window {
            let point = button.convert(event.locationInWindow, from: nil)
            if button.bounds.contains(point) { return true }
        }
        return false
    }

    private func closeFromOutside() {
        if Date() < ignoreCloseUntil || panel.isPinned || menuOpen { return }
        closePanel()
    }

    @objc private func refreshNow() {
        pollFast()
        pollTrash()
    }

    private func revealWiFiName() {
        if location.status == .denied || location.status == .restricted {
            openSettings([
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices",
                "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices",
            ])
            return
        }
        location.ask()
        if location.isGranted { location.primeOnce() }
    }

    private func confirmEmptyTrash() {
        guard let trash, trash.readable, trash.items > 0 else { return }
        closePanel()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "¿Vaciar la papelera?"
        let noun = trash.items == 1 ? "elemento" : "elementos"
        alert.informativeText = "Se van a borrar \(trash.items) \(noun), \(formatFile(trash.bytes))."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Vaciar")
        alert.addButton(withTitle: "Cancelar")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        emptying = true
        apply()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let failure = emptyFinderTrash()
            DispatchQueue.main.async {
                guard let self else { return }
                self.emptying = false
                if let failure { self.alert("No se pudo vaciar la papelera", failure) }
                self.pollTrash()
            }
        }
    }

    private func showGear(_ button: NSButton) {
        let menu = NSMenu()
        let login = NSMenuItem(title: "Arrancar al iniciar el Mac", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        let status = SMAppService.mainApp.status
        login.state = status == .enabled ? .on : .off
        if status == .requiresApproval { login.title = "Arrancar al iniciar el Mac (pendiente)" }
        let colorMenu = NSMenu()
        for choice in accentChoices {
            let item = NSMenuItem(title: choice.name, action: #selector(pickColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.name
            item.state = choice.name == Prefs.colorName ? .on : .off
            colorMenu.addItem(item)
        }
        let colorItem = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        colorItem.submenu = colorMenu

        let styleMenu = NSMenu()
        for style in ["Área", "Barras"] {
            let item = NSMenuItem(title: style, action: #selector(pickStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style
            item.state = style == Prefs.chartStyle ? .on : .off
            styleMenu.addItem(item)
        }
        let styleItem = NSMenuItem(title: "Gráfica", action: nil, keyEquivalent: "")
        styleItem.submenu = styleMenu

        let quit = NSMenuItem(title: "Cerrar Mac Stats", action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        let usageItem = NSMenuItem(title: "Color según uso", action: #selector(toggleUsageColors), keyEquivalent: "")
        usageItem.target = self
        usageItem.state = Prefs.usageColors ? .on : .off
        let staticItem = NSMenuItem(title: "Icono estático", action: #selector(toggleStaticIcon), keyEquivalent: "")
        staticItem.target = self
        staticItem.state = Prefs.staticIcon ? .on : .off

        let barMenu = NSMenu()
        for choice in [("CPU", barCPU), ("Memoria", barMemory), ("Disco", barDisk), ("Red", barNetwork)] {
            let item = NSMenuItem(title: choice.0, action: #selector(toggleBar(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.1
            item.state = Prefs.barShows(choice.1) ? .on : .off
            barMenu.addItem(item)
        }
        let barItem = NSMenuItem(title: "Barra de menú", action: nil, keyEquivalent: "")
        barItem.submenu = barMenu

        let sectionMenu = NSMenu()
        for id in sectionOrder {
            let item = NSMenuItem(title: id, action: #selector(toggleSection(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = Prefs.sectionVisible(id) ? .on : .off
            sectionMenu.addItem(item)
        }
        let sectionItem = NSMenuItem(title: "Secciones", action: nil, keyEquivalent: "")
        sectionItem.submenu = sectionMenu

        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(colorItem)
        menu.addItem(styleItem)
        menu.addItem(usageItem)
        menu.addItem(staticItem)
        menu.addItem(barItem)
        menu.addItem(sectionItem)
        menu.addItem(.separator())
        menu.addItem(quit)
        menuOpen = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
        menuOpen = false
    }

    @objc private func pickColor(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        Prefs.colorName = name
        rebuildPanel()
    }

    @objc private func toggleUsageColors() {
        Prefs.usageColors.toggle()
        apply()
    }

    @objc private func toggleStaticIcon() {
        Prefs.staticIcon.toggle()
        apply()
    }

    @objc private func toggleBar(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        Prefs.setBar(key, !Prefs.barShows(key))
        apply()
    }

    @objc private func toggleSection(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Prefs.setSection(id, visible: !Prefs.sectionVisible(id))
        apply()
        if panel.panel.isVisible { relayout() }
    }

    @objc private func pickStyle(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        Prefs.chartStyle = name
        apply()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            alert("No se pudo cambiar el arranque", error.localizedDescription)
        }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }

    private func pollFast() {
        guard !fastBusy else { return }
        fastBusy = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let snap = collectFast()
            DispatchQueue.main.async {
                guard let self else { return }
                self.fastBusy = false
                self.fast = snap
                self.pressures.append(snap.pressure)
                if self.pressures.count > 60 { self.pressures.removeFirst(self.pressures.count - 60) }
                if let cpu = snap.cpu {
                    self.history.append(min(1, max(0, cpu / 100)))
                    if self.history.count > 40 { self.history.removeFirst(self.history.count - 40) }
                }
                if snap.wifiConnected && snap.ssid == nil && self.location.isGranted {
                    self.location.primeOnce()
                }
                self.apply()
            }
        }
    }

    private func pollTrash() {
        guard !trashBusy, !emptying else { return }
        trashBusy = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let snap = collectTrash()
            DispatchQueue.main.async {
                guard let self else { return }
                self.trashBusy = false
                self.trash = snap
                self.apply()
                if self.panel.panel.isVisible { self.relayout() }
            }
        }
    }

    private func apply() {
        let denied = location.status == .denied || location.status == .restricted
        panel.apply(fast: fast, history: history, pressures: pressures, trash: trash, emptying: emptying, locationDenied: denied)
        if let button = statusItem.button {
            button.image = menuBarImage(cpu: fast.cpu, memory: memoryFraction(), disk: diskFraction(), pressure: fast.pressure, down: fast.downBps, up: fast.upBps)
            button.toolTip = tooltip()
        }
    }

    private func diskFraction() -> Double? {
        guard let free = fast.diskFree, let total = fast.diskTotal, total > 0 else { return nil }
        return Double(total - free) / Double(total)
    }

    private func memoryFraction() -> Double? {
        guard fast.memoryTotal > 0 else { return nil }
        return Double(fast.memoryUsed) / Double(fast.memoryTotal)
    }

    private func tooltip() -> String {
        var lines: [String] = []
        if let cpu = fast.cpu { lines.append("Procesador \(Int(cpu.rounded()))%") }
        if fast.memoryTotal > 0 {
            lines.append("Memoria \(formatMemory(fast.memoryUsed)) de \(formatMemory(fast.memoryTotal))")
        }
        if let free = fast.diskFree { lines.append("Disco \(formatFile(free)) libres") }
        if let ssid = fast.ssid { lines.append("Wi-Fi \(ssid)") }
        if let ip = fast.ip { lines.append("IP \(ip)") }
        if let boot = fast.boot { lines.append(formatUptime(Date().timeIntervalSince(boot))) }
        return lines.joined(separator: "\n")
    }

    private func alert(_ title: String, _ body: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body.isEmpty ? "Sin detalle." : body
        alert.alertStyle = .warning
        alert.runModal()
    }

    private func openSettings(_ urls: [String]) {
        for raw in urls {
            guard let url = URL(string: raw), NSWorkspace.shared.open(url) else { continue }
            return
        }
    }
}

private func staticMenuImage() -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
    let image = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "Mac Stats")?.withSymbolConfiguration(config) ?? NSImage(size: NSSize(width: 18, height: 18))
    image.isTemplate = true
    image.size = NSSize(width: 18, height: 18)
    return image
}

private func menuBarImage(cpu: Double?, memory: Double?, disk: Double?, pressure: Int32, down: Double?, up: Double?) -> NSImage {
    let showCPU = Prefs.barShows(barCPU)
    let showMemory = Prefs.barShows(barMemory)
    let showDisk = Prefs.barShows(barDisk)
    let showNetwork = Prefs.barShows(barNetwork)
    if Prefs.staticIcon || (!showCPU && !showMemory && !showDisk && !showNetwork) {
        return staticMenuImage()
    }
    struct Meter {
        var title: String
        var fraction: Double
        var color: NSColor
    }
    var meters: [Meter] = []
    if showCPU { meters.append(Meter(title: "CPU", fraction: (cpu ?? 0) / 100, color: indicatorColor(cpu))) }
    if showMemory {
        let memoryColor = Prefs.usageColors ? indicatorColor((memory ?? 0) * 100) : (pressure < 0 ? NSColor(white: 0.8, alpha: 1) : pressureColor(pressure))
        meters.append(Meter(title: "MEM", fraction: memory ?? 0, color: memoryColor))
    }
    if showDisk { meters.append(Meter(title: "HD", fraction: disk ?? 0, color: indicatorColor((disk ?? 0) * 100))) }
    let meterWidth: CGFloat = meters.isEmpty ? 0 : 56
    let speedAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 8, weight: .medium),
        .foregroundColor: NSColor.white,
    ]
    let downLabel = "↓ \(speedText(down))" as NSString
    let upLabel = "↑ \(speedText(up))" as NSString
    let speedTextWidth = showNetwork ? ceil(max(downLabel.size(withAttributes: speedAttrs).width, upLabel.size(withAttributes: speedAttrs).width)) : 0
    let gap: CGFloat = meters.isEmpty || !showNetwork ? 0 : 4
    let size = NSSize(width: max(18, meterWidth + gap + speedTextWidth), height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 7, weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        let count = CGFloat(max(meters.count, 1))
        for (index, meter) in meters.enumerated() {
            let y = meters.count == 1 ? 7 : (16 - (CGFloat(index) + 0.5) * (16 / count))
            (meter.title as NSString).draw(at: NSPoint(x: 0, y: y - 2), withAttributes: labelAttrs)
            let track = NSRect(x: 22, y: y, width: 34, height: 4)
            NSColor(white: 1, alpha: 0.28).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            let width = CGFloat(min(1, max(0, meter.fraction))) * track.width
            if width > 1 {
                meter.color.setFill()
                NSBezierPath(roundedRect: NSRect(x: track.minX, y: y, width: width, height: 4), xRadius: 2, yRadius: 2).fill()
            }
        }
        if showNetwork {
            let x = meterWidth + gap
            downLabel.draw(at: NSPoint(x: x, y: 9), withAttributes: speedAttrs)
            upLabel.draw(at: NSPoint(x: x, y: 0), withAttributes: speedAttrs)
        }
        return true
    }
    image.isTemplate = false
    return image
}

private func speedText(_ bytesPerSec: Double?) -> String {
    guard let bytesPerSec else { return "—" }
    let parts = formatRate(bytesPerSec)
    return "\(parts.0) \(parts.1)"
}

private func dumpSnapshot() {
    _ = collectFast()
    Thread.sleep(forTimeInterval: 1)
    let fast = collectFast()
    let trash = collectTrash()
    if let cpu = fast.cpu { print("Procesador: \(Int(cpu.rounded()))%") }
    if fast.memoryTotal > 0 {
        print("Memoria: \(formatMemory(fast.memoryUsed)) de \(formatMemory(fast.memoryTotal)) · \(pressureName(fast.pressure))")
    }
    if let free = fast.diskFree, let total = fast.diskTotal {
        print("Disco: \(formatFile(free)) libres de \(formatFile(total))")
    }
    print("Wi-Fi: \(fast.ssid ?? (fast.wifiConnected ? "conectado" : "sin conexión"))")
    print("IP: \(fast.ip ?? "sin dirección")")
    if trash.readable {
        print(trash.items == 0 ? "Papelera: vacía" : "Papelera: \(formatFile(trash.bytes)) en \(trash.items) elementos")
    } else {
        print("Papelera: sin permiso")
    }
    if let boot = fast.boot { print("Encendido: \(formatUptime(Date().timeIntervalSince(boot)))") }
    print(thermalPresentation(fast.thermal).0)
    if let read = fast.diskRead, let write = fast.diskWrite {
        print("Disco IO: lectura \(formatRate(read).0) \(formatRate(read).1) · escritura \(formatRate(write).0) \(formatRate(write).1)")
    }
    for volume in fast.volumes {
        print("Volumen \(volume.name) (\(volume.kind)): \(formatFile(volume.free)) libres de \(formatFile(volume.total))")
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private let app = NSApplication.shared
private let delegate = AppDelegate()
private var lockFD: Int32 = -1

if CommandLine.arguments.contains("--unregister-login") {
    let service = SMAppService.mainApp
    if service.status != .notRegistered { try? service.unregister() }
    exit(0)
}

if CommandLine.arguments.contains("--dump") {
    dumpSnapshot()
    exit(0)
}

let lockPath = (NSTemporaryDirectory() as NSString).appendingPathComponent("xyz.jokerlight.mac-stats.lock")
lockFD = open(lockPath, O_CREAT | O_RDWR, 0o644)
if lockFD >= 0 && flock(lockFD, LOCK_EX | LOCK_NB) != 0 { exit(0) }

app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
