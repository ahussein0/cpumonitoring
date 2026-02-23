# CPU Monitor

A native macOS menu bar app that tracks real-time per-app CPU usage. Built with Swift and SwiftUI.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)

## Features

- **Live CPU % in menu bar** — always visible at a glance
- **Per-app breakdown** — top 10 apps sorted by CPU usage
- **Process aggregation** — groups child processes under parent apps (e.g., Chrome's helpers shown as one entry)
- **App icons** — recognizable icons next to each app name
- **Kill processes** — quit any app directly from the popover with one click
- **Color-coded bars** — green/yellow/orange/red based on CPU intensity
- **Configurable refresh** — 1s, 2s, or 5s polling intervals
- **Lightweight** — hybrid polling minimizes overhead when the popover is closed

## Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 15+ (to build from source)
- [xcodegen](https://github.com/yonaskolb/XcodeGen) (to generate the Xcode project)

## Getting Started

### 1. Clone the repo

```bash
git clone https://github.com/ahussein0/cpumonitoring.git
cd cpumonitoring
```

### 2. Generate the Xcode project

```bash
brew install xcodegen
xcodegen generate
```

### 3. Build and run

```bash
open CPUMonitor.xcodeproj
```

In Xcode, press **Cmd+R** to build and run. The app appears as a **CPU icon with a percentage in your menu bar** (top right). There is no dock icon or window — click the menu bar icon to open the popover.

### Or build from the command line

```bash
xcodebuild -project CPUMonitor.xcodeproj -scheme CPUMonitor -configuration Debug build
```

The built app will be in `~/Library/Developer/Xcode/DerivedData/CPUMonitor-*/Build/Products/Debug/CPUMonitor.app`.

## Running Tests

```bash
xcodebuild -project CPUMonitor.xcodeproj -scheme CPUMonitorTests test
```

Or in Xcode: **Cmd+U**

## Architecture

```
CPUMonitor/
├── App/
│   └── CPUMonitorApp.swift          # Menu bar entry point
├── Models/
│   ├── ProcessSample.swift          # CPU sample and process data structs
│   ├── AggregatedAppInfo.swift      # Grouped app display data
│   └── MonitorSettings.swift        # User-configurable settings
├── Services/
│   ├── SystemInterface.swift        # Protocol wrapping Darwin APIs
│   ├── CPUCalculator.swift          # CPU % math with Mach timebase conversion
│   ├── ProcessAggregator.swift      # Groups processes by app, caches icons
│   └── ProcessMonitor.swift         # Observable coordinator with hybrid polling
├── Views/
│   ├── MenuBarContentView.swift     # Main popover
│   ├── HeaderView.swift             # System CPU bar + refresh picker
│   └── ProcessRowView.swift         # App row with icon and CPU bar
└── Utilities/
    └── Constants.swift              # Color thresholds and defaults
```

**Key design decisions:**
- **Protocol-based system layer** — `SystemInterface` wraps all Darwin C APIs, enabling full unit test coverage via `MockSystemInterface`
- **Mach timebase conversion** — correct CPU calculations on both Intel and Apple Silicon
- **Two-pass PID scanning** — cheap first pass for all processes, expensive detail fetch only for above-threshold ones
- **Hybrid polling** — system CPU polled continuously for the menu bar label; per-process scanning only when the popover is open

## License

MIT
