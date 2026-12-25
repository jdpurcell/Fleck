import AppKit
import XCTest
@testable import Fleck

final class MouseSelectionTests: XCTestCase {
    @MainActor
    func testWrappedSelectionReplacesRealZshInput() throws {
        _ = NSApplication.shared
        let result = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: result) }
        let ready = result.appendingPathExtension("ready")
        let trace = result.appendingPathExtension("trace")
        defer {
            try? FileManager.default.removeItem(at: ready)
            try? FileManager.default.removeItem(at: trace)
        }
        let refresh = result.appendingPathExtension("refresh")
        defer { try? FileManager.default.removeItem(at: refresh) }
        let trigger = result.appendingPathExtension("trigger")
        defer { try? FileManager.default.removeItem(at: trigger) }
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/zsh").standardizedFileURL
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 240),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let terminal = FleckTerminalView(frame: window.contentView!.bounds)
        window.contentView = terminal
        XCTAssertTrue(window.makeFirstResponder(terminal))
        terminal.captureTerminalReference()
        terminal.startProcess(executable: "/bin/zsh", args: ["-dfi"], environment: [
            "TERM=xterm-256color", "PATH=/usr/bin:/bin", "LC_ALL=en_US.UTF-8",
            "FLECK_TEST_ZSH=\(scripts.path)", "FLECK_TEST_RESULT=\(result.path)",
            "FLECK_TEST_READY=\(ready.path)", "FLECK_TEST_TRACE=\(trace.path)",
            "FLECK_TEST_REFRESH=\(refresh.path)", "FLECK_TEST_TRIGGER=\(trigger.path)",
        ])
        defer { terminal.process.terminate() }
        terminal.send(txt: """
        bindkey -e
        source "$FLECK_TEST_ZSH/vendor/zsh-autosuggestions/zsh-autosuggestions.zsh"
        ZSH_AUTOSUGGEST_IGNORE_WIDGETS+=('_warp_original_*')
        source "$FLECK_TEST_ZSH/selection.zsh"
        source "$FLECK_TEST_ZSH/vendor/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
        source "$FLECK_TEST_ZSH/markers.zsh"
        PS1='> '; PS2='CONT> '; _fleck_marker_precmd; _zsh_autosuggest_start
        capture() { builtin printf 'pre=%q buffer=%q cursor=%s mark=%s region=%s\\n' "$PREBUFFER" "$BUFFER" "$CURSOR" "$MARK" "$REGION_ACTIVE" >> "$FLECK_TEST_TRACE"; print -rn -- "$BUFFER" > "$FLECK_TEST_RESULT"; }; zle -N capture; bindkey '^]' capture
        _fleck_test_generation=0
        _fleck_test_ready() {
          [[ -z $PREBUFFER && -z $BUFFER ]] || return 0
          (( ++_fleck_test_generation ))
          print -rn -- "$_fleck_test_generation" > "$FLECK_TEST_READY"
        }
        add-zle-hook-widget line-init _fleck_test_ready

        """)
        func waitUntil(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(5)
            while !condition(), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            return condition()
        }
        func generation() -> Int? {
            (try? String(contentsOf: ready, encoding: .utf8)).flatMap(Int.init)
        }
        func diagnostics() -> String {
            let tail = ((try? String(contentsOf: trace, encoding: .utf8)) ?? "No capture trace")
                .components(separatedBy: "\n").suffix(12).joined(separator: "\n")
            return "Shell input: \(String(reflecting: terminal.shellInputSnapshot)); editor generation: \(String(reflecting: generation()))\n\(tail)"
        }
        func require(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) throws {
            _ = try XCTUnwrap(waitUntil(condition) ? true : nil, diagnostics(), file: file, line: line)
        }
        func interruptInput(file: StaticString = #filePath, line: UInt = #line) throws {
            let previous = try XCTUnwrap(generation(), diagnostics(), file: file, line: line)
            // Abort through ZLE rather than the asynchronous terminal SIGINT path,
            // then wait for a fresh editor before typing the next scenario.
            terminal.send(txt: "\u{7}")
            try require({
                (generation() ?? previous) > previous && terminal.isAtPrompt
                    && terminal.terminalStateSnapshot().bracketedPasteMode
            }, file: file, line: line)
        }
        try require { generation() != nil && terminal.isAtPrompt && terminal.terminalStateSnapshot().bracketedPasteMode }
        let columns = terminal.terminalDimensions.cols
        let input = "echo " + String(repeating: "a", count: columns * 2 + 7)
        terminal.send(txt: input + "\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == input })
        let size = try XCTUnwrap(terminal.cellSize)
        let firstRow = terminal.terminalStateSnapshot().cursor.row - 2
        func event(_ type: NSEvent.EventType, column: Int, row: Int, clicks: Int, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
            let point = NSPoint(x: (CGFloat(column) + 0.2) * size.width,
                                y: terminal.bounds.height - (CGFloat(row) + 0.5) * size.height)
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: terminal.convert(point, to: nil), modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            ))
        }
        terminal.mouseDown(with: try event(.leftMouseDown, column: columns - 4, row: firstRow, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 8, row: firstRow + 1, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 8, row: firstRow + 1, clicks: 0))
        terminal.send(txt: "X\u{1d}")
        let expected = String(input.prefix(columns - 6)) + "X" + String(input.dropFirst(columns + 6))
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })

        func prepareInput(_ text: String) throws -> Int {
            try? FileManager.default.removeItem(at: result)
            try interruptInput()
            terminal.send(txt: "\u{1b}[200~" + text + "\u{1b}[201~\u{1d}")
            try require { (try? String(contentsOf: result, encoding: .utf8)) == text && terminal.shellInputSnapshot == text }
            XCTAssertTrue(waitUntil {
                let screen = terminal.terminalStateSnapshot()
                return screen.visibleRows.contains {
                    $0.row == screen.cursor.row && $0.text.trimmingCharacters(in: .whitespaces).hasSuffix(String(text.trimmingCharacters(in: .whitespaces).suffix(8)))
                }
            })
            return terminal.terminalStateSnapshot().cursor.row
        }
        func shiftClick(column: Int, row: Int) throws {
            terminal.mouseDown(with: try event(.leftMouseDown, column: column, row: row, clicks: 1, modifiers: [.shift]))
            terminal.mouseUp(with: try event(.leftMouseUp, column: column, row: row, clicks: 0, modifiers: [.shift]))
        }
        for text in ["echo alpha beta gamma", input, "echo alpha\necho beta", "echo 日", "echo alpha\t", ""] {
            let row = try prepareInput(text)
            for clicks in 1...3 {
                terminal.mouseDown(with: try event(.leftMouseDown, column: 7, row: row, clicks: clicks))
                if clicks == 3 {
                    // Keep the terminal highlight until release, even while dragging.
                    if !text.isEmpty { XCTAssertTrue(terminal.selectionActive) }
                    let selected = terminal.getSelection()
                    if !text.contains("\n"), !text.contains("\t"), !text.isEmpty {
                        XCTAssertEqual(selected, text)
                    }
                    for column in [4, 20, -5, 100] {
                        terminal.mouseDragged(with: try event(.leftMouseDragged, column: column, row: row, clicks: 0))
                        XCTAssertEqual(terminal.getSelection(), selected)
                    }
                    terminal.mouseUp(with: try event(.leftMouseUp, column: 100, row: row, clicks: 0))
                } else {
                    terminal.mouseUp(with: try event(.leftMouseUp, column: 7, row: row, clicks: 0))
                    if clicks == 2, !text.isEmpty {
                        XCTAssertTrue(waitUntil { !terminal.selectionActive })
                    }
                }
            }
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "X" })
            terminal.send(txt: "\u{1f}\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == text })
        }

        func doubleDrag(from start: (Int, Int), through points: [(Int, Int)], selected: String? = nil) throws {
            terminal.mouseDown(with: try event(.leftMouseDown, column: start.0, row: start.1, clicks: 2))
            for point in points {
                terminal.mouseDragged(with: try event(.leftMouseDragged, column: point.0, row: point.1, clicks: 0))
            }
            if let selected { XCTAssertEqual(terminal.getSelection(), selected) }
            let end = points.last!
            terminal.mouseUp(with: try event(.leftMouseUp, column: end.0, row: end.1, clicks: 0))
        }
        for (start, end, selected, expected) in [
            (14, 20, "beta gamma", "echo alpha X"),
            (14, 9, "alpha beta", "echo X gamma"),
            (0, 14, "echo alpha beta", "X gamma"),
            (1, 14, "echo alpha beta", "X gamma"),
            (28, 14, "beta gamma", "echo alpha X"),
        ] {
            let row = try prepareInput("echo alpha beta gamma")
            try doubleDrag(from: (start, row), through: [(end, row)], selected: selected)
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }
        for (end, expected) in [(100, "echo alpha X"), (-5, "X gamma")] {
            let row = try prepareInput("echo alpha beta gamma")
            try doubleDrag(from: (14, row), through: [(end, row)])
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }
        var tokenRow = try prepareInput("echo alpha beta gamma")
        try doubleDrag(from: (14, tokenRow), through: [(20, tokenRow), (14, tokenRow)], selected: "beta")
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo alpha X gamma" })

        for (start, end) in [(22, 34), (34, 22)] {
            tokenRow = try prepareInput("echo ~/Documents/GitHub/Shell tail")
            try doubleDrag(from: (start, tokenRow), through: [(end, tokenRow)], selected: "~/Documents/GitHub/Shell tail")
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })
        }
        let wrappedPath = "~/" + String(repeating: "a", count: columns * 2)
        tokenRow = try prepareInput("echo " + wrappedPath + " tail")
        try doubleDrag(from: (3, tokenRow - 1), through: [(12, tokenRow)], selected: wrappedPath + " tail")
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })

        for (text, first, last, expected) in [
            ("echo\talpha beta gamma", 8, 13, "echo\tX beta gamma"),
            ("echo\talpha beta gamma", 13, 8, "echo\tX beta gamma"),
            ("echo\talpha beta gamma", 6, 8, "echoXalpha beta gamma"),
            ("echo\t\talpha beta gamma", 16, 21, "echo\t\tX beta gamma"),
            ("echo\t  alpha beta gamma", 10, 15, "echo\t  X beta gamma"),
            ("echo alpha\n\tbeta gamma", 8, 12, "echo alpha\n\tX gamma"),
        ] {
            tokenRow = try prepareInput(text)
            terminal.mouseDown(with: try event(.leftMouseDown, column: first, row: tokenRow, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: last, row: tokenRow, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: last, row: tokenRow, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected },
                          (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")
        }
        for (column, expected) in [(10, "echo\tX\talpha beta gamma"), (14, "echo\t\tXalpha beta gamma")] {
            tokenRow = try prepareInput("echo\t\talpha beta gamma")
            terminal.mouseDown(with: try event(.leftMouseDown, column: column, row: tokenRow, clicks: 1))
            terminal.mouseUp(with: try event(.leftMouseUp, column: column, row: tokenRow, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }
        tokenRow = try prepareInput("echo\talpha beta gamma")
        try shiftClick(column: 8, row: tokenRow)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo\tX" })
        tokenRow = try prepareInput("echo\talpha beta gamma")
        try doubleDrag(from: (10, tokenRow), through: [(21, tokenRow)], selected: "alpha beta gamma")
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo\tX" })

        tokenRow = try prepareInput("echo\t\necho beta")
        terminal.mouseDown(with: try event(.leftMouseDown, column: 6, row: tokenRow - 1, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 0, row: tokenRow, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 0, row: tokenRow, clicks: 0))
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echoXecho beta" })

        let wrappedTabPrefix = "echo " + String(repeating: "a", count: columns - 8)
        tokenRow = try prepareInput(wrappedTabPrefix + "\tabc tail")
        let tabLine = try XCTUnwrap(terminal.terminalStateSnapshot().visibleRows.first { $0.row == tokenRow }?.text)
        let abc = try XCTUnwrap(tabLine.range(of: "abc tail"))
        let abcColumn = tabLine.distance(from: tabLine.startIndex, to: abc.lowerBound)
        terminal.mouseDown(with: try event(.leftMouseDown, column: abcColumn, row: tokenRow, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: abcColumn + 3, row: tokenRow, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: abcColumn + 3, row: tokenRow, clicks: 0))
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == wrappedTabPrefix + "\tX tail" },
                      (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")

        let tabWidePrefix = "echo " + String(repeating: "a", count: columns - 10)
        tokenRow = try prepareInput(tabWidePrefix + "\ta日abc tail")
        try doubleDrag(from: (3, tokenRow), through: [(6, tokenRow)])
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == tabWidePrefix + "\tX" })

        for glyph in ["e\u{301}", "👍🏽", "🇺🇸"] {
            let text = "echo " + glyph + " tail"
            tokenRow = try prepareInput(text)
            terminal.mouseDown(with: try event(.leftMouseDown, column: 7, row: tokenRow, clicks: 2))
            terminal.mouseUp(with: try event(.leftMouseUp, column: 7, row: tokenRow, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X tail" },
                          "Replace \(glyph): \((try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")")

            tokenRow = try prepareInput(text)
            let afterGlyph = terminal.terminalStateSnapshot().cursor.col - 5
            terminal.mouseDown(with: try event(.leftMouseDown, column: afterGlyph, row: tokenRow, clicks: 1))
            terminal.mouseUp(with: try event(.leftMouseUp, column: afterGlyph, row: tokenRow, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo " + glyph + "X tail" },
                          "Click after \(glyph): \((try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")")
        }

        for glyph in ["e\u{301}", "👍🏽", "🇺🇸"] {
            for reverse in [false, true] {
                tokenRow = try prepareInput("echo " + glyph + " tail")
                let end = terminal.terminalStateSnapshot().cursor.col - 5
                let first = reverse ? end : 7
                let last = reverse ? 7 : end
                terminal.mouseDown(with: try event(.leftMouseDown, column: first, row: tokenRow, clicks: 1))
                terminal.mouseDragged(with: try event(.leftMouseDragged, column: last, row: tokenRow, clicks: 0))
                terminal.mouseUp(with: try event(.leftMouseUp, column: last, row: tokenRow, clicks: 0))
                terminal.send(txt: "X\u{1d}")
                XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X tail" })
            }
        }

        for glyph in ["日", "🙂"] {
            let prefix = "echo " + String(repeating: "a", count: columns - 8)
            let wideInput = prefix + glyph + "abc tail"
            tokenRow = try prepareInput(wideInput)
            try doubleDrag(from: (3, tokenRow), through: [(6, tokenRow)])
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })

            for reverse in [false, true] {
                tokenRow = try prepareInput(wideInput)
                let anchor = reverse ? 2 : 0
                let caret = reverse ? 0 : 2
                terminal.mouseDown(with: try event(.leftMouseDown, column: anchor, row: tokenRow, clicks: 1))
                terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret, row: tokenRow, clicks: 0))
                terminal.mouseUp(with: try event(.leftMouseUp, column: caret, row: tokenRow, clicks: 0))
                terminal.send(txt: "X\u{1d}")
                XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == prefix + "Xabc tail" })
            }
            tokenRow = try prepareInput(wideInput)
            try shiftClick(column: 2, row: tokenRow)
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == prefix + glyph + "X" })

            tokenRow = try prepareInput(wideInput)
            terminal.mouseDown(with: try event(.leftMouseDown, column: 2, row: tokenRow, clicks: 1))
            terminal.mouseUp(with: try event(.leftMouseUp, column: 2, row: tokenRow, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == prefix + glyph + "Xabc tail" })

            // A real space in the same screen cell must remain a token separator.
            tokenRow = try prepareInput(prefix + " " + glyph + "abc tail")
            try doubleDrag(from: (3, tokenRow), through: [(6, tokenRow)])
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == prefix + " X" })
        }
        for (wideInput, expected) in [
            ("echo " + String(repeating: "a", count: columns - 8) + "日" + String(repeating: "a", count: columns - 3) + "本abc tail", "echo X"),
            ("echo " + String(repeating: "a", count: columns - 9) + "%日abc tail", "echo X"),
            ("echo ; " + String(repeating: "a", count: columns - 10) + "日abc tail", "echo ; X"),
            ("echo alpha\n" + String(repeating: "a", count: columns - 1) + "日abc tail", "echo alpha\nX"),
        ] {
            tokenRow = try prepareInput(wideInput)
            try doubleDrag(from: (3, tokenRow), through: [(6, tokenRow)])
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected },
                          (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")
        }

        tokenRow = try prepareInput("echo café 日本 tail")
        try doubleDrag(from: (13, tokenRow), through: [(19, tokenRow)], selected: "日本 tail")
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo café X" })

        for reverse in [false, true] {
            tokenRow = try prepareInput("echo alpha\necho beta")
            let start = reverse ? (7, tokenRow) : (9, tokenRow - 1)
            let end = reverse ? (9, tokenRow - 1) : (7, tokenRow)
            try doubleDrag(from: start, through: [end], selected: "alpha\necho beta")
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })
        }

        for (clicks, expected) in [([7], "echo X"), ([7, 12], "echo alphaX"), ([7, 23], "echo alpha beta gammaX")] {
            let row = try prepareInput("echo alpha beta gamma")
            for column in clicks { try shiftClick(column: column, row: row) }
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }
        var row = try prepareInput("echo alpha beta gamma")
        terminal.mouseDown(with: try event(.leftMouseDown, column: 7, row: row, clicks: 1))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 7, row: row, clicks: 0))
        try shiftClick(column: 12, row: row)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X beta gamma" })

        row = try prepareInput("echo alpha beta gamma")
        terminal.send(txt: "\u{1b}[1;2D")
        try shiftClick(column: 7, row: row)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })

        row = try prepareInput("echo alpha beta gamma")
        terminal.mouseDown(with: try event(.leftMouseDown, column: 7, row: row, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 12, row: row, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 12, row: row, clicks: 0))
        XCTAssertTrue(waitUntil { !terminal.selectionActive })
        try shiftClick(column: 17, row: row)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X gamma" })

        row = try prepareInput(input)
        try shiftClick(column: columns - 4, row: row - 2)
        terminal.send(txt: "X\u{1d}")
        let shiftWrappedExpected = String(input.prefix(columns - 6)) + "X"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == shiftWrappedExpected })

        row = try prepareInput("echo alpha\necho beta")
        try shiftClick(column: 7, row: row - 1)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })

        for reverse in [false, true] {
            let multiline = "echo alpha\necho beta"
            try? FileManager.default.removeItem(at: result)
            try interruptInput()
            terminal.send(txt: "\u{1b}[200~" + multiline + "\u{1b}[201~\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == multiline })
            let firstRow = terminal.terminalStateSnapshot().cursor.row - 1
            let anchor = reverse ? (5, firstRow + 1) : (7, firstRow)
            let caret = reverse ? (7, firstRow) : (5, firstRow + 1)
            terminal.mouseDown(with: try event(.leftMouseDown, column: anchor.0, row: anchor.1, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret.0, row: caret.1, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: caret.0, row: caret.1, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo Xbeta" }, (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")
            terminal.send(txt: "\u{1f}\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == multiline })
        }

        let multiline = "echo alpha  \n\necho beta"
        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "\u{1b}[200~" + multiline + "\u{1b}[201~\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == multiline })
        let endRow = terminal.terminalStateSnapshot().cursor.row
        terminal.mouseDown(with: try event(.leftMouseDown, column: 0, row: endRow - 2, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 30, row: endRow, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 30, row: endRow, clicks: 0))
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "X" })

        let mixed = "echo " + String(repeating: "a", count: columns + 5) + "\necho beta"
        try interruptInput()
        terminal.send(txt: "\u{1b}[200~" + mixed + "\u{1b}[201~\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == mixed })
        let mixedEndRow = terminal.terminalStateSnapshot().cursor.row
        terminal.mouseDown(with: try event(.leftMouseDown, column: 5, row: mixedEndRow - 1, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 5, row: mixedEndRow, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 5, row: mixedEndRow, clicks: 0))
        terminal.send(txt: "X\u{1d}")
        let mixedExpected = String(mixed.prefix(columns + 3)) + "Xbeta"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == mixedExpected })

        // Enter on incomplete syntax creates PREBUFFER and a visible continuation prompt.
        for reverse in [false, true] {
            try? FileManager.default.removeItem(at: result)
            try interruptInput()
            terminal.send(txt: "for x in one two; do\necho alpha\necho $x\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $x" })
            let continuationRow = terminal.terminalStateSnapshot().cursor.row
            let anchor = reverse ? (11, continuationRow) : (6, continuationRow - 2)
            let caret = reverse ? (6, continuationRow - 2) : (11, continuationRow)
            terminal.mouseDown(with: try event(.leftMouseDown, column: anchor.0, row: anchor.1, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret.0, row: caret.1, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: caret.0, row: caret.1, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "for X$x" },
                          (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")
        }

        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "for x in one two; do\necho $x\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $x" })
        row = terminal.terminalStateSnapshot().cursor.row
        try shiftClick(column: 6, row: row - 1)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "for X" })

        try interruptInput()
        terminal.send(txt: "for x in one two; do\necho $x\u{1b}[1;2D\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $x" })
        row = terminal.terminalStateSnapshot().cursor.row
        try shiftClick(column: 13, row: row)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $xX" })

        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "for x in one two; do\necho $x\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $x" })
        tokenRow = terminal.terminalStateSnapshot().cursor.row
        try doubleDrag(from: (16, tokenRow - 1), through: [(12, tokenRow)])
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "for x in one X" })

        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "for x in one two; do\necho $x\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo $x" })
        let tripleRow = terminal.terminalStateSnapshot().cursor.row
        for clicks in 1...3 {
            terminal.mouseDown(with: try event(.leftMouseDown, column: 11, row: tripleRow, clicks: clicks))
            terminal.mouseUp(with: try event(.leftMouseUp, column: 11, row: tripleRow, clicks: 0))
            if clicks == 2 {
                // Let the continuation edit redraw at a new primary prompt before click three.
                XCTAssertTrue(waitUntil { !terminal.selectionActive })
            }
        }
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "X" })

        let wideContinuation = String(repeating: "a", count: columns - 7) + "日abc tail"
        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "for x in one two; do\n" + wideContinuation + "\u{1d}")
        try require {
            (try? String(contentsOf: result, encoding: .utf8)) == wideContinuation
                && terminal.shellInputSnapshot == "for x in one two; do\n" + wideContinuation
        }
        tokenRow = terminal.terminalStateSnapshot().cursor.row
        try doubleDrag(from: (3, tokenRow), through: [(6, tokenRow)])
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "for x in one two; do\nX" })

        try? FileManager.default.removeItem(at: result)
        try interruptInput()
        terminal.send(txt: "for x in one two; do\n\u{1b}[200~\tbeta gamma\u{1b}[201~\u{1d}")
        try require {
            (try? String(contentsOf: result, encoding: .utf8)) == "\tbeta gamma"
                && terminal.shellInputSnapshot == "for x in one two; do\n\tbeta gamma"
        }
        tokenRow = terminal.terminalStateSnapshot().cursor.row
        try doubleDrag(from: (10, tokenRow), through: [(15, tokenRow)], selected: "beta gamma")
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "for x in one two; do\n\tX" },
                      (try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")

        for (start, end, expected) in [(7, 100, "echo X"), (12, -5, "X beta gamma")] {
            let row = try prepareInput("echo alpha beta gamma")
            terminal.mouseDown(with: try event(.leftMouseDown, column: start, row: row, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: end, row: row, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: end, row: row, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }

        // ZLE redraws the existing input after SIGWINCH; use its new prompt origin.
        for (width, prefix) in [(280.0, String(repeating: "a", count: 45)),
                                (560.0, "\t" + String(repeating: "日", count: 12)),
                                (400.0, "alpha\necho " + String(repeating: "a", count: 20))] {
            let text = "echo " + prefix + " beta gamma"
            _ = try prepareInput(text)
            window.setContentSize(NSSize(width: width, height: 240))
            XCTAssertTrue(waitUntil {
                let screen = terminal.terminalStateSnapshot()
                return screen.visibleRows.contains { $0.text.contains("beta gamma") }
            })
            // Wait for the resize redraw to settle before locating the target token.
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            let screen = terminal.terminalStateSnapshot()
            let line = try XCTUnwrap(screen.visibleRows.last { $0.text.contains("beta gamma") })
            let start = screen.cursor.col - 10
            terminal.mouseDown(with: try event(.leftMouseDown, column: start, row: line.row, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: start + 4, row: line.row, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: start + 4, row: line.row, clicks: 0))
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == text.replacingOccurrences(of: "beta", with: "X") }, "Resize to \(width): \((try? String(contentsOf: result, encoding: .utf8)) ?? "No capture")")
        }

        let beforeResize = "echo alpha beta gamma"
        let beforeResizeRow = try prepareInput(beforeResize)
        try shiftClick(column: 13, row: beforeResizeRow)
        XCTAssertTrue(waitUntil { !terminal.selectionActive })
        window.setContentSize(NSSize(width: 320, height: 240))
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo alpha X" })

        // Run the actual Git-refresh callback after a selection has been restored.
        try interruptInput()
        terminal.send(txt: """
        source "$FLECK_TEST_ZSH/../shell/localization.zsh"; source "$FLECK_TEST_ZSH/prompt.zsh"; _fleck_git_close; _fleck_git_start() { :; }; _fleck_prompt_build() { :; }; functions[_fleck_test_git_ready]=$functions[_fleck_git_ready]; _fleck_git_ready() { _fleck_test_git_ready "$@"; print -rn ready > "$FLECK_TEST_REFRESH"; }; PS1='> '; _fleck_marker_precmd; exec {_fleck_git_fd}< <(for i in {1..250}; do [[ -e "$FLECK_TEST_TRIGGER" ]] && break; sleep 0.02; done; print -r -- '## main'); zle -F $_fleck_git_fd _fleck_git_ready

        """)
        terminal.send(txt: "echo abc\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo abc" })
        XCTAssertTrue(waitUntil {
            let screen = terminal.terminalStateSnapshot()
            return screen.visibleRows.contains { $0.row == screen.cursor.row && $0.text.hasPrefix("> echo abc") }
        })
        let selectionRow = terminal.terminalStateSnapshot().cursor.row
        try shiftClick(column: 7, row: selectionRow)
        XCTAssertTrue(waitUntil { !terminal.selectionActive })
        try Data().write(to: trigger)
        XCTAssertTrue(waitUntil { FileManager.default.fileExists(atPath: refresh.path) })
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "echo X" })

        // Below the last buffer row, SwiftTerm keeps the selection on that row.
        try interruptInput()
        terminal.send(txt: "for i in {1..50}; do print scroll-fill-$i; done\n")
        XCTAssertTrue(waitUntil {
            terminal.terminalStateSnapshot().visibleRows.contains { $0.text.contains("scroll-fill-50") }
        })
        // Clearing the shell's region must not scroll historical output to the caret.
        _ = try prepareInput("echo alpha beta gamma")
        try? FileManager.default.removeItem(at: result)
        terminal.send(txt: "\u{1b}[7773~5;10;\u{1d}")
        try require { (try? String(contentsOf: result, encoding: .utf8)) == "echo alpha beta gamma" }
        terminal.scrollUp(lines: 10)
        let historyTop = terminal.terminalStateSnapshot().viewportRow
        let historyRow = try XCTUnwrap(terminal.terminalStateSnapshot().visibleRows.first {
            $0.text.contains("scroll-fill-")
        })
        terminal.mouseDown(with: try event(.leftMouseDown, column: 0, row: historyRow.row, clicks: 1))
        XCTAssertEqual(terminal.terminalStateSnapshot().viewportRow, historyTop)
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 6, row: historyRow.row, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 6, row: historyRow.row, clicks: 0))
        try require { terminal.shellInputSnapshot == "echo alpha beta gamma" }
        XCTAssertEqual(terminal.terminalStateSnapshot().viewportRow, historyTop)
        XCTAssertEqual(terminal.getSelection(), "scroll")
        // The old editable selection was cleared, so typing must not replace alpha.
        terminal.send(txt: "X\u{1d}")
        try require { (try? String(contentsOf: result, encoding: .utf8)) == "echo alphaX beta gamma" }

        for (clicks, extraRows, expected) in [
            (1, 0, "git push --fX"), (1, 2, "git push --fX"),
            (2, 0, "git push X"), (2, 2, "git push X"),
        ] {
            let text = "git push --force-with-lease"
            let row = try prepareInput(text)
            let screen = terminal.terminalStateSnapshot()
            XCTAssertGreaterThan(screen.viewportRow, 0)
            XCTAssertEqual(row, terminal.terminalDimensions.rows - 1)
            let below = terminal.terminalDimensions.rows + extraRows
            terminal.mouseDown(with: try event(.leftMouseDown, column: text.count + 5, row: row, clicks: clicks))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: 14, row: row, clicks: 0))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: 14, row: below, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: 14, row: below, clicks: 0))
            XCTAssertTrue(waitUntil { !terminal.selectionActive })
            terminal.send(txt: "X\u{1d}")
            XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == expected })
        }

        // Existing blank rows below the input remain a normal terminal selection.
        try interruptInput()
        terminal.send(txt: "clear\n")
        XCTAssertTrue(waitUntil { terminal.terminalStateSnapshot().cursor.row == 0 })
        let blankRow = try prepareInput("git push --force-with-lease")
        XCTAssertLessThan(blankRow + 1, terminal.terminalDimensions.rows)
        terminal.mouseDown(with: try event(.leftMouseDown, column: 30, row: blankRow, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 14, row: blankRow + 1, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 14, row: blankRow + 1, clicks: 0))
        XCTAssertTrue(terminal.selectionActive)
        terminal.send(txt: "X\u{1d}")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: result, encoding: .utf8)) == "git push --force-with-leaseX" })

    }

    func testClearingShellSelectionReturnsSuccess() throws {
        let script = """
        source "$1"
        _fleck_read_distance() { REPLY=0; }
        for BUFFER in 'cd abc' $'cd\\nabc' $'cd\\tabc' ''; do
          CURSOR=$#BUFFER
          original_cursor=$CURSOR
          REGION_ACTIVE=1
          warp-select-mouse
          result=$?
          (( result == 0 && REGION_ACTIVE == 0 && CURSOR == original_cursor )) || exit 1
        done
        """
        let selection = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/zsh/selection.zsh").standardizedFileURL
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-f", "-c", script, "fleck-test", selection.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    @MainActor
    func testDragWithZeroClickCountOnRelease() throws {
        _ = NSApplication.shared
        let input = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: input) }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let terminal = FleckTerminalView(frame: window.contentView!.bounds)
        window.contentView = terminal
        terminal.captureTerminalReference()
        terminal.startProcess(
            executable: "/bin/sh",
            args: ["-c", "stty raw -echo; printf '\\033[2J\\033[H\\033[?25hold output\\r\\n> \\033]7770;prompt\\007cd ~/Documents/GitHub/Shell'; cat > \"$1\"", "fleck-test", input.path]
        )
        defer { terminal.process.terminate() }

        func waitUntil(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(5)
            while !condition(), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            return condition()
        }
        XCTAssertTrue(waitUntil { terminal.isAtPrompt && FileManager.default.fileExists(atPath: input.path) })
        let size = try XCTUnwrap(terminal.cellSize)
        func event(_ type: NSEvent.EventType, column: Int, clicks: Int, row: Int = 1) throws -> NSEvent {
            let point = NSPoint(x: (CGFloat(column) + 0.2) * size.width,
                                y: terminal.bounds.height - size.height * (CGFloat(row) + 0.5))
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: terminal.convert(point, to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            ))
        }
        var expected = ""
        for (anchor, caret, first, last) in [(17, 23, 15, 21), (23, 17, 21, 15),
                                              (0, 34, 0, 32), (34, 0, 32, 0), (0, 1, 0, 0)] {
            terminal.mouseDown(with: try event(.leftMouseDown, column: anchor, clicks: 1))
            terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret, clicks: 0))
            terminal.mouseUp(with: try event(.leftMouseUp, column: caret, clicks: 0))
            expected += "\u{1b}[7773~0;0;\u{1b}[7773~\(first);\(last);"
            XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })
        }
        // Output selections clear the old editing range without becoming a new one.
        for (anchor, caret, startRow, clicks) in [(34, 0, 1, 1), (0, 6, 0, 1), (1, 1, 0, 2), (1, 1, 0, 3)] {
            terminal.mouseDown(with: try event(.leftMouseDown, column: anchor, clicks: clicks, row: startRow))
            if anchor != caret {
                terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret, clicks: 0, row: 0))
            }
            terminal.mouseUp(with: try event(.leftMouseUp, column: caret, clicks: 0, row: 0))
            expected += "\u{1b}[7773~0;0;"
            XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })
            XCTAssertTrue(terminal.selectionActive)
        }

        terminal.mouseDown(with: try event(.leftMouseDown, column: 17, clicks: 2))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 1, clicks: 0, row: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 1, clicks: 0, row: 0))
        expected += "\u{1b}[7773~0;0;"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })
        XCTAssertTrue(terminal.getSelection()?.contains("output") == true)

        let columns = terminal.terminalDimensions.cols
        let rows = terminal.terminalDimensions.rows
        let longInput = String(repeating: "a", count: columns * 2 + 12)
        terminal.feed(text: "\u{1b}[2J\u{1b}[H> \u{1b}]7770;prompt\u{7}" + longInput)
        // Selection must still work when the caret has moved back into an earlier row.
        terminal.feed(text: "\u{1b}[1;5H")
        for (anchorCol, anchorRow, caretCol, caretRow, first, last, clicks) in [
            (columns - 4, 0, 8, 1, columns - 6, columns + 6, 1),
            (8, 1, columns - 4, 0, columns + 6, columns - 6, 1),
            (2, 1, 8, 2, columns, columns * 2 + 6, 1),
            (4, 1, 4, 1, 0, columns * 2 + 12, 2),
            (0, 0, 20, 2, 0, columns * 2 + 18, 1),
        ] {
            terminal.mouseDown(with: try event(.leftMouseDown, column: anchorCol, clicks: clicks, row: anchorRow))
            if clicks == 1 {
                terminal.mouseDragged(with: try event(.leftMouseDragged, column: caretCol, clicks: 0, row: caretRow))
            }
            terminal.mouseUp(with: try event(.leftMouseUp, column: caretCol, clicks: 0, row: caretRow))
            expected += "\u{1b}[7773~0;0;\u{1b}[7773~\(first);\(last);"
            XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })
        }

        // A wide character at the margin wraps without adding a character to BUFFER.
        terminal.feed(text: "\u{1b}[2J\u{1b}[H> \u{1b}]7770;prompt\u{7}"
                      + String(repeating: "a", count: columns - 3) + "日abc")
        terminal.mouseDown(with: try event(.leftMouseDown, column: columns - 3, clicks: 1, row: 0))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 3, clicks: 0, row: 1))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 3, clicks: 0, row: 1))
        expected += "\u{1b}[7773~0;0;\u{1b}[7773~\(columns - 5);\(columns - 1);"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })

        // Typing at the bottom scrolls the prompt, but keeps its buffer position.
        terminal.feed(text: "\u{1b}[2J\u{1b}[\(rows);1H> \u{1b}]7770;prompt\u{7}" + longInput)
        terminal.mouseDown(with: try event(.leftMouseDown, column: columns - 4, clicks: 1, row: rows - 3))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 8, clicks: 0, row: rows - 2))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 8, clicks: 0, row: rows - 2))
        expected += "\u{1b}[7773~0;0;\u{1b}[7773~\(columns - 6);\(columns + 6);"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })

        // Scrolling during a drag keeps the anchor attached to its buffer row.
        terminal.mouseDown(with: try event(.leftMouseDown, column: columns - 4, clicks: 1, row: rows - 3))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 8, clicks: 0, row: rows - 2))
        let oldTop = terminal.terminalStateSnapshot().viewportRow
        terminal.scrollUp(lines: 1)
        XCTAssertTrue(waitUntil { terminal.terminalStateSnapshot().viewportRow == oldTop - 1 })
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 8, clicks: 0, row: rows - 1))
        terminal.mouseUp(with: try event(.leftMouseUp, column: 8, clicks: 0, row: rows - 1))
        expected += "\u{1b}[7773~0;0;\u{1b}[7773~\(columns - 6);\(columns + 6);"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })

        // Holding above the window auto-scrolls into output without editing input.
        terminal.scrollDown(lines: 10000)
        terminal.mouseDown(with: try event(.leftMouseDown, column: 8, clicks: 1, row: rows - 2))
        let beforeAutoScroll = terminal.terminalStateSnapshot().viewportRow
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: 1, clicks: 0, row: -3))
        XCTAssertTrue(waitUntil { terminal.terminalStateSnapshot().viewportRow < beforeAutoScroll })
        terminal.mouseUp(with: try event(.leftMouseUp, column: 1, clicks: 0, row: -3))
        expected += "\u{1b}[7773~0;0;"
        XCTAssertTrue(waitUntil { (try? String(contentsOf: input, encoding: .utf8)) == expected })
        XCTAssertTrue(terminal.selectionActive)
        XCTAssertFalse(terminal.getSelection()?.isEmpty ?? true)
    }
}
