import Darwin
import XCTest
@testable import CPUMonitor

final class CPUCalculatorTests: XCTestCase {

    // MARK: - Per-Process CPU Tests (1:1 timebase, Intel-like)

    func testCalculateCPUPercentage_normalCase() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 1_000_000_000,
            systemTime: 500_000_000,
            pid: 123
        )

        let current = CPUSample(
            timestamp: 1002.0,
            userTime: 2_500_000_000,
            systemTime: 1_000_000_000,
            pid: 123
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )

        // Delta: user +1.5B ns, system +0.5B ns = 2B ns total
        // Elapsed: 2 seconds = 2B ns
        // Percentage: 2B / 2B * 100 = 100%
        XCTAssertEqual(percentage, 100.0, accuracy: 0.1)
    }

    func testCalculateCPUPercentage_partialUsage() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 0,
            systemTime: 0,
            pid: 42
        )

        let current = CPUSample(
            timestamp: 1001.0,
            userTime: 250_000_000,
            systemTime: 250_000_000,
            pid: 42
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )

        // 500M ns CPU in 1B ns elapsed = 50%
        XCTAssertEqual(percentage, 50.0, accuracy: 0.1)
    }

    func testCalculateCPUPercentage_zeroTimeDelta() {
        let calculator = makeCalculator(numer: 1, denom: 1)
        let sample = CPUSample(
            timestamp: 1000.0,
            userTime: 1000,
            systemTime: 500,
            pid: 123
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: sample,
            current: sample
        )
        XCTAssertEqual(percentage, 0.0)
    }

    func testCalculateCPUPercentage_counterWrapAround() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 1000,
            systemTime: 500,
            pid: 123
        )
        let current = CPUSample(
            timestamp: 1002.0,
            userTime: 500,     // decreased — process restarted with same PID
            systemTime: 200,
            pid: 123
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )
        XCTAssertEqual(percentage, 0.0)
    }

    func testCalculateCPUPercentage_mismatchedPIDs() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 1000,
            systemTime: 500,
            pid: 123
        )
        let current = CPUSample(
            timestamp: 1002.0,
            userTime: 2000,
            systemTime: 1000,
            pid: 456
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )
        XCTAssertEqual(percentage, 0.0)
    }

    func testCalculateCPUPercentage_capsAtMaxCores() {
        let calculator = makeCalculator(numer: 1, denom: 1, cpuCount: 4)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 0,
            systemTime: 0,
            pid: 123
        )

        // Impossible scenario: more CPU time than wall time * cores
        let current = CPUSample(
            timestamp: 1001.0,
            userTime: 10_000_000_000,
            systemTime: 0,
            pid: 123
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )

        // Should cap at 400% (4 cores * 100%)
        XCTAssertEqual(percentage, 400.0, accuracy: 0.1)
    }

    // MARK: - Mach Timebase Conversion Tests

    func testCalculateCPUPercentage_appleSliliconTimebase() {
        // Apple Silicon typically has numer=125, denom=3
        // Meaning: 1 Mach tick = 125/3 ≈ 41.67 nanoseconds
        let calculator = makeCalculator(numer: 125, denom: 3)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 0,
            systemTime: 0,
            pid: 99
        )

        // 24_000_000 ticks * (125/3) = 1_000_000_000 ns = 1 second of CPU time
        let current = CPUSample(
            timestamp: 1001.0,
            userTime: 24_000_000,
            systemTime: 0,
            pid: 99
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )

        // 1 second CPU in 1 second elapsed = 100%
        XCTAssertEqual(percentage, 100.0, accuracy: 0.5)
    }

    func testCalculateCPUPercentage_intelTimebase() {
        // Intel Macs have numer=1, denom=1 (ticks are nanoseconds)
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = CPUSample(
            timestamp: 1000.0,
            userTime: 0,
            systemTime: 0,
            pid: 99
        )

        let current = CPUSample(
            timestamp: 1001.0,
            userTime: 500_000_000,
            systemTime: 0,
            pid: 99
        )

        let percentage = calculator.calculateCPUPercentage(
            previous: previous,
            current: current
        )

        // 0.5 seconds CPU in 1 second = 50%
        XCTAssertEqual(percentage, 50.0, accuracy: 0.1)
    }

    // MARK: - System CPU Tests

    func testCalculateSystemCPU_normalCase() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = MockSystemInterface.makeCPULoadInfo(
            user: 1000, system: 500, idle: 3500, nice: 0
        )
        let current = MockSystemInterface.makeCPULoadInfo(
            user: 1500, system: 700, idle: 3800, nice: 0
        )

        let percentage = calculator.calculateSystemCPU(
            previous: previous,
            current: current
        )

        // Active: (500 + 200 + 0) = 700
        // Total: (500 + 200 + 300 + 0) = 1000
        // Percentage: 70%
        XCTAssertEqual(percentage, 70.0, accuracy: 0.1)
    }

    func testCalculateSystemCPU_zeroDelta() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let info = MockSystemInterface.makeCPULoadInfo(
            user: 1000, system: 500, idle: 3500, nice: 0
        )

        let percentage = calculator.calculateSystemCPU(
            previous: info,
            current: info
        )
        XCTAssertEqual(percentage, 0.0)
    }

    func testCalculateSystemCPU_allIdle() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = MockSystemInterface.makeCPULoadInfo(
            user: 0, system: 0, idle: 1000, nice: 0
        )
        let current = MockSystemInterface.makeCPULoadInfo(
            user: 0, system: 0, idle: 2000, nice: 0
        )

        let percentage = calculator.calculateSystemCPU(
            previous: previous,
            current: current
        )
        XCTAssertEqual(percentage, 0.0)
    }

    func testCalculateSystemCPU_fullyLoaded() {
        let calculator = makeCalculator(numer: 1, denom: 1)

        let previous = MockSystemInterface.makeCPULoadInfo(
            user: 0, system: 0, idle: 1000, nice: 0
        )
        let current = MockSystemInterface.makeCPULoadInfo(
            user: 500, system: 500, idle: 1000, nice: 0
        )

        let percentage = calculator.calculateSystemCPU(
            previous: previous,
            current: current
        )
        XCTAssertEqual(percentage, 100.0, accuracy: 0.1)
    }

    // MARK: - Helpers

    private func makeCalculator(
        numer: UInt32 = 1,
        denom: UInt32 = 1,
        cpuCount: Int = 8
    ) -> CPUCalculator {
        let timebase = mach_timebase_info_data_t(numer: numer, denom: denom)
        return CPUCalculator(cpuCount: cpuCount, timebaseInfo: timebase)
    }
}
