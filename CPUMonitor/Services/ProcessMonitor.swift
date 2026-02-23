import AppKit
import Darwin
import Foundation
import Observation

@Observable
final class ProcessMonitor {
    // MARK: - Published State

    private(set) var aggregatedApps: [AggregatedAppInfo] = []
    private(set) var systemCPUPercentage: Double = 0.0
    private(set) var isMonitoring: Bool = false
    private(set) var isProcessMonitoring: Bool = false
    private(set) var lastUpdateTime: Date = Date()
    private(set) var errorMessage: String?

    var settings: MonitorSettings = MonitorSettings()

    // MARK: - Dependencies

    private let systemInterface: SystemInterface
    private let calculator: CPUCalculator
    private let aggregator: ProcessAggregator

    // MARK: - Internal State

    private var previousSamples: [pid_t: CPUSample] = [:]
    private var previousSystemLoad: host_cpu_load_info?
    private var processDetailCache: [pid_t: CachedProcessDetail] = [:]

    private var systemTimer: DispatchSourceTimer?
    private var processTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "com.cpumonitor.processing", qos: .userInitiated)

    // MARK: - Init

    init(systemInterface: SystemInterface? = nil) {
        let interface = systemInterface ?? RealSystemInterface()
        self.systemInterface = interface
        self.calculator = CPUCalculator(
            cpuCount: interface.processorCount,
            timebaseInfo: interface.getTimebaseInfo()
        )
        self.aggregator = ProcessAggregator()
    }

    // MARK: - Public API

    /// Start polling system-wide CPU. Runs continuously for the menu bar label.
    func startSystemMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        errorMessage = nil

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(
            deadline: .now(),
            repeating: settings.refreshInterval
        )
        timer.setEventHandler { [weak self] in
            self?.collectSystemSample()
        }
        timer.resume()
        systemTimer = timer
    }

    /// Start polling per-process CPU. Called when the popover opens.
    func startProcessMonitoring() {
        guard !isProcessMonitoring else { return }
        isProcessMonitoring = true

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(
            deadline: .now(),
            repeating: settings.refreshInterval
        )
        timer.setEventHandler { [weak self] in
            self?.collectProcessSample()
        }
        timer.resume()
        processTimer = timer
    }

    /// Stop polling per-process CPU. Called when the popover closes.
    func stopProcessMonitoring() {
        processTimer?.cancel()
        processTimer = nil
        isProcessMonitoring = false
    }

    /// Stop all monitoring.
    func stopAllMonitoring() {
        systemTimer?.cancel()
        systemTimer = nil
        processTimer?.cancel()
        processTimer = nil
        isMonitoring = false
        isProcessMonitoring = false
    }

    /// Update the refresh interval and restart active timers.
    func updateRefreshInterval(_ interval: TimeInterval) {
        settings.refreshInterval = interval

        let wasMonitoring = isMonitoring
        let wasProcessMonitoring = isProcessMonitoring

        stopAllMonitoring()

        if wasMonitoring {
            startSystemMonitoring()
        }
        if wasProcessMonitoring {
            startProcessMonitoring()
        }
    }

    /// Terminate all processes associated with an aggregated app entry.
    /// Uses NSRunningApplication for graceful quit when possible, falls back to SIGTERM.
    func terminateApp(_ appId: String) {
        guard let app = aggregatedApps.first(where: { $0.id == appId }) else { return }

        // Try graceful termination via NSRunningApplication first
        let runningApps = NSWorkspace.shared.runningApplications
        var terminatedPIDs = Set<pid_t>()

        for runningApp in runningApps {
            if app.pids.contains(runningApp.processIdentifier) {
                runningApp.terminate()
                terminatedPIDs.insert(runningApp.processIdentifier)
            }
        }

        // Fall back to kill(SIGTERM) for any PIDs not covered by NSRunningApplication
        for pid in app.pids where !terminatedPIDs.contains(pid) {
            kill(pid, SIGTERM)
        }

        // Immediately remove from UI for responsiveness
        aggregatedApps.removeAll { $0.id == appId }

        // Clean up caches for terminated PIDs
        for pid in app.pids {
            previousSamples.removeValue(forKey: pid)
            processDetailCache.removeValue(forKey: pid)
        }
    }

    // MARK: - System CPU Sampling

    private func collectSystemSample() {
        do {
            let currentLoad = try systemInterface.getHostCPULoadInfo()

            if let previousLoad = previousSystemLoad {
                let sysCPU = calculator.calculateSystemCPU(
                    previous: previousLoad,
                    current: currentLoad
                )
                DispatchQueue.main.async { [weak self] in
                    self?.systemCPUPercentage = sysCPU
                    self?.errorMessage = nil
                }
            }

            previousSystemLoad = currentLoad
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.errorMessage = "Failed to read system CPU: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Per-Process Sampling (Two-Pass)

    private func collectProcessSample() {
        let timestamp = Date().timeIntervalSince1970

        // Get all PIDs
        let pids: [pid_t]
        do {
            pids = try systemInterface.listAllPIDs()
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.errorMessage = "Failed to list processes: \(error.localizedDescription)"
            }
            return
        }

        // === Pass 1: Collect task info for all PIDs, compute CPU deltas ===
        var currentSamples: [pid_t: CPUSample] = [:]
        var aboveThreshold: [(pid: pid_t, cpuPercentage: Double)] = []

        for pid in pids {
            guard let taskInfo = try? systemInterface.getTaskInfo(for: pid) else {
                continue
            }

            let sample = CPUSample(
                timestamp: timestamp,
                userTime: taskInfo.pti_total_user,
                systemTime: taskInfo.pti_total_system,
                pid: pid
            )
            currentSamples[pid] = sample

            // Calculate CPU if we have a previous sample
            if let previousSample = previousSamples[pid] {
                let cpuPercent = calculator.calculateCPUPercentage(
                    previous: previousSample,
                    current: sample
                )

                if cpuPercent >= settings.minimumCPUThreshold {
                    aboveThreshold.append((pid: pid, cpuPercentage: cpuPercent))
                }
            }
        }

        previousSamples = currentSamples

        // === Pass 2: Fetch details only for above-threshold processes ===
        var processInfos: [AppProcessInfo] = []

        for entry in aboveThreshold {
            let detail = cachedDetail(for: entry.pid)

            let info = AppProcessInfo(
                id: entry.pid,
                pid: entry.pid,
                name: detail.name,
                executablePath: detail.path,
                cpuPercentage: entry.cpuPercentage,
                bundleIdentifier: detail.bundleIdentifier
            )
            processInfos.append(info)
        }

        // Aggregate, sort, and take top N
        let aggregated = aggregator.aggregate(processes: processInfos)
        let sorted = aggregated.sorted { $0.cpuPercentage > $1.cpuPercentage }
        let topN = Array(sorted.prefix(settings.topProcessCount))

        DispatchQueue.main.async { [weak self] in
            self?.aggregatedApps = topN
            self?.lastUpdateTime = Date()
            self?.errorMessage = nil
        }

        // Prune detail cache: remove PIDs that no longer exist
        pruneDetailCache(activePIDs: Set(pids))
    }

    // MARK: - Process Detail Caching

    private func cachedDetail(for pid: pid_t) -> CachedProcessDetail {
        if let cached = processDetailCache[pid] {
            return cached
        }

        let path = (try? systemInterface.getProcessPath(for: pid)) ?? ""
        let name: String

        if let bsdInfo = try? systemInterface.getBSDInfo(for: pid) {
            // pbi_comm is a tuple of CChars — convert via withUnsafePointer
            name = withUnsafePointer(to: bsdInfo.pbi_comm) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) { cStr in
                    String(cString: cStr)
                }
            }
        } else {
            // Fallback: extract name from path
            name = (path as NSString).lastPathComponent
        }

        let bundleIdentifier: String?
        if path.contains(".app") {
            let appBundlePath = extractAppBundlePath(from: path)
            bundleIdentifier = appBundlePath.flatMap { Bundle(path: $0)?.bundleIdentifier }
        } else {
            bundleIdentifier = nil
        }

        let detail = CachedProcessDetail(
            name: name.isEmpty ? "Unknown" : name,
            path: path,
            bundleIdentifier: bundleIdentifier
        )
        processDetailCache[pid] = detail
        return detail
    }

    private func extractAppBundlePath(from path: String) -> String? {
        guard let range = path.range(of: ".app") else { return nil }
        return String(path[path.startIndex..<range.upperBound])
    }

    private func pruneDetailCache(activePIDs: Set<pid_t>) {
        let staleKeys = processDetailCache.keys.filter { !activePIDs.contains($0) }
        for key in staleKeys {
            processDetailCache.removeValue(forKey: key)
        }
    }
}

// MARK: - Supporting Types

private struct CachedProcessDetail {
    let name: String
    let path: String
    let bundleIdentifier: String?
}
