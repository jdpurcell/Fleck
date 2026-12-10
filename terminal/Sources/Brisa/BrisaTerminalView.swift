import AppKit
import SwiftTerm

final class BrisaTerminalView: LocalProcessTerminalView {
    nonisolated static let shellIntegrationCode = 7770
    nonisolated private static let commandTextLimit = 120
    nonisolated private static let interruptedStatuses: Set<Int> = [130, 146, 147, 148]
    nonisolated private static let screenClearingCommands: Set<String> = ["clear", "reset"]
    private static let tokenSeparators = Set(" \t\"'`<>|;=")
    private static let failedRangeLimit = 200
    nonisolated private static let commandRecordLimit = 500

    private struct ShellState {
        var fullScreenProgramIsRunning = false
        var commandIsRunning = false
        var isAtPrompt = false
        var runningCommand = ""
        var promptStart: (col: Int, row: Int, scrollRow: Int, columns: Int)?
        var continuationStarts: [Int: Int] = [:]
        var inputScalars: [Unicode.Scalar]?
        var clipboardReadIsAllowed = false
        var pendingFullCommand: String?
        var commands: [CommandRecord] = []
    }

    struct CommandRecord {
        let row: Int
        let shownText: String
        let fullText: String?
        weak var prompt: BufferLine?
    }

    private struct ViewportSnapshot {
        let topRow: Int
        let trimmedLines: Int
        let rows: Int
        let cols: Int
        let cursor: (x: Int, y: Int)
        let mouseIsReported: Bool
    }

    private let stateLock = NSLock()
    nonisolated(unsafe) private var state = ShellState()
    nonisolated(unsafe) private var terminalReference: Terminal?

    private struct FailedOutputAnchor {
        weak var prompt: BufferLine?
        var generation: UInt64
    }
    private var failedOutputAnchors: [FailedOutputAnchor] = []
    private var failureColumns = 0
    private var lastTrimmedLines = 0

    var completionStyle = "popup" {
        didSet {
            if completionStyle != oldValue { dismissCompletions() }
        }
    }
    var clickMovesCursor = true
    var confirmsRiskyPaste = true
    var onCommandStarted: (() -> Void)?
    var onCommandFinished: ((_ command: String, _ exitStatus: Int, _ seconds: Int) -> Void)?
    var onFocusRequest: (() -> Void)?
    var onPrompt: (() -> Void)?
    var onOpenPathRequest: ((String) -> Void)?
    var onViewportChange: (() -> Void)?
    var onDidPaste: (() -> Void)?
    var onContextMenuRequest: ((NSMenu) -> Void)?
    var onOpenLinkRequest: ((String) -> Void)?
    var onRunCommandRequest: ((String) -> Void)?
    var supportsShellCursorMoves = true

    private let completionPopup = CompletionPopup()
    private var completionRequest = 0
    private var pendingCompletions: [CompletionCandidate] = []
    private var completionResponseStarted = false
    private var isWaitingForCompletions = false
    private var completionFromTab = false
    private var completionRefreshWork: DispatchWorkItem?
    private var completionIsRefreshing = false
    private var completionAcceptWhenReady = false
    private var completionPendingMove = 0
    var completionPopupIsVisible: Bool { completionPopup.isVisible }
    var completionPopupIsUpdating: Bool { completionPopup.isUpdating }
    var completionCandidates: [CompletionCandidate] { pendingCompletions }

    private var accessibleLinesCache: (lines: [String], firstRow: Int, time: TimeInterval)?
    private var accessibilityChangeIsScheduled = false

    nonisolated var clipboardReadIsAllowed: Bool {
        get { withState { $0.clipboardReadIsAllowed } }
        set { withState { $0.clipboardReadIsAllowed = newValue } }
    }

    nonisolated var lastCommand: CommandRecord? { withState { $0.commands.last } }
    nonisolated var shellInputSnapshot: String? {
        withState { $0.inputScalars.map { String(String.UnicodeScalarView($0)) } }
    }

    private var mouseDownEvent: NSEvent?
    private var mouseDownTrimmedLines: Int?
    private var mouseDownViewportTopRow: Int?
    private var mouseDownSelectsAllShellInput = false
    private var mouseDownExtendsShellSelection = false
    private var mouseDownTokenRange: (start: Position, end: Position)?
    // Editing accepted continuation lines can move the input before the third click.
    private var lastDoubleClickSelectedShellInput = false
    private var wasFocusedOnMouseDown = false

    nonisolated private func withState<Value>(_ body: (inout ShellState) -> Value) -> Value {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body(&state)
    }

    nonisolated var fullScreenProgramIsRunning: Bool { withState { $0.fullScreenProgramIsRunning } }
    nonisolated var commandIsRunning: Bool { withState { $0.commandIsRunning } }
    nonisolated var runningCommand: String { withState { $0.runningCommand } }
    nonisolated var isAtPrompt: Bool {
        withState { $0.isAtPrompt && !$0.commandIsRunning && !$0.fullScreenProgramIsRunning }
    }

    private func readTerminal<Value>(_ body: (Terminal) -> Value) -> Value? {
        guard let terminal = terminalReference else { return nil }
        return terminal.terminalLock.withLock { body(terminal) }
    }

    private func viewportSnapshot() -> ViewportSnapshot? {
        readTerminal { terminal in
            ViewportSnapshot(
                topRow: terminal.buffer.yDisp,
                trimmedLines: terminal.buffer.totalLinesTrimmed,
                rows: terminal.rows,
                cols: terminal.cols,
                cursor: terminal.getCursorLocation(),
                mouseIsReported: terminal.mouseMode != .off
            )
        }
    }

    var cellSize: CGSize? {
        guard let terminal = terminalReference,
              let pixels = cellSizeInPixels(source: terminal),
              let scale = window?.backingScaleFactor,
              pixels.width > 0, pixels.height > 0 else { return nil }
        return CGSize(width: CGFloat(pixels.width) / scale, height: CGFloat(pixels.height) / scale)
    }

    func captureTerminalReference() {
        feed(text: "\u{1b}[?25l\u{1b}[?25h")
    }

    nonisolated private func adopt(_ source: Terminal) {
        guard terminalReference !== source else { return }
        terminalReference = source
        source.registerOscHandler(code: BrisaTerminalView.shellIntegrationCode) { [weak self] payload in
            if payload.starts(with: "input;".utf8) {
                guard payload.count <= 65_536 else {
                    self?.handleShellIntegration("input-invalid")
                    return
                }
                self?.handleShellIntegration(String(decoding: payload, as: UTF8.self))
                return
            }
            self?.handleShellIntegration(String(decoding: payload.prefix(4096), as: UTF8.self))
        }
        source.registerOscHandler(code: 52) { [weak self] payload in
            guard payload.count <= BrisaTerminalView.clipboardPayloadLimit else { return }
            self?.handleClipboardRequest(Array(payload))
        }
    }

    nonisolated private static let clipboardPayloadLimit = 4_000_000

