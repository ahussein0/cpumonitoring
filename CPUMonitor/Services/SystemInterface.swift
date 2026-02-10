import Darwin
import Foundation

enum SystemError: Error, Equatable {
    case processNotFound
    case permissionDenied
    case bufferError
    case unknownError(Int32)
}

protocol SystemInterface {
    func listAllPIDs() throws -> [pid_t]
    func getTaskInfo(for pid: pid_t) throws -> proc_taskinfo
    func getProcessPath(for pid: pid_t) throws -> String
    func getBSDInfo(for pid: pid_t) throws -> proc_bsdinfo
    func getHostCPULoadInfo() throws -> host_cpu_load_info
    func getTimebaseInfo() -> mach_timebase_info_data_t
    var processorCount: Int { get }
}

final class RealSystemInterface: SystemInterface {
    var processorCount: Int {
        Foundation.ProcessInfo.processInfo.processorCount
    }

    func listAllPIDs() throws -> [pid_t] {
        // First call: get buffer size needed
        let bufferSize = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bufferSize > 0 else {
            throw SystemError.bufferError
        }

        let pidCount = Int(bufferSize) / MemoryLayout<pid_t>.size
        var pids = [pid_t](repeating: 0, count: pidCount)

        let actualSize = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, bufferSize)
        guard actualSize > 0 else {
            throw SystemError.unknownError(errno)
        }

        let actualCount = Int(actualSize) / MemoryLayout<pid_t>.size
        return Array(pids.prefix(actualCount)).filter { $0 > 0 }
    }

    func getTaskInfo(for pid: pid_t) throws -> proc_taskinfo {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        let result = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size)

        guard result == size else {
            switch errno {
            case ESRCH:
                throw SystemError.processNotFound
            case EPERM:
                throw SystemError.permissionDenied
            default:
                throw SystemError.unknownError(errno)
            }
        }

        return info
    }

    func getProcessPath(for pid: pid_t) throws -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let result = proc_pidpath(pid, &buffer, UInt32(MAXPATHLEN))

        guard result > 0 else {
            throw SystemError.processNotFound
        }

        return String(cString: buffer)
    }

    func getBSDInfo(for pid: pid_t) throws -> proc_bsdinfo {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        let result = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size)

        guard result == size else {
            switch errno {
            case ESRCH:
                throw SystemError.processNotFound
            case EPERM:
                throw SystemError.permissionDenied
            default:
                throw SystemError.unknownError(errno)
            }
        }

        return info
    }

    func getHostCPULoadInfo() throws -> host_cpu_load_info {
        var size = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        )
        var loadInfo = host_cpu_load_info()

        let result = withUnsafeMutablePointer(to: &loadInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &size)
            }
        }

        guard result == KERN_SUCCESS else {
            throw SystemError.unknownError(result)
        }

        return loadInfo
    }

    func getTimebaseInfo() -> mach_timebase_info_data_t {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }
}
