import AppKit
import XCTest
@testable import Brisa

final class CompletionPopupTests: XCTestCase {
    @MainActor
    func testRealZshCandidatesAndInsertion() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for name in ["alpha-one", "alpha-two", "build", "dist", "docs", "dir with space", "percent%;name", "日本"] {
            try FileManager.default.createDirectory(at: directory.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("docs/chapter"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("docs/chapter/deeper"), withIntermediateDirectories: true)
        try Data().write(to: directory.appendingPathComponent("docs/chapter/readme.txt"))
        try Data().write(to: directory.appendingPathComponent("do-file"))
        try Data().write(to: directory.appendingPathComponent("note -- keep.txt"))
        let result = directory.appendingPathComponent("capture")
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/zsh").standardizedFileURL
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let terminal = BrisaTerminalView(frame: window.contentView!.bounds)
        window.contentView = terminal
        XCTAssertTrue(window.makeFirstResponder(terminal))
        terminal.captureTerminalReference()
        terminal.startProcess(executable: "/bin/zsh", args: ["-dfi"], environment: [
            "TERM=xterm-256color", "PATH=/usr/bin:/bin", "LC_ALL=en_US.UTF-8", "ZDOTDIR=\(directory.path)",
            "BRISA_TEST_ZSH=\(scripts.path)", "BRISA_TEST_DIRECTORY=\(directory.path)",
            "BRISA_TEST_RESULT=\(result.path)",
        ])
        defer { terminal.dismissCompletions(); terminal.process.terminate() }
        terminal.send(txt: """
        bindkey -e
        source "$BRISA_TEST_ZSH/vendor/zsh-autosuggestions/zsh-autosuggestions.zsh"
        source "$BRISA_TEST_ZSH/selection.zsh"
        source "$BRISA_TEST_ZSH/vendor/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
        source "$BRISA_TEST_ZSH/markers.zsh"
        source "$BRISA_TEST_ZSH/../shell/localization.zsh"
        source "$BRISA_TEST_ZSH/completion.zsh"
        source "$BRISA_TEST_ZSH/completion-popup.zsh"
        _brisa_test_descriptions() { local -a values=(alpha beta alpine) descriptions=('alpha -- First 50%; value' 'beta -- Second' 'alpine -- Mountain'); compadd -ld descriptions -- "${values[@]}"; }
        compdef _brisa_test_descriptions fleck-test
        PS1='> '; PS2='CONT> '; _brisa_marker_precmd; _zsh_autosuggest_start
        capture() { print -rn -- "$BUFFER" > "$BRISA_TEST_RESULT"; }; zle -N capture; bindkey '^]' capture
        cd "$BRISA_TEST_DIRECTORY"; print -rn ready > "$BRISA_TEST_RESULT"

        """)
        func waitUntil(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(5)
            while !condition(), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            return condition()
        }
        func buffer() -> String? { try? String(contentsOf: result, encoding: .utf8) }
        XCTAssertTrue(waitUntil { buffer() == "ready" && terminal.isAtPrompt && terminal.terminalStateSnapshot().bracketedPasteMode })
        func prepare(_ text: String, cursor: Int? = nil) throws {
            terminal.dismissCompletions()
            try? FileManager.default.removeItem(at: result)
            terminal.send(txt: "\u{3}\u{1b}[200~" + text + "\u{1b}[201~")
            if let cursor {
                terminal.send(txt: "\u{1b}[7776~\(cursor);")
            }
            terminal.send(txt: "\u{1d}")
            XCTAssertTrue(waitUntil { buffer() == text && terminal.shellInputSnapshot == text },
                          terminal.terminalStateSnapshot().visibleRows.map(\.text).joined(separator: "\n"))
        }
        func key(_ code: UInt16) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
            XCTAssertTrue(terminal.handleCompletionKey(event))
        }
        func edit(_ text: String, code: UInt16 = 0) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
            XCTAssertFalse(terminal.handleCompletionKey(event))
            terminal.send(txt: text)
        }
        func tabPopup() {
            terminal.requestCompletions(fromTab: true)
            XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible })
        }
        func request() {
            terminal.requestCompletions()
            XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible })
        }
        func accept(_ label: String) throws {
            let index = try XCTUnwrap(terminal.completionCandidates.firstIndex { $0.label == label },
                                     terminal.completionCandidates.map(\.label).joined(separator: ", "))
            for _ in 0..<index { try key(125) }
            try key(48)
            XCTAssertTrue(waitUntil { !terminal.completionPopupIsUpdating })
            terminal.send(txt: "\u{1d}")
        }

        // Physical Tab uses zsh's native match passes, without printing a list.
        try prepare("cd d")
        let beforeTab = terminal.terminalStateSnapshot()
        terminal.requestCompletions(fromTab: true)
        XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible })
        XCTAssertEqual(Set(terminal.completionCandidates.map(\.label)), Set(["dist/", "docs/", "dir with space/"]))
        XCTAssertTrue(terminal.completionCandidates.allSatisfy { $0.kind == .directory && $0.detail.isEmpty })
        XCTAssertEqual(terminal.terminalStateSnapshot().visibleRows.map(\.text), beforeTab.visibleRows.map(\.text))
        try key(53)
        terminal.requestCompletions(fromTab: true)
        XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible })
        try accept("docs/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/" })

        try prepare("cd do")
        terminal.requestCompletions(fromTab: true)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        try prepare("cd alp")
        terminal.requestCompletions(fromTab: true)
        XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible })
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd alpha-" }, buffer() ?? "No capture")
        try accept("alpha-two/")
        XCTAssertTrue(waitUntil { buffer() == "cd alpha-two/" }, buffer() ?? "No capture")

        try prepare("cd no-such-directory")
        terminal.requestCompletions(fromTab: true)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd no-such-directory" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        // Narrowing the open list never auto-inserts the sole remaining match.
        try prepare("cd d")
        tabPopup()
        try edit("o")
        XCTAssertTrue(waitUntil { terminal.completionCandidates.map(\.label) == ["docs/"] })
        XCTAssertTrue(terminal.completionPopupIsVisible)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd do" })
        try edit("\u{7f}", code: 51)
        XCTAssertTrue(waitUntil { terminal.completionCandidates.contains { $0.label == "dist/" } })
        XCTAssertTrue(terminal.completionCandidates.contains { $0.label == "docs/" })
        try accept("docs/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/" })

        // Empty lists stay open; rapid Backspaces restore only the newest results.
        try prepare("cd d")
        tabPopup()
        for _ in 0..<4 { try edit("z") }
        XCTAssertTrue(waitUntil { terminal.completionCandidates.isEmpty && terminal.completionPopupIsVisible && !terminal.completionPopupIsUpdating })
        for _ in 0..<4 { try edit("\u{7f}", code: 51) }
        XCTAssertTrue(waitUntil { terminal.completionCandidates.contains { $0.label == "dist/" } })
        XCTAssertTrue(terminal.completionPopupIsVisible)
        try key(53)

        // Tab pressed before the refresh delay accepts the NEW match.
        try prepare("cd d")
        tabPopup()
        try edit("o")
        try key(48)
        XCTAssertTrue(waitUntil { terminal.shellInputSnapshot == "cd docs/" })
        XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible && !terminal.completionPopupIsUpdating })

        try prepare("cd ")
        tabPopup()
        try edit("d")
        try key(125)
        try key(48)
        XCTAssertTrue(waitUntil { terminal.shellInputSnapshot == "cd dist/" })
        XCTAssertTrue(waitUntil { terminal.completionPopupIsVisible && !terminal.completionPopupIsUpdating })

        try prepare("cd d")
        tabPopup()
        try edit("o")
        try key(53)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        XCTAssertFalse(terminal.completionPopupIsVisible)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd do" })

        // Space in a new argument closes the popup; space inside quotes does not.
        try prepare("cd d")
        tabPopup()
        try edit(" ", code: 49)
        XCTAssertTrue(waitUntil { !terminal.completionPopupIsVisible })
        try prepare("cd 'dir")
        request()
        try edit(" ", code: 49)
        XCTAssertTrue(waitUntil { terminal.completionCandidates.contains { $0.label == "dir with space/" } })
        XCTAssertTrue(terminal.completionPopupIsVisible)
        try key(53)

        // Accept directories repeatedly without reopening the popup.
        try prepare("cd d")
        tabPopup()
        try accept("docs/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/" })
        XCTAssertTrue(terminal.completionPopupIsVisible)
        XCTAssertEqual(terminal.completionCandidates.map(\.label), ["docs/chapter/"])
        try accept("docs/chapter/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/chapter/" })
        XCTAssertEqual(terminal.completionCandidates.map(\.label), ["docs/chapter/deeper/"])
        try key(53)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/chapter/" })

        try prepare("cat do")
        request()
        try accept("docs/")
        try accept("docs/chapter/")
        XCTAssertTrue(terminal.completionCandidates.contains { $0.label == "docs/chapter/readme.txt" && !$0.isDirectory })
        try accept("docs/chapter/readme.txt")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "cat docs/chapter/readme.txt" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        try prepare("cd di")
        request()
        try accept("dir with space/")
        XCTAssertTrue(terminal.completionPopupIsVisible)
        XCTAssertTrue(terminal.completionCandidates.isEmpty)
        try key(53)

        try prepare("cd d")
        let beforeRequest = terminal.terminalStateSnapshot()
        request()
        XCTAssertEqual(terminal.terminalStateSnapshot().cursor, beforeRequest.cursor)
        XCTAssertEqual(terminal.terminalStateSnapshot().visibleRows.map(\.text), beforeRequest.visibleRows.map(\.text))
        try key(126)
        try key(125)
        let labels = terminal.completionCandidates.map(\.label)
        XCTAssertTrue(labels.contains("docs/"), labels.description)
        XCTAssertTrue(labels.contains("dist/"), labels.description)
        XCTAssertTrue(labels.contains("build/"), labels.description)
        XCTAssertFalse(labels.contains("do-file"))
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd d" })
        try accept("dist/")
        XCTAssertTrue(waitUntil { buffer() == "cd dist/" }, buffer() ?? "No capture")

        terminal.dismissCompletions()
        terminal.send(txt: "\u{1f}\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd d" })

        try prepare("cd d")
        request()
        try key(53)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd d" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        try prepare("cd d")
        request()
        try accept("build/")
        XCTAssertTrue(waitUntil { buffer() == "cd build/" }, buffer() ?? "No capture")

        try prepare("cd do && echo keep", cursor: 5)
        request()
        try accept("docs/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/ && echo keep" }, buffer() ?? "No capture")

        try prepare("cd 'dir'")
        request()
        try accept("dir with space/")
        XCTAssertTrue(waitUntil { buffer() == "cd 'dir with space/'" }, buffer() ?? "No capture")
        XCTAssertTrue(terminal.completionPopupIsVisible)
        XCTAssertTrue(terminal.completionCandidates.isEmpty)

        try prepare("cd per")
        request()
        try accept("percent%;name/")
        XCTAssertTrue(waitUntil { buffer() == "cd percent%\\;name/" }, buffer() ?? "No capture")

        try prepare("cd docs/ch")
        request()
        try accept("docs/chapter/")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/chapter/" }, buffer() ?? "No capture")

        try prepare("cd 日")
        request()
        try accept("日本/")
        XCTAssertTrue(waitUntil { buffer() == "cd 日本/" }, buffer() ?? "No capture")

        // Ordinary Tab remains zsh completion when the native popup is closed.
        try prepare("cd docs/ch")
        terminal.send(txt: "\t\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/chapter/" })

        try prepare("ec")
        request()
        try accept("echo")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "echo" }, buffer() ?? "No capture")

        try prepare("cat do-")
        request()
        try accept("do-file")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "cat do-file" }, buffer() ?? "No capture")

        try prepare("cd no-such-directory")
        request()
        XCTAssertTrue(terminal.completionCandidates.isEmpty)
        try key(53)

        try prepare("cd d")
        terminal.requestCompletions()
        terminal.dismissCompletions()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertFalse(terminal.completionPopupIsVisible)

        try prepare("cd do")
        request()
        // ZLE rejects a stale insertion even if the buffer changed without a UI key event.
        terminal.send(txt: "x\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd dox" })
        try accept("docs/")
        XCTAssertTrue(waitUntil { buffer() == "cd dox" })

        terminal.dismissCompletions()
        let ghostState = directory.appendingPathComponent("ghost")
        terminal.send(txt: """
        \u{3}zmodload zsh/parameter; print -s -- 'cd docs/'; _brisa_test_ghost() { print -rl -- "$POSTDISPLAY" "${region_highlight[@]}" > "$BRISA_TEST_DIRECTORY/ghost"; }; zle -N _brisa_test_ghost; bindkey '^Xg' _brisa_test_ghost; print -rn ready > "$BRISA_TEST_RESULT"

        """)
        XCTAssertTrue(waitUntil { buffer() == "ready" })
        terminal.send(txt: "cd d")
        XCTAssertTrue(waitUntil {
            let screen = terminal.terminalStateSnapshot()
            return screen.visibleRows.contains { $0.row == screen.cursor.row && $0.text.hasSuffix("cd docs/") }
        })
        terminal.send(txt: "\u{18}g")
        XCTAssertTrue(waitUntil { (try? String(contentsOf: ghostState, encoding: .utf8))?.contains("4 8 fg=8") == true })
        try FileManager.default.removeItem(at: ghostState)
        request()
        terminal.send(txt: "\u{18}g")
        XCTAssertTrue(waitUntil {
            let state = try? String(contentsOf: ghostState, encoding: .utf8)
            return state?.hasPrefix("ocs/\n") == true && state?.contains("4 8 fg=8") == true
        })
        try key(53)

        // The setting takes effect immediately and the shortcut lists native choices.
        try prepare("cd d")
        request()
        terminal.completionStyle = "terminal"
        XCTAssertFalse(terminal.completionPopupIsVisible)
        XCTAssertFalse(terminal.requestCompletions(fromTab: true))
        XCTAssertTrue(terminal.requestCompletions())
        XCTAssertTrue(waitUntil {
            terminal.terminalStateSnapshot().visibleRows.contains { $0.text.contains("dist") && $0.text.contains("docs") }
        })
        try? FileManager.default.removeItem(at: result)
        terminal.send(txt: "\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd d" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        try prepare("cd do")
        XCTAssertFalse(terminal.requestCompletions(fromTab: true))
        terminal.send(txt: "\t\u{1d}")
        XCTAssertTrue(waitUntil { buffer() == "cd docs/" })
        XCTAssertFalse(terminal.completionPopupIsVisible)

        terminal.completionStyle = "popup"
        try prepare("cd d")
        terminal.requestCompletions()
        terminal.completionStyle = "terminal"
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertFalse(terminal.completionPopupIsVisible)
        terminal.completionStyle = "popup"
        tabPopup()
        XCTAssertTrue(terminal.completionPopupIsVisible)
        try key(53)

        // Descriptions must stay aligned after filtering and never enter BUFFER.
        try prepare("fleck-test al")
        request()
        let described = terminal.completionCandidates
        XCTAssertEqual(described.map(\.label), ["alpha", "alpine"])
        XCTAssertEqual(described.map(\.detail), ["First 50%; value", "Mountain"])
        XCTAssertTrue(described.allSatisfy { $0.kind == .other })
        try accept("alpine")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "fleck-test alpine" }, buffer() ?? "No capture")

        // A file name containing the description separator is still a file name.
        try prepare("cat note")
        request()
        XCTAssertEqual(terminal.completionCandidates.map(\.label), ["note -- keep.txt"])
        XCTAssertEqual(terminal.completionCandidates.first?.kind, .file)
        XCTAssertEqual(terminal.completionCandidates.first?.detail, "")
        try accept("note -- keep.txt")
        XCTAssertTrue(waitUntil { buffer()?.contains("keep.txt") == true })

        try prepare("git sta")
        request()
        let status = try XCTUnwrap(terminal.completionCandidates.first { $0.label == "status" })
        XCTAssertEqual(status.kind, .other)
        XCTAssertFalse(status.detail.isEmpty)
        try accept("status")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "git status" }, buffer() ?? "No capture")

        try prepare("git --")
        request()
        let version = try XCTUnwrap(terminal.completionCandidates.first { $0.label == "--version" })
        XCTAssertEqual(version.kind, .option)
        XCTAssertFalse(version.detail.isEmpty)
        try accept("--version")
        XCTAssertTrue(waitUntil { buffer()?.trimmingCharacters(in: .whitespaces) == "git --version" })
    }
}
