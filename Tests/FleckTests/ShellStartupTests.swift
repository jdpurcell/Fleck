import AppKit
import XCTest
@testable import Fleck

@MainActor
final class ShellStartupTests: XCTestCase {
    func testShellsStartWithFinalTabAndSplitDimensions() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let shell = directory.appendingPathComponent("test-shell")
        try "#!/bin/sh\nstty size > \"$PWD/startup-size\"\nexec /bin/cat\n"
            .write(to: shell, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)

        for vertical in [false, true] {
            let folders = try (0..<3).map { index -> URL in
                let folder = directory.appendingPathComponent("\(vertical)-\(index)")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                return folder
            }
            var config = Config()
            config.shell = shell.path
            config.verticalTabs = vertical
            config.confirmClose = false
            // Restore creates the first tab before its window; the second tab
            // makes the initially hidden tab bar visible and changes the layout.
            let first = TerminalTabController(layout: .pane(directory: folders[0].path), config: config)
            defer { first.terminate() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
            XCTAssertFalse(first.activePane?.terminal.process.running == true)
            XCTAssertFalse(FileManager.default.fileExists(atPath: folders[0].appendingPathComponent("startup-size").path))

            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            host.add(first)
            let second = TerminalTabController(layout: .split(sideBySide: true, children: [
                .pane(directory: folders[1].path), .pane(directory: folders[2].path)
            ], ratios: [0.3, 0.7]), config: config)
            host.add(second)
            host.select(first)

            func sizes() -> [[Int]] {
                folders.map { folder in
                    ((try? String(contentsOf: folder.appendingPathComponent("startup-size"), encoding: .utf8)) ?? "")
                        .split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
                }
            }
            let deadline = Date().addingTimeInterval(3)
            while !sizes().allSatisfy({ $0.count == 2 }), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            let measured = sizes()
            XCTAssertTrue(measured.allSatisfy { $0.count == 2 }, "Each shell must report its initial PTY size")
            for (pane, size) in zip(first.panes + second.panes, measured) {
                XCTAssertEqual(size, [pane.terminal.terminalDimensions.rows, pane.terminal.terminalDimensions.cols])
            }
            XCTAssertNotEqual(measured[1], measured[2], "Restored split ratios must be applied before starting shells")

            let originalPIDs = (first.panes + second.panes).map { $0.terminal.process.shellPid }
            host.select(second)
            host.select(first)
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            XCTAssertEqual((first.panes + second.panes).map { $0.terminal.process.shellPid }, originalPIDs)
        }
    }
}