    nonisolated private func handleClipboardRequest(_ payload: [UInt8]) {
        guard let separator = payload.firstIndex(of: UInt8(ascii: ";")) else { return }
        let body = payload[(separator + 1)...]
        if body.elementsEqual([UInt8(ascii: "?")]) {
            guard clipboardReadIsAllowed else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let text = NSPasteboard.general.string(forType: .string) else { return }
                let encoded = Data(text.utf8).base64EncodedString()
                self.send(Array("\u{1b}]52;c;\(encoded)\u{1b}\\".utf8))
            }
            return
        }
        guard let data = Data(base64Encoded: Data(body), options: .ignoreUnknownCharacters),
              let text = String(data: data, encoding: .utf8) else { return }
        DispatchQueue.main.async {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    nonisolated private static func sanitizedFullCommand(_ text: String) -> String? {
        let hasControls = text.unicodeScalars.contains { scalar in
            scalar.value < 0x20 || scalar.value == 0x7f || (0x80...0x9f).contains(scalar.value)
                || (0x202a...0x202e).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        }
        return hasControls || text.isEmpty ? nil : text
    }

    nonisolated private static func sanitized(_ text: String) -> String {
        let cleaned = text.unicodeScalars.filter { scalar in
            scalar.value >= 0x20 && scalar.value != 0x7f
                && !(0x80...0x9f).contains(scalar.value)
                && !(0x202a...0x202e).contains(scalar.value)
                && !(0x2066...0x2069).contains(scalar.value)
        }
        return String(String(String.UnicodeScalarView(cleaned)).prefix(commandTextLimit))
    }

    nonisolated private func handleShellIntegration(_ message: String) {
        let parts = message.split(separator: ";", maxSplits: 2, omittingEmptySubsequences: false)
        guard let kind = parts.first else { return }

        switch kind {
        case "completion-begin", "completion-item", "completion-end", "completion-cancel":
            DispatchQueue.main.async { [weak self] in self?.receiveCompletions(message) }
        case "input":
            let input = String(message.dropFirst("input;".count)).removingPercentEncoding
            withState { $0.inputScalars = input.map { Array($0.unicodeScalars) } }
        case "input-invalid":
            withState { $0.inputScalars = nil }
        case "selection":
            // Keep ordinary terminal selection unless ZLE accepts the editable range.
            DispatchQueue.main.async { [weak self] in self?.selectNone() }
        case "continuation":
            if let terminal = terminalReference {
                let location = terminal.getCursorLocation()
                let row = terminal.buffer.yDisp + terminal.buffer.totalLinesTrimmed + location.y
                withState { $0.continuationStarts[row] = location.x }
            }
        case "prompt":
            let location = terminalReference?.getCursorLocation()
            let scrollRow = terminalReference.map { $0.buffer.yDisp + $0.buffer.totalLinesTrimmed }
            let columns = terminalReference?.cols
            withState { state in
                state.isAtPrompt = true
                state.commandIsRunning = false
                state.continuationStarts.removeAll()
                if let location, let scrollRow, let columns {
                    state.promptStart = (location.x, location.y, scrollRow + location.y, columns)
                }
            }
            Task { @MainActor [weak self] in
                self?.onPrompt?()
            }
        case "command":
            let rawCommand = message.split(separator: ";", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            let fullCommand = BrisaTerminalView.sanitizedFullCommand(rawCommand)
            withState { $0.pendingFullCommand = fullCommand }
        case "start":
            let rawCommand = message.split(separator: ";", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            let command = BrisaTerminalView.sanitized(rawCommand)
            let startRow = terminalReference.map { $0.buffer.yDisp + $0.getCursorLocation().y + $0.buffer.totalLinesTrimmed }
            withState { state in
                state.isAtPrompt = false
                state.commandIsRunning = true
                state.runningCommand = command
                if let startRow {
                    state.commands.append(CommandRecord(row: startRow, shownText: command, fullText: state.pendingFullCommand))
                    if state.commands.count > BrisaTerminalView.commandRecordLimit {
                        state.commands.removeFirst(state.commands.count - BrisaTerminalView.commandRecordLimit)
                    }
                }
                state.pendingFullCommand = nil
            }
            let firstWord = command.split(separator: " ").first.map(String.init) ?? ""
            Task { @MainActor [weak self] in
                if BrisaTerminalView.screenClearingCommands.contains(firstWord) {
                    self?.clearFailureMarks()
                }
                self?.onCommandStarted?()
            }
        case "end":
            guard parts.count == 3, let exitStatus = Int(parts[1]), let seconds = Int(parts[2]) else { return }
            let finished: String? = withState { state in
                guard state.commandIsRunning else { return nil }
                state.commandIsRunning = false
                return state.runningCommand
            }
            guard let command = finished else { return }
            let rowAfterOutput = terminalReference.map { $0.buffer.yDisp + $0.getCursorLocation().y }
            Task { @MainActor [weak self] in
                let failed = exitStatus != 0 && !BrisaTerminalView.interruptedStatuses.contains(exitStatus)
                self?.noteCommandOutput(failed: failed, rowAfterOutput: rowAfterOutput)
                self?.onCommandFinished?(command, exitStatus, max(0, seconds))
            }
        default:
            break
        }
    }

    private func noteCommandOutput(failed: Bool, rowAfterOutput: Int?) {
        guard failed, let rows = semanticCommandOutputRows() else { return }
        let captured = readTerminal { terminal -> (line: BufferLine, generation: UInt64, columns: Int)? in
            var last = rows.upperBound
            if let rowAfterOutput, rows.contains(rowAfterOutput - 1) { last = rowAfterOutput - 1 }
            while last >= rows.lowerBound, terminal.semanticRowKind(at: last) != nil { last -= 1 }
            guard last >= rows.lowerBound else { return nil }
            for row in stride(from: rows.lowerBound - 1, through: 0, by: -1) {
                if terminal.semanticPromptMarks(at: row).contains(where: { $0.kind == .initial }) {
                    guard let line = terminal.bufferLine(atRow: row) else { return nil }
                    return (line, line.generation, terminal.cols)
                }
            }
            return nil
        } ?? nil
        guard let captured else { return }
        failedOutputAnchors.removeAll { $0.prompt == nil || $0.prompt === captured.line }
        if failedOutputAnchors.isEmpty { failureColumns = captured.columns }
        failedOutputAnchors.append(FailedOutputAnchor(prompt: captured.line, generation: captured.generation))
        if failedOutputAnchors.count > BrisaTerminalView.failedRangeLimit {
            failedOutputAnchors.removeFirst(failedOutputAnchors.count - BrisaTerminalView.failedRangeLimit)
        }
    }

    func savedScrollback(maximumRows: Int = 3000) -> SavedScrollback? {
        guard !fullScreenProgramIsRunning else { return nil }
        // Refresh generations after a reflow before matching failure anchors.
        _ = failedRowsInViewport()
        let commands = withState { $0.commands }
        // Copy cells and shell annotations together: separate snapshots could
        // disagree if the render thread reflows the buffer between them.
        return readTerminal { terminal -> SavedScrollback? in
            guard !terminal.isCurrentBufferAlternate else { return nil }
            let buffer = terminal.buffer
            var count = 0
            while terminal.bufferLine(atRow: count) != nil { count += 1 }
            let first = max(0, count - maximumRows - terminal.rows)
            var rows: [TerminalContentRowSnapshot] = []
            var annotations: [Int: SavedScrollback.Annotations] = [:]
            var promptRow: Int?
            for row in first..<count {
                guard let line = terminal.bufferLine(atRow: row) else { break }
                let absolute = row + buffer.totalLinesTrimmed
                let marks = terminal.semanticPromptMarks(at: row)
                if marks.contains(where: { $0.kind == .initial }) { promptRow = absolute }
                let cells = (0..<min(terminal.cols, line.count)).map { column in
                    let cell = line[column]
                    return TerminalCellSnapshot(text: cell.getText(), width: Int(cell.width), attribute: cell.attribute)
                }
                rows.append(TerminalContentRowSnapshot(absoluteRow: absolute, cells: cells, isWrapped: line.isWrapped))
                annotations[absolute] = SavedScrollback.Annotations(
                    roles: cells.indices.map { SavedScrollback.Role(terminal.semanticContent(at: Position(col: $0, row: row)) ?? .none) },
                    marks: marks.map { SavedScrollback.Mark(column: $0.position.col, role: SavedScrollback.Role(.prompt($0.kind))) },
                    failed: failedOutputAnchors.contains { $0.prompt === line && $0.generation == line.generation })
                if let promptRow, let command = commands.last(where: {
                    $0.prompt.map { $0 === line } ?? ($0.row == absolute)
                }) {
                    annotations[promptRow]?.command = SavedScrollback.Command(shownText: command.shownText, fullText: command.fullText)
                }
            }
            return SavedScrollback(rows: rows, maximumRows: maximumRows, annotations: annotations)
        } ?? nil
    }

    func restoreScrollback(_ saved: SavedScrollback) {
        guard let text = saved.restoredText else { return }
        feed(text: text)
        // Keep the separator out of copied command output, without adding a
        // navigable prompt or arming historical input for mouse editing.
        let note = localized("sesión restaurada", "session restored")
        feed(text: "\u{1b}[0m\r\n\u{1b}]133;P;k=c\u{7}\u{1b}[2m── \(note) ──\u{1b}[0m\r\n\u{1b}]133;C\u{7}")
        let metadata = saved.rows.filter { $0.annotations.marks.contains { $0.role == .initial } }.map(\.annotations)
        readTerminal { terminal in
            var prompts: [(row: Int, line: BufferLine)] = []
            var row = 0
            while let line = terminal.bufferLine(atRow: row) {
                if terminal.semanticPromptMarks(at: row).contains(where: { $0.kind == .initial }) { prompts.append((row, line)) }
                row += 1
            }
            // A narrower window may have trimmed the oldest restored rows.
            for (prompt, annotation) in zip(prompts.reversed(), metadata.reversed()) {
                if annotation.failed {
                    failedOutputAnchors.append(FailedOutputAnchor(prompt: prompt.line, generation: prompt.line.generation))
                }
                if let command = annotation.command {
                    let record = CommandRecord(row: prompt.row + terminal.buffer.totalLinesTrimmed + 1,
                                               shownText: Self.sanitized(command.shownText),
                                               fullText: command.fullText.flatMap(Self.sanitizedFullCommand), prompt: prompt.line)
                    withState { $0.commands.insert(record, at: 0) }
                }
            }
            failureColumns = terminal.cols
        }
    }

    private func promptRow(of record: CommandRecord) -> Int? {
        guard let prompt = record.prompt else { return nil }
        return readTerminal { terminal in
            var row = 0
            while let line = terminal.bufferLine(atRow: row) {
                if line === prompt, terminal.semanticPromptMarks(at: row).contains(where: { $0.kind == .initial }) { return row }
                row += 1
            }
            return nil
        } ?? nil
    }

    func forgetCommandRecords() {
        withState { $0.commands.removeAll() }
    }

    func clearFailureMarks() {
        failedOutputAnchors.removeAll()
        failureColumns = 0
        lastTrimmedLines = 0
        onViewportChange?()
    }

    func failedRowsInViewport() -> [ClosedRange<Int>] {
        guard !failedOutputAnchors.isEmpty, !fullScreenProgramIsRunning else { return [] }
        // Resolve anchors, wrapping, and viewport geometry under one lock: live
        // resizing can reflow the buffer on SwiftTerm's render thread.
        return readTerminal { terminal in
            guard !terminal.isCurrentBufferAlternate else { return [] }
            let trimmed = terminal.buffer.totalLinesTrimmed
            if trimmed < lastTrimmedLines { failedOutputAnchors.removeAll() }
            lastTrimmedLines = trimmed
            let reflowed = failureColumns != terminal.cols
            failureColumns = terminal.cols
            let byLine = Dictionary(uniqueKeysWithValues: failedOutputAnchors.compactMap { anchor in
                anchor.prompt.map { (ObjectIdentifier($0), anchor) }
            })
            // Prompt lines retain their identity through reflow. Output cells
            // carry semantic roles into every newly wrapped row.
            var found: [(anchor: FailedOutputAnchor, rows: ClosedRange<Int>?)] = []
            var active: Int?
            var row = 0
            while let line = terminal.bufferLine(atRow: row) {
                defer { row += 1 }
                if terminal.semanticPromptMarks(at: row).contains(where: { $0.kind == .initial }) {
                    active = nil
                    if var anchor = byLine[ObjectIdentifier(line)], reflowed || anchor.generation == line.generation {
                        anchor.generation = line.generation
                        active = found.count
                        found.append((anchor, nil))
                    }
                } else if let active, (0..<terminal.cols).contains(where: {
                    terminal.semanticContent(at: Position(col: $0, row: row)) == .output
                }) {
                    found[active].rows = (found[active].rows?.lowerBound ?? row)...row
                }
            }
            failedOutputAnchors = found.compactMap { $0.rows == nil ? nil : $0.anchor }
            let top = terminal.buffer.yDisp
            return found.compactMap { output in
                guard let range = output.rows else { return nil }
                let first = max(range.lowerBound - top, 0)
                let last = min(range.upperBound - top, terminal.rows - 1)
                return first <= last ? first...last : nil
            }
        } ?? []
    }

    nonisolated override func bufferActivated(source: Terminal) {
        super.bufferActivated(source: source)
        adopt(source)
        let isAlternate = source.isCurrentBufferAlternate
        withState { $0.fullScreenProgramIsRunning = isAlternate }
    }

    nonisolated override func showCursor(source: Terminal) {
        super.showCursor(source: source)
        adopt(source)
    }

    nonisolated override func hideCursor(source: Terminal) {
        super.hideCursor(source: source)
        adopt(source)
    }

    override func scrolled(source: TerminalView, position: Double) {
        super.scrolled(source: source, position: position)
        dismissCompletions()
        onViewportChange?()
    }

    override func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        super.rangeChanged(source: source, startY: startY, endY: endY)
        onViewportChange?()
        noteAccessibleTextChanged()
    }

    @discardableResult
    func requestCompletions(fromTab: Bool = false) -> Bool {
        guard supportsShellCursorMoves, isAtPrompt,
              let viewport = viewportSnapshot(), !viewport.mouseIsReported else { return false }
        if completionStyle == "terminal" {
            guard !fromTab else { return false }
            dismissCompletions()
            send(Array("\u{1b}[7779~".utf8))
            return true
        }
        dismissCompletions()
        isWaitingForCompletions = true
        completionFromTab = fromTab
        sendCompletionRequest(mode: fromTab ? 1 : 0)
        return true
    }

    private func sendCompletionRequest(mode: Int) {
        isWaitingForCompletions = true
        send(Array("\u{1b}[7777~\(completionRequest);\(mode);".utf8))
    }

    private func scheduleCompletionRefresh() {
        completionRefreshWork?.cancel()
        completionRequest = completionRequest % 999_999 + 1
        completionResponseStarted = false
        isWaitingForCompletions = false
        pendingCompletions.removeAll()
        completionIsRefreshing = true
        completionAcceptWhenReady = false
        completionPendingMove = 0
        completionPopup.isUpdating = true
        let request = completionRequest
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.completionRequest == request, self.completionRefreshWork != nil else { return }
            self.startCompletionRefresh()
        }
        completionRefreshWork = work
        // Let the original key reach ZLE, and coalesce rapid typing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
    }

    private func startCompletionRefresh() {
        guard completionRefreshWork != nil else { return }
        completionRefreshWork?.cancel()
        completionRefreshWork = nil
        sendCompletionRequest(mode: completionFromTab ? 3 : 2)
    }

    func dismissCompletions() {
        completionRefreshWork?.cancel()
        completionRefreshWork = nil
        completionIsRefreshing = false
        completionAcceptWhenReady = false
        completionPendingMove = 0
        completionRequest = completionRequest % 999_999 + 1
        isWaitingForCompletions = false
        completionResponseStarted = false
        pendingCompletions.removeAll()
        completionPopup.dismiss()
    }

    private func receiveCompletions(_ message: String) {
        let fields = message.split(separator: ";", maxSplits: 5, omittingEmptySubsequences: false)
        guard fields.count >= 2, Int(fields[1]) == completionRequest,
              isWaitingForCompletions, isAtPrompt, window?.firstResponder === self else { return }
        switch fields[0] {
        case "completion-cancel":
            let completeNewArgument = completionAcceptWhenReady
            dismissCompletions()
            if completeNewArgument { requestCompletions(fromTab: true) }
        case "completion-begin":
            pendingCompletions.removeAll()
            completionResponseStarted = true
        case "completion-item":
            guard completionResponseStarted, fields.count == 6, pendingCompletions.count < 200,
                  let index = Int(fields[2]), index > 0,
                  let kind = CompletionCandidate.Kind(rawValue: String(fields[3])),
                  let detail = String(fields[5]).removingPercentEncoding,
                  let label = String(fields[4]).removingPercentEncoding,
                  let display = Self.sanitizedFullCommand(label) else { return }
            pendingCompletions.append(CompletionCandidate(index: index, label: display, kind: kind,
                                                          detail: Self.sanitizedFullCommand(detail)?.trimmingCharacters(in: .whitespaces) ?? ""))
        case "completion-end":
            guard completionResponseStarted, let viewport = viewportSnapshot(), let size = cellSize else { return }
            isWaitingForCompletions = false
            if completionFromTab && !completionIsRefreshing && pendingCompletions.count < 2 {
                dismissCompletions()
                return
            }
            let request = completionRequest
            completionPopup.onCancel = { [weak self] in self?.dismissCompletions() }
            completionPopup.onAccept = { [weak self] item in
                guard let self, self.completionRequest == request else { return }
                self.send(Array("\u{1b}[7778~\(request);\(item.index);".utf8))
                if item.isDirectory {
                    // The accept and refresh widgets reach ZLE in this order.
                    self.scheduleCompletionRefresh()
                    self.startCompletionRefresh()
                } else {
                    self.dismissCompletions()
                }
            }
            let y = isFlipped ? CGFloat(viewport.cursor.y) * size.height
                : bounds.height - CGFloat(viewport.cursor.y + 1) * size.height
            let rect = NSRect(x: CGFloat(viewport.cursor.x) * size.width, y: y, width: size.width, height: size.height)
            completionPopup.show(pendingCompletions, near: rect, in: self)
            completionIsRefreshing = false
            if !pendingCompletions.isEmpty {
                completionPopup.move(by: completionPendingMove % pendingCompletions.count)
            }
            completionPendingMove = 0
            if completionAcceptWhenReady {
                completionAcceptWhenReady = false
                completionPopup.acceptSelection()
            }
        default: break
        }
    }

    // Called before app shortcuts and broadcast handling so popup navigation
    // never reaches ZLE or another pane.
    func handleCompletionKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if completionPopup.isVisible, modifiers.isEmpty {
            switch event.keyCode {
            case 125, 126:
                let delta = event.keyCode == 125 ? 1 : -1
                if completionIsRefreshing {
                    completionPendingMove += delta
                    startCompletionRefresh()
                } else {
                    completionPopup.move(by: delta)
                }
                return true
            case 48:
                if completionIsRefreshing {
                    completionAcceptWhenReady = true
                    startCompletionRefresh()
                } else {
                    completionPopup.acceptSelection()
                }
                return true
            case 53: dismissCompletions(); return true
            default: break
            }
        }
        if completionPopup.isVisible, modifiers.isSubset(of: [.shift, .option]) {
            let isText = event.characters?.unicodeScalars.contains {
                !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value)
            } == true
            if isText || event.keyCode == 51 || event.keyCode == 117 {
                scheduleCompletionRefresh()
                return false
            }
        }
        if completionPopup.isVisible || isWaitingForCompletions { dismissCompletions() }
        return false
    }

    func jumpToPrompt(previous: Bool) {
        if let row = previous ? previousSemanticPromptRow() : nextSemanticPromptRow() {
            scrollTo(row: row)
        } else if !previous {
            scroll(toPosition: 1)
        }
        onViewportChange?()
    }

    func copyLastCommandOutput() -> Bool {
        guard selectSemanticCommandOutput() else { return false }
        copy(self)
        return true
    }

    override func paste(_ sender: Any) {
        let pasteboard = NSPasteboard.general
        guard confirmsRiskyPaste, !fullScreenProgramIsRunning,
              let text = pasteboard.string(forType: .string),
              let risk = BrisaTerminalView.pasteRisk(in: text),
              let window else {
            super.paste(sender)
            onDidPaste?()
            return
        }

        let shownChangeCount = pasteboard.changeCount
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = localized("¿Pegar este texto?", "Paste this text?")
        alert.informativeText = "\(risk)\n\n\(BrisaTerminalView.pastePreview(of: text))"
        alert.addButton(withTitle: localized("Pegar", "Paste"))
        alert.addButton(withTitle: localized("Cancelar", "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            guard NSPasteboard.general.changeCount == shownChangeCount else {
                NSSound.beep()
                return
            }
            self?.pasteWithoutConfirmation(sender)
        }
    }

    private func pasteWithoutConfirmation(_ sender: Any) {
        super.paste(sender)
        onDidPaste?()
    }

    func pasteFromBroadcast() {
        super.paste(self)
    }

    private static let lineBreakScalars: Set<UInt32> = [0x0a, 0x0d, 0x0b, 0x0c, 0x85, 0x2028, 0x2029]

    static func lines(of text: String) -> [String] {
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        var previousWasCarriageReturn = false
        for scalar in text.unicodeScalars {
            if lineBreakScalars.contains(scalar.value) {
                if !(scalar.value == 0x0a && previousWasCarriageReturn) {
                    lines.append(String(current))
                    current = String.UnicodeScalarView()
                }
                previousWasCarriageReturn = scalar.value == 0x0d
            } else {
                current.append(scalar)
                previousWasCarriageReturn = false
            }
        }
        lines.append(String(current))
        return lines
    }

    static func pastePreview(of text: String) -> String {
        let shown = lines(of: text).prefix(8).map { line in
            String(String.UnicodeScalarView(line.unicodeScalars.map { scalar in
                let isControl = scalar.value < 0x20 || scalar.value == 0x7f
                    || (0x80...0x9f).contains(scalar.value)
                    || (0x202a...0x202e).contains(scalar.value)
                    || (0x2066...0x2069).contains(scalar.value)
                return isControl ? "·" : scalar
            }))
        }
        let preview = shown.joined(separator: "\n")
        return preview.count > 500 ? String(preview.prefix(500)) + "…" : preview
    }

    static func pasteRisk(in text: String) -> String? {
        var textLines = lines(of: text)
        while textLines.last?.isEmpty == true { textLines.removeLast() }
        let joined = textLines.joined(separator: "\n")

        var reasons: [String] = []
        if textLines.count > 1 {
            reasons.append(localized("Tiene \(textLines.count) líneas; cada salto de línea puede ejecutar un comando.", "It has \(textLines.count) lines; each line break can run a command."))
        }
        if joined.unicodeScalars.contains(where: { $0.value < 0x20 && $0.value != 0x0a && $0.value != 0x09 }) {
            reasons.append(localized("Contiene caracteres de control.", "It contains control characters."))
        }
        if joined.range(of: #"(^|[\s;&|])sudo(\s|$)"#, options: .regularExpression) != nil {
            reasons.append(localized("Contiene sudo.", "It contains sudo."))
        }
        if joined.range(of: #"\brm\s+-[a-zA-Z]*[rf]"#, options: .regularExpression) != nil {
            reasons.append(localized("Contiene un borrado con rm.", "It contains a deletion with rm."))
        }
        return reasons.isEmpty ? nil : reasons.joined(separator: " ")
    }

    override func mouseDown(with event: NSEvent) {
        dismissCompletions()
        mouseDownEvent = event
        mouseDownViewportTopRow = viewportSnapshot()?.topRow
        mouseDownTrimmedLines = viewportSnapshot()?.trimmedLines
        mouseDownTokenRange = nil
        mouseDownSelectsAllShellInput = false
        wasFocusedOnMouseDown = window?.firstResponder === self
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if event.clickCount <= 2 { lastDoubleClickSelectedShellInput = false }
        mouseDownExtendsShellSelection = false
        if event.clickCount == 1, modifiers == [.shift], !selectionActive,
           let cell = cell(at: event.locationInWindow) {
            let point = Position(col: cell.col, row: cell.row)
            mouseDownExtendsShellSelection = shellSelectionOffsets(anchor: point, caret: point) != nil
        }
        if event.clickCount >= 3, modifiers.isEmpty,
           supportsShellCursorMoves, isAtPrompt, viewportSnapshot()?.mouseIsReported == false,
           let cell = cell(at: event.locationInWindow) {
            let point = Position(col: cell.col, row: cell.row)
            mouseDownSelectsAllShellInput = lastDoubleClickSelectedShellInput
                || shellSelectionOffsets(anchor: point, caret: point) != nil
        }
        // A new mouse gesture replaces any editing selection, even when it
        // selects output. An empty range clears ZLE's region without moving its caret.
        if !mouseDownExtendsShellSelection, !mouseDownSelectsAllShellInput, supportsShellCursorMoves, isAtPrompt,
           viewportSnapshot()?.mouseIsReported == false {
            send(Array("\u{1b}[7773~0;0;".utf8))
        }
        super.mouseDown(with: event)
        onFocusRequest?()

        if mouseDownSelectsAllShellInput {
            if let range = shellInputDisplayRange() {
                showTokenSelection(anchor: range.start, caret: range.end)
            }
            return
        }
        if event.clickCount == 2, modifiers.isEmpty, let cell = cell(at: event.locationInWindow) {
            selectToken(at: cell)
            if let range = selectionTokenRange(at: cell),
               let (first, last) = shellSelectionOffsets(anchor: range.start, caret: range.end), first != last {
                mouseDownTokenRange = range
                lastDoubleClickSelectedShellInput = true
                showTokenSelection(anchor: range.start, caret: range.end)
            } else if let range = shellInputDisplayRange() {
                let point = Position(col: cell.col, row: cell.row)
                // Start outside the input at its nearest boundary, then extend
                // by whole words as the double-click drag enters the text.
                if point.row == range.start.row, point.col < range.start.col {
                    mouseDownTokenRange = (range.start, range.start)
                } else if point.row == range.end.row, point.col >= range.end.col {
                    mouseDownTokenRange = (range.end, range.end)
                }
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !mouseDownSelectsAllShellInput else { return }
        super.mouseDragged(with: event)
        guard event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
              let cell = cell(at: event.locationInWindow, clampHorizontal: true), let range = tokenDragRange(at: cell) else { return }
        showTokenSelection(anchor: range.anchor, caret: range.caret)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        defer {
            mouseDownEvent = nil
            mouseDownViewportTopRow = nil
            mouseDownTrimmedLines = nil
            mouseDownExtendsShellSelection = false
            mouseDownSelectsAllShellInput = false
            mouseDownTokenRange = nil
        }

        guard let press = mouseDownEvent else { return }
        let pressed = press.locationInWindow
        if mouseDownSelectsAllShellInput {
            send(Array("\u{1b}[7775~".utf8))
            return
        }
        if press.clickCount == 2,
           event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
           let cell = cell(at: event.locationInWindow, clampHorizontal: true, clampBelowBuffer: true) {
            if let range = tokenDragRange(at: cell) {
                selectShellRange(anchor: range.anchor, caret: range.caret)
            } else if hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) < 3 {
                selectShellToken(at: cell)
            }
            return
        }

        guard press.clickCount == 1 else { return }
        let released = event.locationInWindow
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if mouseDownExtendsShellSelection {
            if modifiers == [.shift], hypot(released.x - pressed.x, released.y - pressed.y) < 3,
               viewportSnapshot()?.topRow == mouseDownViewportTopRow,
               let cell = cell(at: released) {
                let point = Position(col: cell.col, row: cell.row)
                if let offset = shellSelectionOffsets(anchor: point, caret: point)?.0 {
                    send(Array("\u{1b}[7774~\(offset);".utf8))
                    return
                }
            }
            send(Array("\u{1b}[7773~0;0;".utf8))
            return
        }
        if hypot(released.x - pressed.x, released.y - pressed.y) >= 3 {
            guard press.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
                  modifiers.isEmpty, selectionActive,
                  let anchor = cell(at: pressed), let caret = cell(at: released, clampHorizontal: true, clampBelowBuffer: true),
                  let viewport = viewportSnapshot(), let startTopRow = mouseDownViewportTopRow,
                  let startTrimmedLines = mouseDownTrimmedLines else { return }
            let anchorRow = anchor.row + startTopRow + startTrimmedLines - viewport.topRow - viewport.trimmedLines
            // SwiftTerm includes the last column when a forward drag reaches it.
            let forward = caret.row > anchorRow || (caret.row == anchorRow && caret.col > anchor.col)
            let end = caret.col == viewport.cols - 1 && forward ? viewport.cols : caret.col
            selectShellRange(anchor: Position(col: anchor.col, row: anchorRow),
                             caret: Position(col: end, row: caret.row))
            return
        }
        guard let cell = cell(at: released) else { return }

        if modifiers == [.command] {
            if let token = token(at: cell)?.text, !token.contains("://") {
                onOpenPathRequest?(token)
            }
        } else if modifiers.isEmpty {
            moveShellCursor(to: cell)
        }
    }

    private func cell(at locationInWindow: NSPoint, clampHorizontal: Bool = false, clampBelowBuffer: Bool = false) -> (col: Int, row: Int)? {
        guard let size = cellSize, let viewport = viewportSnapshot() else { return nil }
        let point = convert(locationInWindow, from: nil)
        let distanceFromTop = isFlipped ? point.y : bounds.height - point.y
        let column = Int(floor(point.x / size.width))
        let col = clampHorizontal ? min(max(column, 0), viewport.cols - 1) : column
        var row = Int(floor(distanceFromTop / size.height))
        if clampBelowBuffer, row >= viewport.rows,
           readTerminal({ $0.bufferLine(atRow: $0.buffer.yDisp + $0.rows) == nil }) == true {
            // Match SwiftTerm below the buffer's bottom, but don't clamp when
            // scrolled up: rows below the viewport can still contain output.
            row = viewport.rows - 1
        }
        guard col >= 0, row >= 0, col < viewport.cols, row < viewport.rows else { return nil }
        return (col, row)
    }

    private func token(at cell: (col: Int, row: Int)) -> (text: String, first: Int, last: Int)? {
        let cells: [(text: String, width: Int)]? = readTerminal { terminal in
            (0..<terminal.cols).map { col in
                guard let data = terminal.getCharData(col: col, row: cell.row) else { return ("", 1) }
                let character = terminal.getCharacter(for: data)
                let text = character == "\u{0}" ? "" : String(character)
                return (text, Int(data.width))
            }
        }
        guard let cells, cell.col < cells.count else { return nil }

        func isPartOfToken(_ col: Int) -> Bool {
            let entry = cells[col]
            if entry.text.isEmpty {
                return entry.width == 0 && col > 0 && cells[col - 1].width == 2
            }
            return !entry.text.contains(where: BrisaTerminalView.tokenSeparators.contains)
        }
        guard isPartOfToken(cell.col) else { return nil }

        var first = cell.col
        var last = cell.col
        while first > 0, isPartOfToken(first - 1) { first -= 1 }
        while last < cells.count - 1, isPartOfToken(last + 1) { last += 1 }
        let text = cells[first...last].map(\.text).joined()
        return text.isEmpty ? nil : (text, first, last)
    }

    private func selectToken(at cell: (col: Int, row: Int)) {
        guard let token = token(at: cell), let viewport = viewportSnapshot() else { return }
        let row = cell.row + viewport.topRow
        setSelectionRange(
            start: Position(col: token.first, row: row),
            end: Position(col: token.last + 1, row: row)
        )
    }

    private func selectShellToken(at cell: (col: Int, row: Int)) {
        guard let token = token(at: cell) else { return }
        selectShellRange(anchor: Position(col: token.first, row: cell.row),
                         caret: Position(col: token.last + 1, row: cell.row))
    }

    private func selectionTokenRange(at cell: (col: Int, row: Int)) -> (start: Position, end: Position)? {
        guard let initial = token(at: cell), let viewport = viewportSnapshot() else { return nil }
        var start = Position(col: initial.first, row: cell.row)
        var end = Position(col: initial.last + 1, row: cell.row)

        // A token can continue across a soft wrap, but never across a real newline.
        func joinColumn(after row: Int) -> Int? {
            guard row >= 0, row + 1 < viewport.rows else { return nil }
            let margin = readTerminal { terminal -> (Int, Bool)? in
                guard let line = terminal.getLine(row: row),
                      let next = terminal.getLine(row: row + 1), next.isWrapped else { return nil }
                let last = line[viewport.cols - 1]
                let character = terminal.getCharacter(for: last)
                if last.width > 0, next[0].width == 2 {
                    if character == "\u{0}" { return (viewport.cols - 1, false) }
                    if character == " " { return (viewport.cols, true) }
                }
                return (viewport.cols, false)
            } ?? nil
            guard let (column, ambiguous) = margin else { return nil }
            if ambiguous {
                let point = Position(col: viewport.cols - 1, row: row)
                guard let offset = shellSelectionOffsets(anchor: point, caret: point)?.0,
                      let input = withState({ $0.inputScalars }), offset < input.count else { return nil }
                return input[offset] == " " ? column : column - 1
            }
            return column
        }
        while start.col == 0, let boundary = joinColumn(after: start.row - 1),
              let previous = token(at: (boundary - 1, start.row - 1)), previous.last + 1 == boundary {
            start = Position(col: previous.first, row: start.row - 1)
        }
        while let boundary = joinColumn(after: end.row), end.col == boundary,
              let next = token(at: (0, end.row + 1)), next.first == 0 {
            end = Position(col: next.last + 1, row: end.row + 1)
        }
        return (start, end)
    }

    private func tokenDragRange(at cell: (col: Int, row: Int)) -> (anchor: Position, caret: Position)? {
        guard let seed = mouseDownTokenRange, viewportSnapshot()?.topRow == mouseDownViewportTopRow else { return nil }
        let point = Position(col: cell.col, row: cell.row)
        let target = selectionTokenRange(at: cell)
        let range: (anchor: Position, caret: Position)
        if Position.compare(point, seed.start) == .before {
            range = (seed.end, target?.start ?? point)
        } else if Position.compare(point, seed.end) != .before {
            range = (seed.start, target?.end ?? point)
        } else {
            range = (seed.start, seed.end)
        }
        guard shellSelectionOffsets(anchor: range.anchor, caret: range.caret) != nil else { return nil }
        return range
    }

    private func showTokenSelection(anchor: Position, caret: Position) {
        guard let viewport = viewportSnapshot() else { return }
        setSelectionRange(start: Position(col: anchor.col, row: anchor.row + viewport.topRow),
                          end: Position(col: caret.col, row: caret.row + viewport.topRow))
    }

    private func shellInputDisplayRange() -> (start: Position, end: Position)? {
        guard let prompt = withState({ $0.promptStart }),
              let length = withState({ $0.inputScalars?.count }),
              let viewport = viewportSnapshot() else { return nil }
        let firstRow = prompt.scrollRow - viewport.trimmedLines
        let continuations = withState { $0.continuationStarts }
        guard let lastRow = readTerminal({ terminal in
            var row = firstRow
            while let next = terminal.bufferLine(atRow: row + 1),
                  next.isWrapped || terminal.semanticRowKind(at: row + 1) == .continuation
                    || continuations[row + 1 + viewport.trimmedLines] != nil {
                row += 1
            }
            return row
        }) else { return nil }
        let start = Position(col: prompt.col, row: firstRow - viewport.topRow)
        var low = prompt.col
        var high = (lastRow - firstRow + 1) * viewport.cols
        func position(_ index: Int) -> Position {
            let row = min(index / viewport.cols, lastRow - firstRow)
            return Position(col: index - row * viewport.cols, row: firstRow + row - viewport.topRow)
        }
        // Find the last display boundary belonging to the input. This also
        // includes the full width of a trailing tab or wide character.
        while low < high {
            let middle = (low + high + 1) / 2
            guard let offset = shellSelectionOffsets(anchor: start, caret: position(middle))?.1 else { return nil }
            if offset <= length { low = middle } else { high = middle - 1 }
        }
        return (start, position(low))
    }

    private func selectShellRange(anchor: Position, caret: Position) {
        guard anchor != caret, let (first, end) = shellSelectionOffsets(anchor: anchor, caret: caret) else { return }
        send(Array("\u{1b}[7773~\(first);\(end);".utf8))
    }

    private func shellSelectionOffsets(anchor: Position, caret: Position) -> (Int, Int)? {
        guard clickMovesCursor, supportsShellCursorMoves, isAtPrompt,
              let start = withState({ $0.promptStart }),
              let viewport = viewportSnapshot(), !viewport.mouseIsReported,
              start.columns == viewport.cols else { return nil }
        let continuationStarts = withState { $0.continuationStarts }
        let inputScalars = withState { $0.inputScalars }

        // ZLE indexes characters, whereas the terminal indexes display cells.
        // Count Unicode scalars in leading cells, skipping wide-character continuations.
        return readTerminal { terminal -> (Int, Int)? in
            let firstRow = start.scrollRow - viewport.trimmedLines
            guard terminal.bufferLine(atRow: firstRow) != nil else { return nil }
            var lastRow = firstRow
            while let next = terminal.bufferLine(atRow: lastRow + 1),
                  next.isWrapped || terminal.semanticRowKind(at: lastRow + 1) == .continuation
                    || continuationStarts[lastRow + 1 + viewport.trimmedLines] != nil {
                lastRow += 1
            }

            func offset(at point: Position) -> Int? {
                let endRow = viewport.topRow + point.row
                guard (firstRow...lastRow).contains(endRow) else { return nil }
                var count = 0
                var tabRemaining = 0
                var tabSpan = 0
                for row in firstRow...endRow {
                    guard let line = terminal.bufferLine(atRow: row) else { return nil }
                    let first = row == firstRow ? start.col : continuationStarts[row + viewport.trimmedLines] ?? 0
                    if row > firstRow, !line.isWrapped { count += 1 }
                    var end = row == endRow ? max(first, point.col) : viewport.cols
                    if row < lastRow, terminal.bufferLine(atRow: row + 1)?.isWrapped == false {
                        // Hard newlines don't include the unused cells at the right margin.
                        while end > first, terminal.getCharacter(for: line[end - 1]) == "\u{0}" {
                            end -= 1
                        }
                        if end > first, line[end - 1].width == 2 { end = min(end + 1, viewport.cols) }
                    }
                    for col in first..<end {
                        let data = line[col]
                        guard data.width > 0 else { continue }
                        let character = terminal.getCharacter(for: data)
                        if tabRemaining > 0 {
                            tabRemaining -= 1
                            if tabRemaining == 0 { count += 1 }
                            continue
                        }
                        if let inputScalars, count < inputScalars.count, inputScalars[count] == "\t" {
                            // ZLE expands tabs to eight-column stops. A tab is one input character.
                            tabSpan = 8 - col % 8
                            tabRemaining = tabSpan - 1
                            if tabRemaining == 0 { count += 1 }
                            continue
                        }
                        // A wide character can leave an unused cell before wrapping.
                        if col == viewport.cols - 1, row < lastRow,
                           terminal.bufferLine(atRow: row + 1)?.isWrapped == true,
                           terminal.bufferLine(atRow: row + 1)?[0].width == 2 {
                            if character == "\u{0}" { continue }
                            if character == " " {
                                guard let inputScalars, count < inputScalars.count else { return nil }
                                if inputScalars[count] != " " { continue }
                            }
                        }
                        count += character == "\u{0}" ? 1 : String(character).unicodeScalars.count
                    }
                }
                // Clicks inside an expanded tab snap to its nearer input boundary.
                return count + (tabRemaining > 0 && tabRemaining <= tabSpan / 2 ? 1 : 0)
            }
            guard let first = offset(at: anchor), let last = offset(at: caret) else { return nil }
            return (first, last)
        } ?? nil
    }

    private func moveShellCursor(to cell: (col: Int, row: Int)) {
        guard wasFocusedOnMouseDown, !selectionActive else { return }
        let point = Position(col: cell.col, row: cell.row)
        guard let offset = shellSelectionOffsets(anchor: point, caret: point)?.0 else { return }
        send(Array("\u{1b}[7776~\(offset);".utf8))
    }

    private func commandRecord(atViewportRow row: Int) -> CommandRecord? {
        guard let viewport = viewportSnapshot() else { return nil }
        let absoluteRow = viewport.topRow + row + viewport.trimmedLines
        let commands = withState { $0.commands }
        return commands.last { record in
            if record.prompt != nil {
                guard let row = promptRow(of: record) else { return false }
                return row + viewport.trimmedLines <= absoluteRow
            }
            return record.row <= absoluteRow
        }
    }

    private func outputRows(of record: CommandRecord) -> ClosedRange<Int>? {
        if record.prompt != nil {
            guard let row = promptRow(of: record) else { return nil }
            return semanticCommandOutputRows(forPromptAt: row)
        }
        guard let viewport = viewportSnapshot() else { return nil }
        let commandRow = record.row - viewport.trimmedLines
        for distance in 1...8 where commandRow - distance >= 0 {
            if let rows = semanticCommandOutputRows(forPromptAt: commandRow - distance), rows.lowerBound >= commandRow {
                return rows
            }
        }
        return nil
    }

    func selectOutput(of record: CommandRecord) -> Bool {
        if record.prompt != nil {
            guard let row = promptRow(of: record) else { return false }
            return selectSemanticCommandOutput(forPromptAt: row)
        }
        guard let viewport = viewportSnapshot() else { return false }
        let commandRow = record.row - viewport.trimmedLines
        for distance in 1...8 where commandRow - distance >= 0 {
            if let rows = semanticCommandOutputRows(forPromptAt: commandRow - distance), rows.lowerBound >= commandRow {
                return selectSemanticCommandOutput(forPromptAt: commandRow - distance)
            }
        }
        return false
    }

    override func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        let isWebLink = request.link.contains("://") || request.link.lowercased().hasPrefix("mailto:")
        guard request.isExplicit || isWebLink else { return }
        super.requestOpenLink(source: source, request: request)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let cell = cell(at: event.locationInWindow)
        let clickedToken = cell.flatMap { token(at: $0)?.text }

        func add(_ title: String, enabled: Bool = true, _ handler: @escaping () -> Void) {
            let item = ClosureMenuItem(title: title, handler: handler)
            item.isEnabled = enabled
            menu.addItem(item)
        }

        add(localized("Copiar", "Copy"), enabled: selectionActive) { [weak self] in
            guard let self else { return }
            self.copy(self)
        }
        add(localized("Pegar", "Paste")) { [weak self] in
            guard let self else { return }
            self.paste(self)
        }
        add(localized("Seleccionar todo", "Select All")) { [weak self] in
            self?.selectAll(nil)
        }

        if let clickedToken {
            menu.addItem(.separator())
            if clickedToken.contains("://") {
                add(localized("Abrir enlace", "Open Link")) { [weak self] in
                    self?.onOpenLinkRequest?(clickedToken)
                }
                add(localized("Copiar enlace", "Copy Link")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(clickedToken, forType: .string)
                }
            } else {
                add(localized("Abrir ruta", "Open Path")) { [weak self] in
                    self?.onOpenPathRequest?(clickedToken)
                }
            }
        }

        if !fullScreenProgramIsRunning, let cell, let record = commandRecord(atViewportRow: cell.row) {
            menu.addItem(.separator())
            let shown = record.shownText.count > 40 ? String(record.shownText.prefix(40)) + "…" : record.shownText
            let header = NSMenuItem(title: shown, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            add(localized("Copiar comando", "Copy Command"), enabled: record.fullText != nil) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(record.fullText ?? "", forType: .string)
            }
            add(localized("Volver a ejecutar", "Run Again"), enabled: record.fullText != nil && isAtPrompt) { [weak self] in
                self?.onRunCommandRequest?(record.fullText ?? "")
            }
            let hasOutput = outputRows(of: record) != nil
            add(localized("Copiar salida", "Copy Output"), enabled: hasOutput) { [weak self] in
                guard let self, self.selectOutput(of: record) else { return }
                self.copy(self)
            }
            add(localized("Seleccionar salida", "Select Output"), enabled: hasOutput) { [weak self] in
                _ = self?.selectOutput(of: record)
            }
        }

        menu.addItem(.separator())
        onContextMenuRequest?(menu)
        menu.autoenablesItems = false
        return menu
    }

    static func shellQuoted(_ path: String) -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._-+,:@%")
        var result = ""
        for scalar in path.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7f { continue }
            if scalar.isASCII && !safe.contains(scalar) {
                result.append("\\")
            }
            result.unicodeScalars.append(scalar)
        }
        return result
    }

    private func droppedFileURLs(_ sender: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedFileURLs(sender).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let paths = droppedFileURLs(sender).map { BrisaTerminalView.shellQuoted($0.path) }.filter { !$0.isEmpty }
        guard !paths.isEmpty else { return false }
        window?.makeKeyAndOrderFront(nil)
        onFocusRequest?()
        window?.makeFirstResponder(self)
        send(txt: paths.joined(separator: " ") + " ")
        return true
    }

    private static let accessibleLineLimit = 2000

    private var accessibleLines: [String] { accessibleSnapshot.lines }

    private var accessibleSnapshot: (lines: [String], firstRow: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        if let cached = accessibleLinesCache, now - cached.time < 0.3 { return (cached.lines, cached.firstRow) }
        let text = String(decoding: getBufferAsData(), as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        while lines.count > 1, lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
            lines.removeLast()
        }
        var firstRow = 0
        if lines.count > BrisaTerminalView.accessibleLineLimit {
            firstRow = lines.count - BrisaTerminalView.accessibleLineLimit
            lines.removeFirst(firstRow)
        }
        accessibleLinesCache = (lines, firstRow, now)
        return (lines, firstRow)
    }

    private var accessibleText: String { accessibleLines.joined(separator: "\n") }

    private func noteAccessibleTextChanged() {
        accessibleLinesCache = nil
        guard NSWorkspace.shared.isVoiceOverEnabled, !accessibilityChangeIsScheduled else { return }
        accessibilityChangeIsScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.accessibilityChangeIsScheduled = false
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
    }

    func announce(_ message: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(
            element: NSApp.mainWindow ?? self,
            notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue]
        )
    }

    var lastAccessibleLine: String? {
        accessibleLines.last { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func accessibleLineRanges() -> [NSRange] {
        var ranges: [NSRange] = []
        var location = 0
        for line in accessibleLines {
            let length = (line as NSString).length
            ranges.append(NSRange(location: location, length: length))
            location += length + 1
        }
        return ranges
    }

    override func isAccessibilityElement() -> Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }

    override func accessibilityRoleDescription() -> String? { "terminal" }

    override func accessibilityLabel() -> String? { localized("Terminal", "Terminal") }

    override func accessibilityValue() -> Any? { accessibleText }

    override func accessibilityNumberOfCharacters() -> Int { (accessibleText as NSString).length }

    override func accessibilitySelectedText() -> String? { getSelection() ?? "" }

    override func accessibilitySelectedTextRange() -> NSRange {
        let ranges = accessibleLineRanges()
        let line = accessibilityInsertionPointLineNumber()
        guard ranges.indices.contains(line) else { return NSRange(location: 0, length: 0) }
        let column = min(viewportSnapshot()?.cursor.x ?? 0, ranges[line].length)
        return NSRange(location: ranges[line].location + column, length: 0)
    }

    override func accessibilityInsertionPointLineNumber() -> Int {
        let snapshot = accessibleSnapshot
        guard let viewport = viewportSnapshot(), !snapshot.lines.isEmpty else { return 0 }
        let line = viewport.topRow + viewport.cursor.y - snapshot.firstRow
        return min(max(line, 0), snapshot.lines.count - 1)
    }

    override func accessibilityVisibleCharacterRange() -> NSRange {
        let ranges = accessibleLineRanges()
        let firstRow = accessibleSnapshot.firstRow
        guard let viewport = viewportSnapshot(), !ranges.isEmpty else { return NSRange(location: 0, length: 0) }
        let top = min(max(viewport.topRow - firstRow, 0), ranges.count - 1)
        let bottom = min(max(viewport.topRow + viewport.rows - 1 - firstRow, top), ranges.count - 1)
        return NSRange(location: ranges[top].location, length: ranges[bottom].location + ranges[bottom].length - ranges[top].location)
    }

    override func accessibilityString(for range: NSRange) -> String? {
        let text = accessibleText as NSString
        let clamped = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        return text.substring(with: clamped)
    }

    override func accessibilityLine(for index: Int) -> Int {
        let ranges = accessibleLineRanges()
        return ranges.firstIndex { index <= $0.location + $0.length } ?? max(ranges.count - 1, 0)
    }

    override func accessibilityRange(forLine line: Int) -> NSRange {
        let ranges = accessibleLineRanges()
        return ranges.indices.contains(line) ? ranges[line] : NSRange(location: 0, length: 0)
    }

    override func accessibilityFrame(for range: NSRange) -> NSRect {
        guard let window, let size = cellSize, let viewport = viewportSnapshot() else { return .zero }
        let ranges = accessibleLineRanges()
        let line = accessibilityLine(for: range.location)
        guard ranges.indices.contains(line) else { return .zero }
        let viewportRow = line + accessibleSnapshot.firstRow - viewport.topRow
        guard viewportRow >= 0, viewportRow < viewport.rows else { return .zero }
        let column = range.location - ranges[line].location
        let local = NSRect(
            x: CGFloat(column) * size.width,
            y: isFlipped ? CGFloat(viewportRow) * size.height : bounds.height - CGFloat(viewportRow + 1) * size.height,
            width: CGFloat(max(range.length, 1)) * size.width,
            height: size.height
        )
        return window.convertToScreen(convert(local, to: nil))
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(runHandler), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) {
        handler = {}
        super.init(coder: coder)
    }

    @objc private func runHandler() {
        handler()
    }
}
