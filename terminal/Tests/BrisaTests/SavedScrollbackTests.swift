import AppKit
import SwiftTerm
import XCTest
@testable import Brisa

@MainActor
final class SavedScrollbackTests: XCTestCase {
    private func terminal(columns: Int) -> BrisaTerminalView {
        _ = NSApplication.shared
        let view = BrisaTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        view.captureTerminalReference()
        view.resize(cols: columns, rows: 30)
        return view
    }

    private func snapshot(_ terminal: BrisaTerminalView) throws -> TerminalContentSnapshot {
        try XCTUnwrap(terminal.terminalContentSnapshot(region: .all, buffer: .normal))
    }

    private func logicalLines(_ saved: SavedScrollback) -> [String] {
        var lines: [String] = []
        for row in saved.rows {
            let text = row.runs.map(\.text).joined()
            if row.wrapped, !lines.isEmpty { lines[lines.count - 1] += text }
            else { lines.append(text) }
        }
        return lines
    }

    func testColorsAndFormattingRoundTripThroughJSON() throws {
        let source = terminal(columns: 80)
        source.feed(text: "\u{1b}[32mls \u{1b}[34mDownloads\u{1b}[0m\r\n"
                    + "\u{1b}[1;3;4:3;38;2;11;22;33;48;5;88;58;5;99mstyled\u{1b}[0m")
        let original = try snapshot(source)
        let data = try JSONEncoder().encode(SavedScrollback(snapshot: original))
        let saved = try JSONDecoder().decode(SavedScrollback.self, from: data)
        let restored = terminal(columns: 80)
        restored.feed(text: try XCTUnwrap(saved.restoredText))
        func styledCells(_ snapshot: TerminalContentSnapshot) -> [String] {
            snapshot.rows.flatMap(\.cells).filter { !$0.isBlank && $0.width > 0 }.map {
                $0.text + "\0" + $0.attribute.sgrParameters()
            }
        }
        XCTAssertEqual(styledCells(try snapshot(restored)), styledCells(original))
        XCTAssertEqual(logicalLines(SavedScrollback(snapshot: try snapshot(restored))), ["ls Downloads", "styled"])
    }

    func testSoftWrapsReflowAtDifferentWidthsAndKeepHardNewlines() throws {
        let source = terminal(columns: 20)
        let longLine = String(repeating: "abc def ", count: 12) + "end"
        source.feed(text: longLine + "\r\n\r\nsecond line")
        let saved = SavedScrollback(snapshot: try snapshot(source))
        XCTAssertTrue(saved.rows.contains(where: \.wrapped))
        for width in [12, 40, 120] {
            let restored = terminal(columns: width)
            restored.feed(text: try XCTUnwrap(saved.restoredText))
            XCTAssertEqual(logicalLines(SavedScrollback(snapshot: try snapshot(restored))), [longLine, "", "second line"])
        }
    }

    func testWideCharacterWrapGapIsNotSavedAsAnExtraSpace() throws {
        for prefix in ["123456789", "123456789 "] {
            let source = terminal(columns: 10)
            let text = prefix + "日e\u{301}tail"
            source.feed(text: text)
            let saved = SavedScrollback(snapshot: try snapshot(source))
            XCTAssertEqual(logicalLines(saved), [text])
            let restored = terminal(columns: 25)
            restored.feed(text: try XCTUnwrap(saved.restoredText))
            XCTAssertEqual(logicalLines(SavedScrollback(snapshot: try snapshot(restored))), [text])
        }
    }

    func testColoredBlankCellsKeepTheirBackground() throws {
        let source = terminal(columns: 30)
        source.feed(text: "before\u{1b}[48;2;10;20;30m   \u{1b}[0mafter")
        let saved = SavedScrollback(snapshot: try snapshot(source))
        let restored = terminal(columns: 30)
        restored.feed(text: try XCTUnwrap(saved.restoredText))
        let cells = try XCTUnwrap(snapshot(restored).rows.first).cells
        XCTAssertEqual(cells[6].text, " ")
        XCTAssertEqual(cells[6].attribute.bg, .trueColor(red: 10, green: 20, blue: 30))
        XCTAssertEqual(logicalLines(SavedScrollback(snapshot: try snapshot(restored))), ["before   after"])
    }

    func testRetentionCanStartInTheMiddleOfAWrappedLine() throws {
        let source = terminal(columns: 10)
        source.feed(text: String(repeating: "a", count: 10) + String(repeating: "b", count: 10)
                    + String(repeating: "c", count: 10) + String(repeating: "d", count: 10))
        let saved = SavedScrollback(snapshot: try snapshot(source), maximumRows: 2)
        XCTAssertEqual(saved.rows.count, 2)
        XCTAssertEqual(saved.rows.first?.wrapped, false)
        XCTAssertEqual(logicalLines(saved), [String(repeating: "c", count: 10) + String(repeating: "d", count: 10)])
    }

