import Foundation
import IOKit.ps

/// Leituras do sistema através de APIs públicas; não precisa de permissões.
final class Monitor: ObservableObject {
    @Published var cpu = 0.0          // 0...1
    @Published var memory = 0.0       // 0...1
    @Published var memoryText = ""
    @Published var disk = 0.0         // fração ocupada
    @Published var diskText = ""
    @Published var down = 0.0         // bytes por segundo
    @Published var up = 0.0
    @Published var battery: Int?
    @Published var charging = false

    private var lastTicks: (busy: Double, total: Double)?
    private var lastNet: (date: Date, inBytes: [String: UInt32], outBytes: [String: UInt32])?

    func read() {
        readCPU()
        readMemory()
        readDisk()
        readNetwork()
        readBattery()
    }

    private func readCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return }
        let t = info.cpu_ticks   // utilizador, sistema, parado, nice
        let busy = Double(t.0) + Double(t.1) + Double(t.3), total = busy + Double(t.2)
        if let last = lastTicks, total > last.total { cpu = min(1, max(0, (busy - last.busy) / (total - last.total))) }
        lastTicks = (busy, total)
    }

    private func readMemory() {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return }
        let pages = Double(info.internal_page_count) - Double(info.purgeable_count) + Double(info.wire_count) + Double(info.compressor_page_count)
        let used = pages * Double(sysconf(_SC_PAGESIZE)), total = Double(ProcessInfo.processInfo.physicalMemory)
        memory = min(1, max(0, used / total))
        memoryText = String(format: "%.1f de %.0f GB", used / 1_073_741_824, total / 1_073_741_824)
    }

    private func readDisk() {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage, total > 0 else { return }
        disk = 1 - Double(free) / Double(total)
        diskText = String(format: "%.0f GB livres", Double(free) / 1_000_000_000)
    }

    /// Soma apenas as interfaces físicas (en*), para não contar duas vezes o tráfego de VPN.
    private func readNetwork() {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return }
        defer { freeifaddrs(list) }
        var inBytes: [String: UInt32] = [:], outBytes: [String: UInt32] = [:]
        var next = list
        while let entry = next {
            let i = entry.pointee
            next = i.ifa_next
            guard let address = i.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK), let data = i.ifa_data else { continue }
            let name = String(cString: i.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            inBytes[name] = stats.ifi_ibytes
            outBytes[name] = stats.ifi_obytes
        }
        let now = Date()
        if let last = lastNet {
            let seconds = now.timeIntervalSince(last.date)
            // Os contadores são de 32 bits e dão a volta: a subtração com &- trata disso.
            func rate(_ new: [String: UInt32], _ old: [String: UInt32]) -> Double {
                new.reduce(0.0) { sum, pair in sum + (old[pair.key].map { Double(pair.value &- $0) } ?? 0) } / max(seconds, 0.1)
            }
            down = rate(inBytes, last.inBytes)
            up = rate(outBytes, last.outBytes)
        }
        lastNet = (now, inBytes, outBytes)
    }

    private func readBattery() {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let level = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            battery = level
            charging = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return
        }
        battery = nil
    }
}

func speed(_ bytes: Double) -> String {
    bytes >= 1_000_000 ? String(format: "%.1f MB/s", bytes / 1_000_000) : String(format: "%.0f KB/s", bytes / 1000)
}
