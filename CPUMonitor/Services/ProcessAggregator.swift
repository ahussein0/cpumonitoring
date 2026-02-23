import AppKit
import Foundation

final class ProcessAggregator {
    private let iconCache = NSCache<NSString, NSImage>()
    private var bundleIDCache: [String: String?] = [:]

    /// Groups processes by application and aggregates their CPU usage.
    ///
    /// Processes are grouped by bundle identifier (if available), then by app name
    /// extracted from the executable path, then by process name as a fallback.
    func aggregate(processes: [AppProcessInfo]) -> [AggregatedAppInfo] {
        guard !processes.isEmpty else { return [] }

        var grouped: [String: [AppProcessInfo]] = [:]

        for process in processes {
            let identifier = appIdentifier(for: process)
            grouped[identifier, default: []].append(process)
        }

        return grouped.compactMap { identifier, groupedProcesses in
            createAggregatedInfo(identifier: identifier, processes: groupedProcesses)
        }
    }

    /// Clears all caches. Useful when the app has been running for a long time.
    func clearCaches() {
        iconCache.removeAllObjects()
        bundleIDCache.removeAll()
    }

    // MARK: - Private

    private func appIdentifier(for process: AppProcessInfo) -> String {
        // Priority 1: cached or computed bundle identifier
        if let bundleID = resolvedBundleID(for: process.executablePath), !bundleID.isEmpty {
            return bundleID
        }

        // Priority 2: app name from .app bundle path
        if let appName = extractAppName(from: process.executablePath) {
            return appName
        }

        // Priority 3: process name
        return process.name
    }

    private func resolvedBundleID(for path: String) -> String? {
        guard !path.isEmpty, path.contains(".app") else { return nil }

        // Check cache first
        if let cached = bundleIDCache[path] {
            return cached
        }

        // Extract the .app bundle path and query Bundle
        let bundleID = extractAppBundlePath(from: path)
            .flatMap { Bundle(path: $0)?.bundleIdentifier }

        bundleIDCache[path] = bundleID
        return bundleID
    }

    private func extractAppBundlePath(from path: String) -> String? {
        // Find the .app component and construct the bundle path
        // e.g., "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        //     → "/Applications/Google Chrome.app"
        guard let range = path.range(of: ".app") else { return nil }
        let endIndex = range.upperBound
        return String(path[path.startIndex..<endIndex])
    }

    /// Extracts a human-readable app name from the executable path.
    ///
    /// Examples:
    /// - "/Applications/Safari.app/Contents/MacOS/Safari" → "Safari"
    /// - "/Applications/Google Chrome.app/Contents/Frameworks/Helper" → "Google Chrome"
    static func extractAppName(from path: String) -> String? {
        guard let range = path.range(of: ".app") else { return nil }
        let appBundlePath = String(path[path.startIndex..<range.upperBound])
        let lastComponent = (appBundlePath as NSString).lastPathComponent
        return lastComponent.replacingOccurrences(of: ".app", with: "")
    }

    // Instance method that delegates to the static one for internal use
    private func extractAppName(from path: String) -> String? {
        Self.extractAppName(from: path)
    }

    private func createAggregatedInfo(
        identifier: String,
        processes: [AppProcessInfo]
    ) -> AggregatedAppInfo? {
        guard !processes.isEmpty else { return nil }

        let totalCPU = processes.reduce(0.0) { $0 + $1.cpuPercentage }

        // Pick the "main" process: prefer one whose name matches the identifier,
        // otherwise pick the one with the lowest PID (typically the parent).
        let mainProcess = processes.min { a, b in
            let aMatches = a.name == identifier
            let bMatches = b.name == identifier
            if aMatches && !bMatches { return true }
            if !aMatches && bMatches { return false }
            return a.pid < b.pid
        } ?? processes[0]

        let displayName = Self.extractAppName(from: mainProcess.executablePath)
            ?? mainProcess.name

        let icon = loadIcon(for: mainProcess.executablePath)

        return AggregatedAppInfo(
            id: identifier,
            displayName: displayName,
            cpuPercentage: totalCPU,
            processCount: processes.count,
            icon: icon,
            mainProcessPath: mainProcess.executablePath,
            pids: processes.map { $0.pid }
        )
    }

    private func loadIcon(for path: String) -> NSImage? {
        guard !path.isEmpty else { return nil }

        let cacheKey = path as NSString

        // Check NSCache first
        if let cached = iconCache.object(forKey: cacheKey) {
            return cached
        }

        // Try loading from the executable path (works for .app bundles)
        let icon = NSWorkspace.shared.icon(forFile: path)

        // NSWorkspace.icon(forFile:) always returns an image (generic icon as fallback),
        // so we always cache the result.
        iconCache.setObject(icon, forKey: cacheKey)
        return icon
    }
}
