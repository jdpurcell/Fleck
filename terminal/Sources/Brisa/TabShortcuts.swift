import AppKit

/// The numbered shortcut takes precedence over “last tab” when both apply.
enum TabShortcuts {
    static let modifierMask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    static func matchesModifiers(_ flags: NSEvent.ModifierFlags, config: Config) -> Bool {
        let modifiers = flags.intersection(modifierMask)
        guard !modifiers.isEmpty else { return false }
        return config.bindings.contains { chord, action in
            guard let name = action.name, name.hasPrefix("tab_"),
                  let number = Int(name.dropFirst(4)), (1...9).contains(number) else { return false }
            return Chord.menuEquivalent(for: chord)?.modifiers == modifiers
        }
    }

    static func label(for index: Int, count: Int, config: Config) -> String? {
        guard (0..<count).contains(index) else { return nil }
        var chord: String?
        if index < 8 { chord = config.firstChord(for: "tab_\(index + 1)") }
        if chord == nil, index == count - 1 { chord = config.firstChord(for: "tab_9") }
        guard let chord, let equivalent = Chord.menuEquivalent(for: chord) else { return nil }
        var label = ""
        for (flag, symbol): (NSEvent.ModifierFlags, String) in [
            (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")
        ] where equivalent.modifiers.contains(flag) { label += symbol }
        let keyNames = ["left": "←", "right": "→", "up": "↑", "down": "↓", "return": "↩",
                        "tab": "⇥", "escape": "⎋", "backspace": "⌫", "delete": "⌦", "space": "␣"]
        let key = chord.split(separator: "+").last.map(String.init) ?? "+"
        return label + (keyNames[key] ?? equivalent.key.uppercased())
    }
}
