import AppKit
import XCTest
@testable import Brisa

@MainActor
final class MouseSelectionStateTests: XCTestCase {
    private struct EditorState {
        let buffer: String
        let cursor: Int
        let mark: Int
        let regionIsActive: Bool
    }

    private var terminal: BrisaTerminalView!
    private var window: NSWindow!
    private var stateFile: URL!

    override func setUp() async throws {
        _ = NSApplication.shared
        stateFile = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/zsh").standardizedFileURL
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 260),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        terminal = BrisaTerminalView(frame: window.contentView!.bounds)
        window.contentView = terminal
        XCTAssertTrue(window.makeFirstResponder(terminal))
        terminal.captureTerminalReference()
        terminal.startProcess(executable: "/bin/zsh", args: ["-dfi"], environment: [
            "TERM=xterm-256color", "PATH=/usr/bin:/bin", "LC_ALL=en_US.UTF-8",
            "BRISA_TEST_ZSH=\(scripts.path)", "BRISA_TEST_STATE=\(stateFile.path)",
        ])
        terminal.send(txt: """
        bindkey -e
        source "$BRISA_TEST_ZSH/vendor/zsh-autosuggestions/zsh-autosuggestions.zsh"
        ZSH_AUTOSUGGEST_IGNORE_WIDGETS+=('_warp_original_*')
        source "$BRISA_TEST_ZSH/selection.zsh"
        source "$BRISA_TEST_ZSH/vendor/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
        source "$BRISA_TEST_ZSH/markers.zsh"
        orig-test-editor-state() { builtin printf '%s\\0%s\\0%s\\0%s\\0' "$BUFFER" "$CURSOR" "$MARK" "$REGION_ACTIVE" > "$BRISA_TEST_STATE"; }
        autoload -Uz add-zle-hook-widget
        add-zle-hook-widget line-pre-redraw orig-test-editor-state
        _test_redraw() { zle reset-prompt; }; zle -N _test_redraw; bindkey '^[[7798~' _test_redraw
        _test_edit() { BUFFER+='!'; }; zle -N _test_edit; bindkey '^[[7797~' _test_edit
        PS1='> '; PS2='CONT> '; _brisa_marker_precmd; _zsh_autosuggest_start

        """)
        XCTAssertTrue(waitUntil { self.terminal.isAtPrompt && self.terminal.terminalStateSnapshot().bracketedPasteMode })
        terminal.send(txt: "echo hello world")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo hello world" && self.terminal.shellInputSnapshot == "echo hello world" })
    }

    override func tearDown() async throws {
        terminal?.process.terminate()
        window?.close()
        if let stateFile { try? FileManager.default.removeItem(at: stateFile) }
        terminal = nil
        window = nil
    }

    private func waitUntil(_ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        return condition()
    }

    private func state() -> EditorState? {
        guard let data = try? Data(contentsOf: stateFile) else { return nil }
        let fields = String(decoding: data, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false)
        guard fields.count == 5, fields[4].isEmpty,
              let cursor = Int(fields[1]), let mark = Int(fields[2]) else { return nil }
        return EditorState(buffer: String(fields[0]), cursor: cursor, mark: mark, regionIsActive: fields[3] == "1")
    }

    private func selectHello(backward: Bool = false) throws {
        let size = try XCTUnwrap(terminal.cellSize)
        let row = terminal.terminalStateSnapshot().cursor.row
        func event(_ type: NSEvent.EventType, column: Int, clicks: Int) throws -> NSEvent {
            let point = NSPoint(x: (CGFloat(column) + 0.2) * size.width,
                                y: terminal.bounds.height - (CGFloat(row) + 0.5) * size.height)
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: terminal.convert(point, to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: clicks, pressure: 1))
        }
        let anchor = backward ? 12 : 7
        let caret = backward ? 7 : 12
        terminal.mouseDown(with: try event(.leftMouseDown, column: anchor, clicks: 1))
        terminal.mouseDragged(with: try event(.leftMouseDragged, column: caret, clicks: 0))
        terminal.mouseUp(with: try event(.leftMouseUp, column: caret, clicks: 0))
        XCTAssertTrue(waitUntil { self.state()?.regionIsActive == true && !self.terminal.selectionActive })
    }

    func testBackwardDragKeepsCursorAndMarkDirection() throws {
        try selectHello(backward: true)
        let selected = try XCTUnwrap(state())
        XCTAssertEqual(selected.cursor, 5)
        XCTAssertEqual(selected.mark, 10)
        XCTAssertEqual(selected.buffer, "echo hello world")
        terminal.send(txt: "X")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo X world" && self.state()?.regionIsActive == false })
    }

    func testMovingCaretCancelsMouseSelectionReplacement() throws {
        try selectHello()
        terminal.send(txt: "\u{5}")
        XCTAssertTrue(waitUntil { self.state()?.cursor == 16 && self.state()?.regionIsActive == false })
        terminal.send(txt: "!")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo hello world!" && self.state()?.regionIsActive == false })
    }

    func testPromptRedrawPreservesKeyboardSelectionReplacement() {
        terminal.send(txt: String(repeating: "\u{1b}[1;2D", count: 5))
        XCTAssertTrue(waitUntil { self.state()?.regionIsActive == true && self.state()?.cursor == 11 && self.state()?.mark == 16 })
        terminal.send(txt: "\u{1b}[7798~X")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo hello X" && self.state()?.regionIsActive == false })
    }

    func testBufferEditingWidgetInvalidatesOldSelection() throws {
        try selectHello()
        terminal.send(txt: "\u{1b}[7797~X")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo helloX world!" && self.state()?.regionIsActive == false })
    }

    func testPromptRedrawPreservesMouseSelectionDeletion() throws {
        try selectHello()
        terminal.send(txt: "\u{1b}[7798~\u{7f}")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo  world" && self.state()?.regionIsActive == false })
    }

    func testPromptRedrawPreservesPastedReplacement() throws {
        try selectHello()
        terminal.send(txt: "\u{1b}[7798~\u{1b}[200~X\u{1b}[201~")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo X world" && self.state()?.regionIsActive == false })
    }

    func testPromptRedrawPreservesMouseSelectionReplacement() throws {
        try selectHello()
        terminal.send(txt: "\u{1b}[7798~X")
        XCTAssertTrue(waitUntil { self.state()?.buffer == "echo X world" && self.state()?.regionIsActive == false },
                      "Input after redraw: \(state()?.buffer ?? "unavailable")")
    }
}
