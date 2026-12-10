import AppKit

/// Preserve the beginning of the final directory name after trimming parents.
enum TabPathTitle {
    static func attributed(_ path: String, width: CGFloat, font: NSFont, color: NSColor) -> NSAttributedString {
        let title = truncated(path, width: width, font: font)
        let name = (path as NSString).lastPathComponent
        let parentLength: Int
        if title.hasSuffix(name) {
            parentLength = title.utf16.count - name.utf16.count
        } else {
            // Once the name itself is shortened, only the leading ellipsis
            // represents parents. The trailing ellipsis belongs to the name.
            parentLength = path != name && title.hasPrefix("…") ? 1 : 0
        }
        let result = NSMutableAttributedString(string: title, attributes: [.font: font, .foregroundColor: color])
        if parentLength > 0 {
            result.addAttribute(.foregroundColor, value: color.withAlphaComponent(color.alphaComponent * 0.5),
                                range: NSRange(location: 0, length: parentLength))
        }
        return result
    }

    static func truncated(_ path: String, width: CGFloat, font: NSFont) -> String {
        func fits(_ text: String) -> Bool {
            (text as NSString).size(withAttributes: [.font: font]).width <= width
        }
        guard !fits(path) else { return path }
        guard fits("…") else { return "" }
        let name = (path as NSString).lastPathComponent
        let hasParents = name != path
        let characters = Array(path)
        if hasParents, fits("…" + name) {
            // Binary search keeps long paths inexpensive during live resizing.
            var low = name.count
            var high = characters.count - 1
            while low < high {
                let middle = (low + high + 1) / 2
                if fits("…" + String(characters.suffix(middle))) { low = middle }
                else { high = middle - 1 }
            }
            return "…" + String(characters.suffix(low))
        }
        let prefix = hasParents ? "…" : ""
        guard fits(prefix + "…") else { return "…" }
        let letters = Array(name)
        var low = 0
        var high = letters.count
        while low < high {
            let middle = (low + high + 1) / 2
            if fits(prefix + String(letters.prefix(middle)) + "…") { low = middle }
            else { high = middle - 1 }
        }
        return prefix + String(letters.prefix(low)) + "…"
    }
}
