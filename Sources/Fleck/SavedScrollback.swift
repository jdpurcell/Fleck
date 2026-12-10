import Foundation
import SwiftTerm

/// Typed display data and shell annotations, never an executable terminal stream.
struct SavedScrollback: Codable {
    enum Role: String, Codable {
        case none, input, output, initial, secondary, continuation, right

        init(_ content: SemanticContent) {
            switch content {
            case .none: self = .none
            case .input: self = .input
            case .output: self = .output
            case .prompt(let kind):
                switch kind {
                case .initial: self = .initial
                case .secondary: self = .secondary
                case .continuation: self = .continuation
                case .right: self = .right
                }
            }
        }

        var sequence: String {
            switch self {
            case .none, .output: return "\u{1b}]133;C\u{7}"
            case .input: return "\u{1b}]133;B\u{7}"
            case .initial: return "\u{1b}]133;P;k=i\u{7}"
            case .secondary: return "\u{1b}]133;P;k=s\u{7}"
            case .continuation: return "\u{1b}]133;P;k=c\u{7}"
            case .right: return "\u{1b}]133;P;k=r\u{7}"
            }
        }
    }
    struct Mark: Codable {
        let column: Int
        let role: Role
    }
    struct Command: Codable {
        let shownText: String
        let fullText: String?
    }
    struct Annotations: Codable {
        var roles: [Role] = []
        var marks: [Mark] = []
        var command: Command?
        var failed = false
    }
    struct Run: Codable {
        var text: String
        let sgr: String
        var role: Role = .none
        var columns: Int = 0
    }
    struct Row: Codable {
        let wrapped: Bool
        var runs: [Run]
        var annotations: Annotations
    }

    let version: Int
    let rows: [Row]

    init(snapshot: TerminalContentSnapshot, maximumRows: Int = 3000) {
        self.init(rows: snapshot.rows, maximumRows: maximumRows)
    }

    init(rows source: [TerminalContentRowSnapshot], maximumRows: Int = 3000,
         annotations: [Int: Annotations] = [:]) {
        version = 2
        var captured = source
        while let last = captured.last, last.cells.allSatisfy({
            ($0.isBlank || $0.text == " ") && !Self.hasVisibleBlankStyle($0.attribute)
        }) { captured.removeLast() }
        captured = Array(captured.suffix(maximumRows))
        rows = captured.enumerated().map { index, row in
            let continues = index + 1 < captured.count && captured[index + 1].isWrapped
            var end = row.cells.count
            if continues {
                // A wide character can wrap before the final column, leaving
                // an unwritten gap that isn't part of the logical line's text.
                if row.cells.last?.isBlank == true, captured[index + 1].cells.first?.width == 2 { end -= 1 }
            } else {
                while end > 0, row.cells[end - 1].isBlank, !Self.hasVisibleBlankStyle(row.cells[end - 1].attribute) { end -= 1 }
            }
            let metadata = annotations[row.absoluteRow] ?? Annotations()
            var runs: [Run] = []
            for (column, cell) in row.cells.prefix(end).enumerated() where cell.width > 0 {
                let text = cell.isBlank ? String(repeating: " ", count: cell.width) : cell.text
                let sgr = cell.attribute.sgrParameters()
                let role = column < metadata.roles.count ? metadata.roles[column] : .none
                // Split at zero-width prompt marks too, so they can be replayed
                // at their exact position without cursor-positioning escapes.
                let startsMark = metadata.marks.contains { $0.column == column }
                if runs.last?.sgr == sgr, runs.last?.role == role, !startsMark {
                    runs[runs.count - 1].text += text
                    runs[runs.count - 1].columns += cell.width
                } else {
                    runs.append(Run(text: text, sgr: sgr, role: role, columns: cell.width))
                }
            }
            return Row(wrapped: index > 0 && row.isWrapped, runs: runs,
                       annotations: Annotations(marks: metadata.marks, command: metadata.command, failed: metadata.failed))
        }
    }

    private static func hasVisibleBlankStyle(_ attribute: Attribute) -> Bool {
        if !attribute.style.intersection([.inverse, .underline, .crossedOut]).isEmpty || attribute.underlineStyle != .none { return true }
        switch attribute.bg {
        case .defaultColor, .defaultInvertedColor: return false
        case .ansi256, .trueColor: return true
        }
    }

    var restoredText: String? {
        guard version == 2, !rows.isEmpty else { return nil }
        var result = "\u{1b}[0m\r"
        var previousRole: Role?
        for (index, row) in rows.enumerated() {
            // Joining soft wraps lets the terminal lay them out at its current
            // width; only real newlines become CR LF.
            if index > 0, !row.wrapped { result += "\u{1b}[0m\r\n" }
            var column = 0
            for run in row.runs {
                for mark in row.annotations.marks where mark.column == column {
                    result += mark.role.sequence
                    previousRole = mark.role
                }
                if previousRole != run.role { result += run.role.sequence }
                previousRole = run.role
                // Only typed shell markers and validated SGR are generated;
                // saved text cannot inject cursor, clipboard, or title escapes.
                let sgr = !run.sgr.isEmpty && run.sgr.utf8.allSatisfy({ (48...57).contains($0) || $0 == 59 || $0 == 58 })
                    ? run.sgr : "0"
                result += "\u{1b}[" + sgr + "m" + Self.printableText(run.text)
                guard (0...1_000_000).contains(run.columns), column <= 1_000_000 - run.columns else { return nil }
                column += run.columns
            }
            for mark in row.annotations.marks where mark.column == column {
                result += mark.role.sequence
                previousRole = mark.role
            }
        }
        // Historical input must never remain armed for mouse editing.
        return result + Role.output.sequence + "\u{1b}[0m"
    }

    static func printableText(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            $0.value >= 0x20 && $0.value != 0x7f && !(0x80...0x9f).contains($0.value)
        }))
    }

    static func load(from directory: URL, id: String) -> Self? {
        guard !id.isEmpty, id.allSatisfy({ $0.isHexDigit || $0 == "-" }),
              let data = try? Data(contentsOf: directory.appendingPathComponent(id + ".json")),
              let saved = try? JSONDecoder().decode(Self.self, from: data), saved.version == 2 else { return nil }
        return saved
    }

    func save(to directory: URL, id: String) throws {
        guard !rows.isEmpty else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let file = directory.appendingPathComponent(id + ".json")
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
