import Foundation
import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class ProcessStore: ObservableObject {
    private static let refreshInterval: TimeInterval = 5.0
    private static let bootstrapRefreshDelay: TimeInterval = 0.35

    @Published private(set) var processes: [AppProcess] = []
    @Published private(set) var systemSample = SystemSample(
        cpuPercent: 0,
        memoryBytesUsed: 0,
        memoryBytesTotal: ProcessInfo.processInfo.physicalMemory
    )
    @Published private(set) var lastUpdated: Date = .now

    private var timer: AnyCancellable?
    private var bootstrapTask: Task<Void, Never>?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lastTimes: [pid_t: ProcessSampler.ProcessTiming] = [:]
    private var lastCPUTicks: [UInt32]?

    var totalCPUPercent: Double {
        processes.reduce(0) { $0 + $1.cpuPercent }
    }

    var totalMemoryBytes: UInt64 {
        processes.reduce(0) { $0 + $1.memoryBytes }
    }

    var totalMemoryFormatted: String {
        totalMemoryBytes.byteCountString
    }

    init() {
        observeWorkspace()
        refresh()
        bootstrapInitialSample()
        timer = Timer.publish(every: Self.refreshInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refresh()
            }
    }

    deinit {
        bootstrapTask?.cancel()
        timer?.cancel()
        for observer in workspaceObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refreshNow() {
        refresh()
    }

    func terminate(_ process: AppProcess) {
        processes.removeAll { $0.id == process.id }
        lastTimes.removeValue(forKey: process.id)

        guard let app = NSRunningApplication(processIdentifier: process.id) else { return }
        if !app.terminate() {
            _ = app.forceTerminate()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.refresh()
        }
    }

    private func refresh() {
        if let (sample, cpuTicks) = ProcessSampler.sampleSystem(since: lastCPUTicks) {
            systemSample = sample
            lastCPUTicks = cpuTicks
        }

        let currentApp = NSRunningApplication.current
        let runningApps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular &&
            app != currentApp &&
            app.isFinishedLaunching &&
            app.processIdentifier != 0
        }

        var refreshedProcesses: [AppProcess] = []
        var refreshedTimes: [pid_t: ProcessSampler.ProcessTiming] = [:]

        for app in runningApps {
            let pid = app.processIdentifier
            let last = lastTimes[pid]

            guard let (sample, times) = ProcessSampler.sample(pid: pid, since: last) else {
                continue
            }

            refreshedTimes[pid] = times
            refreshedProcesses.append(
                AppProcess(
                    id: pid,
                    name: app.localizedName ?? app.bundleIdentifier ?? "PID \(pid)",
                    icon: app.icon ?? NSWorkspace.shared.icon(for: .application),
                    cpuPercent: sample.cpuPercent,
                    memoryBytes: sample.memoryBytes
                )
            )
        }

        refreshedProcesses.sort { lhs, rhs in
            if lhs.memoryBytes == rhs.memoryBytes {
                return lhs.cpuPercent > rhs.cpuPercent
            }
            return lhs.memoryBytes > rhs.memoryBytes
        }

        lastTimes = refreshedTimes
        processes = refreshedProcesses
        lastUpdated = Date()
    }

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ]

        workspaceObservers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        }
    }

    private func bootstrapInitialSample() {
        bootstrapTask?.cancel()
        bootstrapTask = Task { @MainActor [weak self] in
            let delay = UInt64(Self.bootstrapRefreshDelay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}

extension ProcessStore {
    static let preview: ProcessStore = {
        let store = ProcessStore()
        store.systemSample = SystemSample(
            cpuPercent: 34,
            memoryBytesUsed: 11_500_000_000,
            memoryBytesTotal: 18_000_000_000
        )
        store.processes = [
            AppProcess(id: 1, name: "Xcode", icon: previewIcon, cpuPercent: 75.3, memoryBytes: 2_345_000_000),
            AppProcess(id: 2, name: "Safari", icon: previewIcon, cpuPercent: 12.4, memoryBytes: 1_234_000_000),
            AppProcess(id: 3, name: "Terminal", icon: previewIcon, cpuPercent: 3.1, memoryBytes: 345_000_000),
        ]
        return store
    }()

    private static let previewIcon = NSWorkspace.shared.icon(for: UTType.application)
}

private extension UInt64 {
    var byteCountString: String {
        ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .memory)
    }
}
