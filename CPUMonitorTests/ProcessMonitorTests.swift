import XCTest
@testable import CPUMonitor

final class ProcessMonitorTests: XCTestCase {
    var mockInterface: MockSystemInterface!
    var monitor: ProcessMonitor!

    override func setUp() {
        super.setUp()
        mockInterface = MockSystemInterface()
        monitor = ProcessMonitor(systemInterface: mockInterface)
    }

    override func tearDown() {
        monitor.stopAllMonitoring()
        monitor = nil
        mockInterface = nil
        super.tearDown()
    }

    // MARK: - Initial State

    func testInitialState_isEmpty() {
        XCTAssertTrue(monitor.aggregatedApps.isEmpty)
        XCTAssertEqual(monitor.systemCPUPercentage, 0.0)
        XCTAssertFalse(monitor.isMonitoring)
        XCTAssertFalse(monitor.isProcessMonitoring)
        XCTAssertNil(monitor.errorMessage)
    }

    // MARK: - System Monitoring

    func testStartSystemMonitoring_setsIsMonitoring() {
        monitor.startSystemMonitoring()
        XCTAssertTrue(monitor.isMonitoring)
    }

    func testStartSystemMonitoring_doesNotDoubleStart() {
        monitor.startSystemMonitoring()
        monitor.startSystemMonitoring() // should be a no-op
        XCTAssertTrue(monitor.isMonitoring)
    }

    func testStopAllMonitoring_clearsFlags() {
        monitor.startSystemMonitoring()
        monitor.startProcessMonitoring()
        monitor.stopAllMonitoring()

        XCTAssertFalse(monitor.isMonitoring)
        XCTAssertFalse(monitor.isProcessMonitoring)
    }

    // MARK: - Process Monitoring Lifecycle

    func testStartProcessMonitoring_setsFlag() {
        monitor.startProcessMonitoring()
        XCTAssertTrue(monitor.isProcessMonitoring)
    }

    func testStopProcessMonitoring_clearsFlag() {
        monitor.startProcessMonitoring()
        monitor.stopProcessMonitoring()
        XCTAssertFalse(monitor.isProcessMonitoring)
    }

    // MARK: - System CPU Updates

    func testSystemCPU_updatesAfterTwoSamples() {
        // First sample: baseline
        mockInterface.mockCPULoadInfo = MockSystemInterface.makeCPULoadInfo(
            user: 1000, system: 500, idle: 3500, nice: 0
        )

        monitor.startSystemMonitoring()

        // Wait for first tick
        let firstTick = expectation(description: "first tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            firstTick.fulfill()
        }
        wait(for: [firstTick], timeout: 1.0)

        // System CPU should still be 0 after first sample (no baseline to compare)
        // Update mock data for second sample
        mockInterface.mockCPULoadInfo = MockSystemInterface.makeCPULoadInfo(
            user: 1500, system: 700, idle: 3800, nice: 0
        )

        // Wait for second tick
        let secondTick = expectation(description: "second tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            secondTick.fulfill()
        }
        wait(for: [secondTick], timeout: 4.0)

        // Should now have a non-zero system CPU percentage
        XCTAssertGreaterThan(monitor.systemCPUPercentage, 0.0)
    }

    // MARK: - Error Handling

    func testListPIDsFailure_setsErrorMessage() {
        mockInterface.listPIDsError = .bufferError
        mockInterface.mockPIDs = []

        monitor.startProcessMonitoring()

        let tick = expectation(description: "error tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            tick.fulfill()
        }
        wait(for: [tick], timeout: 2.0)

        XCTAssertNotNil(monitor.errorMessage)
    }

    func testHostCPULoadFailure_setsErrorMessage() {
        mockInterface.hostCPULoadError = .bufferError

        monitor.startSystemMonitoring()

        let tick = expectation(description: "error tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            tick.fulfill()
        }
        wait(for: [tick], timeout: 2.0)

        XCTAssertNotNil(monitor.errorMessage)
    }

    // MARK: - Process Dies Between Samples

    func testProcessDiesBetweenSamples_handledGracefully() {
        // Setup first sample with two processes
        mockInterface.mockPIDs = [100, 200]
        mockInterface.mockTaskInfo = [
            100: MockSystemInterface.makeTaskInfo(userTime: 1_000_000, systemTime: 500_000),
            200: MockSystemInterface.makeTaskInfo(userTime: 2_000_000, systemTime: 1_000_000),
        ]
        mockInterface.mockProcessPaths = [
            100: "/Applications/App1.app/Contents/MacOS/App1",
            200: "/Applications/App2.app/Contents/MacOS/App2",
        ]
        mockInterface.mockBSDInfo = [
            100: MockSystemInterface.makeBSDInfo(name: "App1"),
            200: MockSystemInterface.makeBSDInfo(name: "App2"),
        ]

        monitor.startProcessMonitoring()

        // Wait for first tick
        let firstTick = expectation(description: "first tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            firstTick.fulfill()
        }
        wait(for: [firstTick], timeout: 2.0)

        // Process 200 dies — remove from mocks
        mockInterface.mockPIDs = [100]
        mockInterface.mockTaskInfo[200] = nil
        mockInterface.taskInfoErrors[200] = .processNotFound

        // Update process 100 CPU
        mockInterface.mockTaskInfo[100] = MockSystemInterface.makeTaskInfo(
            userTime: 2_000_000, systemTime: 1_000_000
        )

        // Wait for second tick
        let secondTick = expectation(description: "second tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            secondTick.fulfill()
        }
        wait(for: [secondTick], timeout: 4.0)

        // Should not crash, error message should be nil (process death is expected)
        XCTAssertNil(monitor.errorMessage)
    }

    // MARK: - Settings

    func testUpdateRefreshInterval_restartsTimers() {
        monitor.startSystemMonitoring()
        monitor.startProcessMonitoring()

        monitor.updateRefreshInterval(5.0)

        XCTAssertEqual(monitor.settings.refreshInterval, 5.0)
        XCTAssertTrue(monitor.isMonitoring)
        XCTAssertTrue(monitor.isProcessMonitoring)
    }
}
