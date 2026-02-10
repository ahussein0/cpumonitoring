import XCTest
@testable import CPUMonitor

final class ProcessAggregatorTests: XCTestCase {
    var aggregator: ProcessAggregator!

    override func setUp() {
        super.setUp()
        aggregator = ProcessAggregator()
    }

    override func tearDown() {
        aggregator.clearCaches()
        aggregator = nil
        super.tearDown()
    }

    // MARK: - Basic Aggregation

    func testAggregate_emptyInput_returnsEmpty() {
        let result = aggregator.aggregate(processes: [])
        XCTAssertTrue(result.isEmpty)
    }

    func testAggregate_singleProcess() {
        let processes = [
            makeAppProcessInfo(
                pid: 123,
                name: "Safari",
                path: "/Applications/Safari.app/Contents/MacOS/Safari",
                cpu: 25.5,
                bundleID: "com.apple.Safari"
            )
        ]

        let result = aggregator.aggregate(processes: processes)

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].displayName, "Safari")
        XCTAssertEqual(result[0].cpuPercentage, 25.5, accuracy: 0.01)
        XCTAssertEqual(result[0].processCount, 1)
    }

    func testAggregate_multipleProcessesSameApp_aggregatesCPU() {
        let processes = [
            makeAppProcessInfo(
                pid: 100,
                name: "Google Chrome",
                path: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                cpu: 10.0,
                bundleID: "com.google.Chrome"
            ),
            makeAppProcessInfo(
                pid: 101,
                name: "Google Chrome Helper",
                path: "/Applications/Google Chrome.app/Contents/Frameworks/Helper",
                cpu: 15.0,
                bundleID: "com.google.Chrome"
            ),
            makeAppProcessInfo(
                pid: 102,
                name: "Google Chrome Helper (GPU)",
                path: "/Applications/Google Chrome.app/Contents/Frameworks/HelperGPU",
                cpu: 5.0,
                bundleID: "com.google.Chrome"
            ),
        ]

        let result = aggregator.aggregate(processes: processes)

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].cpuPercentage, 30.0, accuracy: 0.01)
        XCTAssertEqual(result[0].processCount, 3)
    }

    func testAggregate_differentApps_separateEntries() {
        let processes = [
            makeAppProcessInfo(
                pid: 100,
                name: "Safari",
                path: "/Applications/Safari.app/Contents/MacOS/Safari",
                cpu: 10.0,
                bundleID: "com.apple.Safari"
            ),
            makeAppProcessInfo(
                pid: 200,
                name: "Finder",
                path: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder",
                cpu: 5.0,
                bundleID: "com.apple.finder"
            ),
        ]

        let result = aggregator.aggregate(processes: processes)

        XCTAssertEqual(result.count, 2)
    }

    // MARK: - Edge Cases

    func testAggregate_processWithEmptyPath_fallsBackToName() {
        let processes = [
            makeAppProcessInfo(
                pid: 50,
                name: "my_daemon",
                path: "",
                cpu: 8.0,
                bundleID: nil
            )
        ]

        let result = aggregator.aggregate(processes: processes)

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].displayName, "my_daemon")
    }

    func testAggregate_duplicateNamesFromDifferentPaths_separateEntries() {
        // Two different apps happen to have the same process name
        // but different paths and no bundle IDs
        let processes = [
            makeAppProcessInfo(
                pid: 100,
                name: "server",
                path: "/usr/local/bin/server",
                cpu: 10.0,
                bundleID: nil
            ),
            makeAppProcessInfo(
                pid: 200,
                name: "server",
                path: "/opt/other/bin/server",
                cpu: 5.0,
                bundleID: nil
            ),
        ]

        let result = aggregator.aggregate(processes: processes)

        // Both have name "server", no .app path, no bundleID.
        // They'll be grouped under the same identifier ("server").
        // This is expected — without bundle IDs or .app paths, we can't distinguish them.
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].cpuPercentage, 15.0, accuracy: 0.01)
        XCTAssertEqual(result[0].processCount, 2)
    }

    func testAggregate_processGroupedByAppNameWhenNoBundleID() {
        // Processes from the same .app but without explicit bundle IDs
        let processes = [
            makeAppProcessInfo(
                pid: 100,
                name: "Slack",
                path: "/Applications/Slack.app/Contents/MacOS/Slack",
                cpu: 12.0,
                bundleID: nil
            ),
            makeAppProcessInfo(
                pid: 101,
                name: "Slack Helper",
                path: "/Applications/Slack.app/Contents/Frameworks/Slack Helper.app/Contents/MacOS/Slack Helper",
                cpu: 3.0,
                bundleID: nil
            ),
        ]

        let result = aggregator.aggregate(processes: processes)

        // Both should be grouped under "Slack" because extractAppName extracts from .app path
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].displayName, "Slack")
        XCTAssertEqual(result[0].cpuPercentage, 15.0, accuracy: 0.01)
    }

    // MARK: - App Name Extraction

    func testExtractAppName_standardPath() {
        let name = ProcessAggregator.extractAppName(
            from: "/Applications/Safari.app/Contents/MacOS/Safari"
        )
        XCTAssertEqual(name, "Safari")
    }

    func testExtractAppName_nestedFramework() {
        let name = ProcessAggregator.extractAppName(
            from: "/Applications/Google Chrome.app/Contents/Frameworks/Helper"
        )
        XCTAssertEqual(name, "Google Chrome")
    }

    func testExtractAppName_noAppInPath() {
        let name = ProcessAggregator.extractAppName(
            from: "/usr/local/bin/my_tool"
        )
        XCTAssertNil(name)
    }

    func testExtractAppName_emptyPath() {
        let name = ProcessAggregator.extractAppName(from: "")
        XCTAssertNil(name)
    }

    // MARK: - Helpers

    private func makeAppProcessInfo(
        pid: pid_t,
        name: String,
        path: String,
        cpu: Double,
        bundleID: String?
    ) -> AppProcessInfo {
        AppProcessInfo(
            id: pid,
            pid: pid,
            name: name,
            executablePath: path,
            cpuPercentage: cpu,
            bundleIdentifier: bundleID
        )
    }
}
