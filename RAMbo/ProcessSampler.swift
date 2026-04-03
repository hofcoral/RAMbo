import Foundation
import Darwin

struct SystemSample {
    let cpuPercent: Double
    let memoryBytesUsed: UInt64
    let memoryBytesTotal: UInt64

    var memoryPercent: Double {
        guard memoryBytesTotal > 0 else { return 0 }
        return (Double(memoryBytesUsed) / Double(memoryBytesTotal)) * 100
    }

    var menuBarTitle: String {
        "CPU \(cpuPercent.roundedString)% RAM \(memoryPercent.roundedString)%"
    }

    var cpuPercentText: String {
        "\(cpuPercent.roundedString)%"
    }

    var memoryPercentText: String {
        "\(memoryPercent.roundedString)%"
    }

    var memorySummary: String {
        "\(memoryBytesUsed.byteCountString) of \(memoryBytesTotal.byteCountString)"
    }
}

struct ProcessSample {
    let cpuPercent: Double
    let memoryBytes: UInt64
}

enum ProcessSampler {
    typealias ProcessTiming = (user: timeval, system: timeval, uptime: TimeInterval)
    private static let logicalCPUCount = max(ProcessInfo.processInfo.activeProcessorCount, 1)

    static func sample(pid: pid_t, since last: ProcessTiming?) -> (ProcessSample, ProcessTiming)? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { pointer -> Int32 in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { reboundPointer in
                proc_pid_rusage(pid, RUSAGE_INFO_V2, reboundPointer)
            }
        }

        guard result == 0 else { return nil }

        let user = timeval(
            tv_sec: Int(info.ri_user_time / 1_000_000),
            tv_usec: Int32(info.ri_user_time % 1_000_000)
        )
        let system = timeval(
            tv_sec: Int(info.ri_system_time / 1_000_000),
            tv_usec: Int32(info.ri_system_time % 1_000_000)
        )
        let uptime = ProcessInfo.processInfo.systemUptime

        var cpuPercent = 0.0
        if let last {
            let elapsedCPU = timeIntervalBetween(user, last.user) + timeIntervalBetween(system, last.system)
            let elapsedWall = max(uptime - last.uptime, 0.001)
            let perCorePercent = (elapsedCPU / elapsedWall) * 100.0
            cpuPercent = min(100.0, max(0.0, perCorePercent / Double(logicalCPUCount)))
        }

        return (
            ProcessSample(cpuPercent: cpuPercent, memoryBytes: info.ri_resident_size),
            (user, system, uptime)
        )
    }

    static func sampleSystem(since lastCPUTicks: [UInt32]?) -> (SystemSample, [UInt32])? {
        guard
            let (cpuPercent, cpuTicks) = sampleCPU(since: lastCPUTicks),
            let memory = sampleMemory()
        else {
            return nil
        }

        return (
            SystemSample(
                cpuPercent: cpuPercent,
                memoryBytesUsed: memory.usedBytes,
                memoryBytesTotal: memory.totalBytes
            ),
            cpuTicks
        )
    }

    private static func timeIntervalBetween(_ current: timeval, _ previous: timeval) -> Double {
        let seconds = Double(current.tv_sec - previous.tv_sec)
        let microseconds = Double(current.tv_usec - previous.tv_usec) / 1_000_000.0
        return seconds + microseconds
    }

    private static func sampleCPU(since lastTicks: [UInt32]?) -> (Double, [UInt32])? {
        var cpuInfoPointer: processor_info_array_t?
        var cpuInfoCount: mach_msg_type_number_t = 0
        var cpuCount: natural_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfoPointer,
            &cpuInfoCount
        )

        guard result == KERN_SUCCESS, let cpuInfoPointer else {
            return nil
        }

        defer {
            let size = vm_size_t(cpuInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: cpuInfoPointer), size)
        }

        let ticks = Array(UnsafeBufferPointer(start: cpuInfoPointer, count: Int(cpuInfoCount))).map(UInt32.init)

        guard let lastTicks, lastTicks.count == ticks.count else {
            return (0, ticks)
        }

        var totalDelta: UInt64 = 0
        var idleDelta: UInt64 = 0

        for index in stride(from: 0, to: ticks.count, by: Int(CPU_STATE_MAX)) {
            let user = UInt64(ticks[index + Int(CPU_STATE_USER)] - lastTicks[index + Int(CPU_STATE_USER)])
            let system = UInt64(ticks[index + Int(CPU_STATE_SYSTEM)] - lastTicks[index + Int(CPU_STATE_SYSTEM)])
            let nice = UInt64(ticks[index + Int(CPU_STATE_NICE)] - lastTicks[index + Int(CPU_STATE_NICE)])
            let idle = UInt64(ticks[index + Int(CPU_STATE_IDLE)] - lastTicks[index + Int(CPU_STATE_IDLE)])

            totalDelta += user + system + nice + idle
            idleDelta += idle
        }

        guard totalDelta > 0 else {
            return (0, ticks)
        }

        let activeDelta = totalDelta - idleDelta
        return ((Double(activeDelta) / Double(totalDelta)) * 100.0, ticks)
    }

    private static func sampleMemory() -> (usedBytes: UInt64, totalBytes: UInt64)? {
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else {
            return nil
        }

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return nil
        }

        let usedPages = UInt64(stats.active_count + stats.wire_count + stats.compressor_page_count)
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        let usedBytes = min(totalBytes, UInt64(pageSize) * usedPages)
        return (usedBytes, totalBytes)
    }
}

private extension Double {
    var roundedString: String {
        String(format: "%.0f", self)
    }
}

private extension UInt64 {
    var byteCountString: String {
        ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .memory)
    }
}
