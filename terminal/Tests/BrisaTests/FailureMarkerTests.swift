import AppKit
import XCTest
@testable import Brisa

final class FailureMarkerTests: XCTestCase {
    @MainActor
    func testFailureMarkersFollowOutputReflowAndExcludeSuccessfulOutput() throws {
        _ = NSApplication.shared
        var config = Config()
        config.shell = "/bin/cat"
        let pane = Pane(directory: "/tmp", config: config)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = pane
        pane.autoresizingMask = [.width, .height]
        defer { pane.terminal.process.terminate(); window.close() }
        let terminal = pane.terminal
        let columns = terminal.terminalDimensions.cols
        let error = "error: " + String(repeating: "a", count: columns * 3 / 4 - 7)
        let usage = "usage: " + String(repeating: "b", count: columns / 3 - 7)
        func prompt() -> String { "\u{1b}]133;A\u{7}> \u{1b}]133;B\u{7}\u{1b}]7770;prompt\u{7}" }
        terminal.feed(text: prompt() + "ls -----\u{1b}]7770;start;ls -----\u{7}\u{1b}]133;C\u{7}\r\n"
                      + error + "\r\n" + usage + "\r\n\u{1b}]133;D;1\u{7}\u{1b}]7770;end;1;0\u{7}" + prompt())
        func waitUntil(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(3)
            while !condition(), Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
            return condition()
        }
        XCTAssertTrue(waitUntil { terminal.failedRowsInViewport().first?.count == 2 })
        terminal.feed(text: "echo success\u{1b}]7770;start;echo success\u{7}\u{1b}]133;C\u{7}\r\nsuccess\r\n"
                      + "\u{1b}]133;D;0\u{7}\u{1b}]7770;end;0;0\u{7}" + prompt())
        for (width, expectedRows) in [(400.0, 3), (800.0, 2), (400.0, 3), (1000.0, 2)] {
            window.setContentSize(NSSize(width: width, height: 400))
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            let ranges = terminal.failedRowsInViewport()
            XCTAssertEqual(ranges.count, 1)
            XCTAssertEqual(ranges.first?.count, expectedRows)
            let screen = terminal.terminalStateSnapshot()
            for range in ranges {
                for row in screen.visibleRows where range.contains(row.row) {
                    XCTAssertFalse(row.text.contains("success"), row.text)
                    XCTAssertFalse(row.text.contains(">"), row.text)
                }
            }
        }
        terminal.feed(text: "\u{1b}[?1049hfull-screen application")
        XCTAssertTrue(terminal.failedRowsInViewport().isEmpty)
        terminal.feed(text: "\u{1b}[?1049l")
        XCTAssertEqual(terminal.failedRowsInViewport().first?.count, 2)
        config.fontSize += 2
        pane.apply(config)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(terminal.failedRowsInViewport().first?.count, 2)
        terminal.changeScrollback(5)
        terminal.feed(text: String(repeating: "later output\r\n", count: 100) + prompt())
        XCTAssertTrue(terminal.failedRowsInViewport().isEmpty)
        window.setContentSize(NSSize(width: 400, height: 400))
        XCTAssertTrue(terminal.failedRowsInViewport().isEmpty)
        terminal.clearFailureMarks()
        XCTAssertTrue(terminal.failedRowsInViewport().isEmpty)
    }
}
