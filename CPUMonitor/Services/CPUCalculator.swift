import Darwin
import Foundation

final class CPUCalculator {
    private let cpuCount: Int
    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64

    init(cpuCount: Int, timebaseInfo: mach_timebase_info_data_t) {
        self.cpuCount = cpuCount
        self.timebaseNumer = UInt64(timebaseInfo.numer)
        self.timebaseDenom = UInt64(timebaseInfo.denom)
    }

    /// Calculate CPU percentage for a single process between two samples.
    ///
    /// Returns a value from 0 to (cpuCount * 100). For example, on an 8-core machine,
    /// a process using all cores at 100% would return 800.
    func calculateCPUPercentage(previous: CPUSample, current: CPUSample) -> Double {
        guard current.pid == previous.pid else { return 0 }

        let timeDelta = current.timestamp - previous.timestamp
        guard timeDelta > 0 else { return 0 }

        // Detect counter wrap-around or PID reuse (process restarted)
        guard current.userTime >= previous.userTime,
              current.systemTime >= previous.systemTime else {
            return 0
        }

        let userDelta = current.userTime - previous.userTime
        let systemDelta = current.systemTime - previous.systemTime
        let totalMachTicks = userDelta + systemDelta

        // Convert Mach absolute time to nanoseconds: ticks * numer / denom
        let totalNanoseconds = Double(totalMachTicks) * Double(timebaseNumer) / Double(timebaseDenom)

        // timeDelta is in seconds, convert to nanoseconds for comparison
        let elapsedNanoseconds = timeDelta * 1_000_000_000.0

        let percentage = (totalNanoseconds / elapsedNanoseconds) * 100.0

        // Cap at theoretical maximum
        let maxPercentage = Double(cpuCount) * 100.0
        return min(max(percentage, 0), maxPercentage)
    }

    /// Calculate system-wide CPU usage from two consecutive host_cpu_load_info snapshots.
    ///
    /// Returns a value from 0 to 100 representing overall system CPU utilization.
    func calculateSystemCPU(
        previous: host_cpu_load_info,
        current: host_cpu_load_info
    ) -> Double {
        let prevTicks = cpuTicks(from: previous)
        let curTicks = cpuTicks(from: current)

        let userDelta = curTicks.user &- prevTicks.user
        let systemDelta = curTicks.system &- prevTicks.system
        let idleDelta = curTicks.idle &- prevTicks.idle
        let niceDelta = curTicks.nice &- prevTicks.nice

        let totalDelta = userDelta + systemDelta + idleDelta + niceDelta
        guard totalDelta > 0 else { return 0 }

        let activeDelta = userDelta + systemDelta + niceDelta
        return (Double(activeDelta) / Double(totalDelta)) * 100.0
    }

    private func cpuTicks(
        from info: host_cpu_load_info
    ) -> (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        // cpu_ticks is a tuple: (CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE)
        return (info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3)
    }
}
