import Darwin
import Foundation
@testable import CPUMonitor

final class MockSystemInterface: SystemInterface {
    var mockPIDs: [pid_t] = []
    var mockTaskInfo: [pid_t: proc_taskinfo] = [:]
    var mockProcessPaths: [pid_t: String] = [:]
    var mockBSDInfo: [pid_t: proc_bsdinfo] = [:]
    var mockCPULoadInfo = host_cpu_load_info()
    var mockProcessorCount = 8
    var mockTimebaseInfo = mach_timebase_info_data_t(numer: 1, denom: 1)

    // Error simulation
    var listPIDsError: SystemError?
    var taskInfoErrors: [pid_t: SystemError] = [:]
    var hostCPULoadError: SystemError?

    var processorCount: Int {
        mockProcessorCount
    }

    func listAllPIDs() throws -> [pid_t] {
        if let error = listPIDsError {
            throw error
        }
        return mockPIDs
    }

    func getTaskInfo(for pid: pid_t) throws -> proc_taskinfo {
        if let error = taskInfoErrors[pid] {
            throw error
        }
        guard let info = mockTaskInfo[pid] else {
            throw SystemError.processNotFound
        }
        return info
    }

    func getProcessPath(for pid: pid_t) throws -> String {
        guard let path = mockProcessPaths[pid] else {
            throw SystemError.processNotFound
        }
        return path
    }

    func getBSDInfo(for pid: pid_t) throws -> proc_bsdinfo {
        guard let info = mockBSDInfo[pid] else {
            throw SystemError.processNotFound
        }
        return info
    }

    func getHostCPULoadInfo() throws -> host_cpu_load_info {
        if let error = hostCPULoadError {
            throw error
        }
        return mockCPULoadInfo
    }

    func getTimebaseInfo() -> mach_timebase_info_data_t {
        return mockTimebaseInfo
    }
}

// MARK: - Helpers for creating mock data

extension MockSystemInterface {
    /// Create a proc_taskinfo with specified user and system CPU times.
    static func makeTaskInfo(userTime: UInt64, systemTime: UInt64) -> proc_taskinfo {
        var info = proc_taskinfo()
        info.pti_total_user = userTime
        info.pti_total_system = systemTime
        return info
    }

    /// Create a proc_bsdinfo with a given process name.
    static func makeBSDInfo(name: String, ppid: pid_t = 1) -> proc_bsdinfo {
        var info = proc_bsdinfo()
        info.pbi_ppid = UInt32(ppid)
        // Copy the name into the pbi_comm tuple
        withUnsafeMutablePointer(to: &info.pbi_comm) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) { dest in
                name.withCString { src in
                    strncpy(dest, src, Int(MAXCOMLEN) - 1)
                }
            }
        }
        return info
    }

    /// Create a host_cpu_load_info with specified tick values.
    static func makeCPULoadInfo(
        user: UInt32,
        system: UInt32,
        idle: UInt32,
        nice: UInt32
    ) -> host_cpu_load_info {
        var info = host_cpu_load_info()
        info.cpu_ticks = (user, system, idle, nice)
        return info
    }
}