    func testModifiedSnapshotsCannotInjectTerminalControlSequences() throws {
        let object: [String: Any] = ["version": 2, "rows": [["wrapped": false,
            "annotations": ["roles": [], "marks": [], "failed": false], "runs": [[
            "role": "none", "columns": 5,
            "text": "hello\u{1b}[2J\u{1b}]0;changed title\u{7}\u{9d}52;clipboard\u{7}\r\nend",
            "sgr": "0m\u{1b}]0;injected title\u{7}",
        ]]]]]
        let saved = try JSONDecoder().decode(SavedScrollback.self, from: JSONSerialization.data(withJSONObject: object))
        let text = try XCTUnwrap(saved.restoredText)
        let withoutFormatting = text.replacingOccurrences(of: "\u{1b}\\[[0-9;:]+m|\u{1b}\\]133;[BC]\u{7}", with: "", options: .regularExpression)
        XCTAssertFalse(withoutFormatting.contains("\u{1b}"))
        XCTAssertFalse(withoutFormatting.contains("\u{9d}"))
        XCTAssertFalse(withoutFormatting.contains("\u{7}"))
        let restored = terminal(columns: 100)
        restored.feed(text: "keep this\r\n" + text)
        XCTAssertTrue(restored.getBufferAsData().contains(Data("keep this".utf8)))
    }

    func testCommandBlocksAndFailuresSurviveRestoreAndReflow() async throws {
        let source = terminal(columns: 80)
        let prompt = "\u{1b}]133;A\u{7}~\r\n> \u{1b}]133;B\u{7}\u{1b}]7770;prompt\u{7}"
        let error = "error: " + String(repeating: "a", count: 50)
        let usage = "usage: " + String(repeating: "b", count: 24)
        source.feed(text: String(repeating: "earlier output\r\n", count: 40) + prompt + "ls -----\u{1b}]7770;command;ls -----\u{7}\u{1b}]7770;start;ls -----\u{7}"
                    + "\u{1b}]133;C\u{7}\r\n" + error + "\r\n" + usage
                    + "\r\n\u{1b}]133;D;1\u{7}\u{1b}]7770;end;1;0\u{7}" + prompt)
        try await Task.sleep(nanoseconds: 50_000_000)
        source.feed(text: "echo success\u{1b}]7770;command;echo success\u{7}\u{1b}]7770;start;echo success\u{7}"
                    + "\u{1b}]133;C\u{7}\r\nsuccess\r\n\u{1b}]133;D;0\u{7}\u{1b}]7770;end;0;0\u{7}" + prompt)
        try await Task.sleep(nanoseconds: 50_000_000)
        let original = try XCTUnwrap(source.savedScrollback())
        XCTAssertEqual(original.rows.filter { $0.annotations.failed }.count, 1)
        XCTAssertEqual(original.rows.compactMap { $0.annotations.command?.fullText }, ["ls -----", "echo success"])
        let data = try JSONEncoder().encode(original)
        let saved = try JSONDecoder().decode(SavedScrollback.self, from: data)
        for width in [40, 80, 120] {
            let restored = terminal(columns: width)
            var lifecycleEvents = 0
            restored.onCommandStarted = { lifecycleEvents += 1 }
            restored.onCommandFinished = { _, _, _ in lifecycleEvents += 1 }
            restored.onPrompt = { lifecycleEvents += 1 }
            restored.restoreScrollback(saved)
            XCTAssertFalse(restored.commandIsRunning)
            XCTAssertFalse(restored.isAtPrompt)
            let record = try XCTUnwrap(restored.lastCommand)
            XCTAssertEqual(record.fullText, "echo success")
            XCTAssertTrue(restored.selectOutput(of: record))
            XCTAssertEqual(restored.getSelection()?.trimmingCharacters(in: .whitespacesAndNewlines), "success")
            XCTAssertTrue(restored.selectSemanticCommandOutput())
            XCTAssertEqual(restored.getSelection()?.trimmingCharacters(in: .whitespacesAndNewlines), "success")
            restored.scroll(toPosition: 0)
            XCTAssertNotNil(restored.nextSemanticPromptRow())
            restored.scroll(toPosition: 1)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = restored
            restored.autoresizingMask = [.width, .height]
            defer { window.close() }
            for pixels in [400.0, 1000.0, 700.0] {
                // The public resize(cols:rows:) helper performs a soft reset,
                // clearing semantic marks. Exercise real window resizing.
                window.setContentSize(NSSize(width: pixels, height: 500))
                try await Task.sleep(nanoseconds: 30_000_000)
                let columns = restored.terminalDimensions.cols
                restored.scroll(toPosition: 1)
                let ranges = restored.failedRowsInViewport()
                XCTAssertEqual(ranges.count, 1)
                XCTAssertEqual(ranges.first?.count, (error.count + columns - 1) / columns + (usage.count + columns - 1) / columns)
                XCTAssertTrue(restored.selectOutput(of: record))
                XCTAssertEqual(restored.getSelection()?.trimmingCharacters(in: .whitespacesAndNewlines), "success")
            }
            let again = try XCTUnwrap(restored.savedScrollback())
            XCTAssertEqual(again.rows.filter { $0.annotations.failed }.count, 1)
            XCTAssertEqual(again.rows.compactMap { $0.annotations.command?.fullText }, ["ls -----", "echo success"])
            try await Task.sleep(nanoseconds: 10_000_000)
            XCTAssertEqual(lifecycleEvents, 0, "Restoration must not execute shell lifecycle callbacks")
        }
    }

    func testWrappedCommandsAndTruncatedHistory() async throws {
        let source = terminal(columns: 20)
        let prompt = "\u{1b}]133;A\u{7}> \u{1b}]133;B\u{7}\u{1b}]7770;prompt\u{7}"
        let command = "echo " + String(repeating: "long-input-", count: 20)
        source.feed(text: prompt + command + "\u{1b}]7770;command;" + command
                    + "\u{7}\u{1b}]7770;start;" + command + "\u{7}\u{1b}]133;C\u{7}"
                    + "\r\nfirst\r\n\r\nlast\r\n\u{1b}]133;D;1\u{7}\u{1b}]7770;end;1;0\u{7}" + prompt)
        try await Task.sleep(nanoseconds: 50_000_000)
        let saved = try XCTUnwrap(source.savedScrollback())
        let restored = terminal(columns: 35)
        restored.restoreScrollback(saved)
        let record = try XCTUnwrap(restored.lastCommand)
        XCTAssertEqual(record.fullText, command)
        XCTAssertTrue(restored.selectOutput(of: record))
        XCTAssertEqual(restored.getSelection()?.trimmingCharacters(in: .whitespacesAndNewlines), "first\n\nlast")
        XCTAssertEqual(restored.failedRowsInViewport().first?.count, 3)
        let again = terminal(columns: 50)
        again.restoreScrollback(try XCTUnwrap(restored.savedScrollback()))
        XCTAssertEqual(again.lastCommand?.fullText, command)
        XCTAssertEqual(again.failedRowsInViewport().first?.count, 3)
        let truncated = try XCTUnwrap(source.savedScrollback(maximumRows: 3))
        let clipped = terminal(columns: 35)
        clipped.restoreScrollback(truncated)
        XCTAssertNil(clipped.lastCommand, "A discarded prompt must not attach its command to the next prompt")
        XCTAssertTrue(clipped.failedRowsInViewport().isEmpty)
        // Trimming/recycling a restored command must not select unrelated text.
        again.changeScrollback(2)
        again.feed(text: String(repeating: "later output\r\n", count: 100))
        XCTAssertFalse(again.selectOutput(of: try XCTUnwrap(again.lastCommand)))
        XCTAssertTrue(again.failedRowsInViewport().isEmpty)
    }

    func testFileStorageAndUnsupportedSnapshots() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID().uuidString
        let legacy = directory.appendingPathComponent(id + ".txt")
        try "old text\n\u{1b}]52;data\u{7}".write(to: legacy, atomically: true, encoding: .utf8)
        XCTAssertNil(SavedScrollback.load(from: directory, id: id))
        let source = terminal(columns: 80)
        source.feed(text: "\u{1b}[32mnew text\u{1b}[0m")
        try SavedScrollback(snapshot: snapshot(source)).save(to: directory, id: id)
        let styled = try XCTUnwrap(SavedScrollback.load(from: directory, id: id)?.restoredText)
        XCTAssertTrue(styled.contains("new text"))
        XCTAssertTrue(styled.contains("\u{1b}["))
        let permissions = try FileManager.default.attributesOfItem(atPath: directory.appendingPathComponent(id + ".json").path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
        XCTAssertNil(SavedScrollback.load(from: directory, id: "../outside"))
        var unknown = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent(id + ".json"))) as? [String: Any])
        unknown["version"] = 99
        try JSONSerialization.data(withJSONObject: unknown).write(to: directory.appendingPathComponent(id + ".json"))
        XCTAssertNil(SavedScrollback.load(from: directory, id: id))
    }
}
