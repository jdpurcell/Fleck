import AppKit
import SwiftUI

final class SettingsModel: ObservableObject {
    @Published var config: Config
    @Published var recordingAction: String? {
        didSet {
            if (oldValue == nil) != (recordingAction == nil) { onRecordingChange?(recordingAction != nil) }
        }
    }
    var onRecordingChange: ((Bool) -> Void)?
    static var globalQuickTerminalShortcut: (name: String, label: String) {
        ("quick_terminal_global", localized("Quick Terminal (global)"))
    }
    var onChange: ((Config) -> Void)?
    var onImportTheme: (() -> Void)?

    static var systemFontLabel: String { localized("System (SF Mono)") }

    let fontFamilies: [String] = {
        let manager = NSFontManager.shared
        let fixedPitch = manager.availableFontFamilies.filter { family in
            manager.font(withFamily: family, traits: [], weight: 5, size: 12)?.isFixedPitch == true
        }
        return Array(Set(fixedPitch + ["DM Mono"])).sorted()
    }()

    static var shortcutActions: [(name: String, label: String)] { [
        ("show_completions", localized("Show Completions")),
        ("new_tab", localized("New Tab")),
        ("new_window", localized("New Window")),
        ("close_pane", localized("Close Pane")),
        ("close_tab", localized("Close Tab")),
        ("split_right", localized("Split Right")),
        ("split_down", localized("Split Down")),
        ("focus_next_pane", localized("Next Pane")),
        ("focus_previous_pane", localized("Previous Pane")),
        ("next_tab", localized("Next Tab")),
        ("previous_tab", localized("Previous Tab")),
    ] + (1...8).map { number in
        ("tab_\(number)", localized("Tab %ld", number))
    } + [
        ("tab_9", localized("Last Tab")),
        ("find", localized("Find")),
        ("find_next", localized("Find Next")),
        ("find_previous", localized("Find Previous")),
        ("clear", localized("Clear Screen")),
        ("copy", localized("Copy")),
        ("paste", localized("Paste")),
        ("select_all", localized("Select All")),
        ("font_bigger", localized("Make Text Bigger")),
        ("font_smaller", localized("Make Text Smaller")),
        ("font_reset", localized("Actual Size")),
        ("toggle_fullscreen", localized("Toggle Full Screen")),
        ("open_config", localized("Open Settings")),
        ("reload_config", localized("Reload Settings")),
        ("command_palette", localized("Command Palette")),
        ("previous_prompt", localized("Jump to Previous Command")),
        ("next_prompt", localized("Jump to Next Command")),
        ("copy_last_output", localized("Copy Last Command Output")),
        ("rename_tab", localized("Rename Tab")),
        ("zoom_pane", localized("Zoom Pane")),
        ("resize_pane_left", localized("Move Divider Left")),
        ("resize_pane_right", localized("Move Divider Right")),
        ("resize_pane_up", localized("Move Divider Up")),
        ("resize_pane_down", localized("Move Divider Down")),
        ("focus_pane_left", localized("Pane on the Left")),
        ("focus_pane_right", localized("Pane on the Right")),
        ("focus_pane_up", localized("Pane Above")),
        ("focus_pane_down", localized("Pane Below")),
        ("toggle_broadcast", localized("Type in All Panes")),
        ("rerun_last_command", localized("Run Last Command Again")),
        ("copy_last_command", localized("Copy Last Command")),
        ("select_last_output", localized("Select Last Command Output")),
        ("new_ssh_tab", localized("New SSH Tab")),
        ("toggle_secure_input", localized("Secure Keyboard Entry")),
        ("import_theme", localized("Import Theme")),
        ("check_for_updates", localized("Check for Updates")),
        ("toggle_quick_terminal", localized("Quick Terminal")),
    ] }

    func ansiBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: Config.hexColor(self.config.ansiHex[index]) ?? .gray) },
            set: { newValue in
                let converted = NSColor(newValue).usingColorSpace(.sRGB) ?? NSColor(newValue)
                self.update { $0.ansiHex[index] = Config.hexString(converted) }
            }
        )
    }

    func snippetBinding(_ id: UUID, _ keyPath: WritableKeyPath<Config.Snippet, String>) -> Binding<String> {
        Binding(
            get: { self.config.snippets.first { $0.id == id }?[keyPath: keyPath] ?? "" },
            set: { newValue in
                self.update { config in
                    guard let index = config.snippets.firstIndex(where: { $0.id == id }) else { return }
                    config.snippets[index][keyPath: keyPath] = newValue
                }
            }
        )
    }

    func snippetRunsBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { self.config.snippets.first { $0.id == id }?.runs ?? true },
            set: { newValue in
                self.update { config in
                    guard let index = config.snippets.firstIndex(where: { $0.id == id }) else { return }
                    config.snippets[index].runs = newValue
                }
            }
        )
    }

    init(config: Config) {
        self.config = config
    }

    func update(_ change: (inout Config) -> Void) {
        change(&config)
        onChange?(config)
    }

    func binding<Value>(_ keyPath: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(
            get: { self.config[keyPath: keyPath] },
            set: { newValue in self.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    func colorBinding(_ keyPath: WritableKeyPath<Config, NSColor>) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: self.config[keyPath: keyPath]) },
            set: { newValue in
                let converted = NSColor(newValue).usingColorSpace(.sRGB) ?? NSColor(newValue)
                self.update { $0[keyPath: keyPath] = converted.withAlphaComponent(1) }
            }
        )
    }

    static func actionLabel(for binding: String) -> String {
        if binding == globalQuickTerminalShortcut.name { return globalQuickTerminalShortcut.label }
        if let action = shortcutActions.first(where: { $0.name == binding }) { return action.label }
        if case .snippet(let name)? = KeyAction(parsing: binding) {
            return localized("Snippet: %@", name)
        }
        return localized("Custom Shortcut")
    }

    @discardableResult
    func assignShortcut(chord: String, toAction actionName: String, confirmReplacement: (String) -> Bool) -> Bool {
        let normalized = Chord.normalize(chord)
        let globalAction = Self.globalQuickTerminalShortcut.name
        var conflicts: [String] = []
        if let existing = config.bindingTexts[normalized], existing != actionName {
            conflicts.append(Self.actionLabel(for: existing))
        }
        if actionName != globalAction, !config.quickTerminalHotkey.isEmpty,
           Chord.normalize(config.quickTerminalHotkey) == normalized {
            conflicts.append(Self.globalQuickTerminalShortcut.label)
        }
        if !conflicts.isEmpty, !confirmReplacement(conflicts.joined(separator: ", ")) { return false }
        update { config in
            if actionName == globalAction {
                config.removeBinding(chord: normalized)
                config.quickTerminalHotkey = normalized
            } else {
                if Chord.normalize(config.quickTerminalHotkey) == normalized { config.quickTerminalHotkey = "" }
                config.assign(chord: normalized, toAction: actionName)
            }
        }
        return true
    }

    func clearShortcut(for actionName: String) {
        update { config in
            if actionName == Self.globalQuickTerminalShortcut.name { config.quickTerminalHotkey = "" }
            else {
                for (chord, action) in config.bindingTexts where action == actionName { config.removeBinding(chord: chord) }
            }
        }
    }

    func chordLabel(for actionName: String) -> String {
        let chord = actionName == Self.globalQuickTerminalShortcut.name
            ? config.quickTerminalHotkey : config.firstChord(for: actionName) ?? ""
        return chord.isEmpty ? localized("No shortcut") : SettingsModel.display(Chord.normalize(chord))
    }

    static func display(_ chord: String) -> String {
        let symbols = [
            "ctrl": "⌃", "opt": "⌥", "shift": "⇧", "cmd": "⌘",
            "left": "←", "right": "→", "up": "↑", "down": "↓",
            "backspace": "⌫", "delete": "⌦", "return": "↩", "tab": "⇥", "escape": "⎋", "space": "␣",
        ]
        var parts = chord.hasSuffix("++")
            ? chord.dropLast(2).split(separator: "+").map(String.init) + ["+"]
            : chord.split(separator: "+").map(String.init)
        guard let key = parts.popLast() else { return chord }
        return parts.map { symbols[$0] ?? $0 }.joined() + (symbols[key] ?? key.uppercased())
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    private enum Category: CaseIterable, Hashable {
        case appearance, behavior, shortcuts, snippets

        var title: String {
            switch self {
            case .appearance: localized("Appearance")
            case .behavior: localized("Behavior")
            case .shortcuts: localized("Shortcuts")
            case .snippets: localized("Snippets")
            }
        }

        var symbol: String {
            switch self {
            case .appearance: "paintpalette"
            case .behavior: "gearshape"
            case .shortcuts: "keyboard"
            case .snippets: "text.insert"
            }
        }
    }

    @State private var selectedCategory: Category? = .appearance

    private var sidebarWidth: CGFloat {
        let font = NSFontManager.shared.convert(NSFont.preferredFont(forTextStyle: .body), toHaveTrait: .boldFontMask)
        let titleWidth = Category.allCases.map {
            ($0.title as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 0
        return ceil(titleWidth) + 64 // Icon, label spacing and list insets.
    }

    var body: some View {
        HStack(spacing: 0) {
            List(Category.allCases, id: \.self, selection: $selectedCategory) { category in
                Label(category.title, systemImage: category.symbol)
                    .padding(.vertical, 5)
                    .tag(category)
            }
            .listStyle(.sidebar)
            .font(.body)
            .id(model.config.language)
            .frame(width: sidebarWidth)

            Divider()

            Group {
                switch selectedCategory ?? .appearance {
                case .appearance: appearanceTab
                case .behavior: behaviorTab
                case .shortcuts: shortcutsTab
                case .snippets: snippetsTab
                }
            }
            .frame(minWidth: 540, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 740, minHeight: 480)
        .onChange(of: selectedCategory) { _ in model.recordingAction = nil }
    }

    private var themeSelection: Binding<String> {
        Binding(
            get: { model.config.matchingThemeName ?? "Personalizado" },
            set: { name in
                guard let theme = Config.theme(named: name) else { return }
                model.update { $0.apply(theme) }
            }
        )
    }

    private var fontSelection: Binding<String> {
        Binding(
            get: { model.config.fontFamily.isEmpty ? SettingsModel.systemFontLabel : model.config.fontFamily },
            set: { name in
                model.update { $0.fontFamily = name == SettingsModel.systemFontLabel ? "" : name }
            }
        )
    }

    private var appearanceTab: some View {
        Form {
            Section(localized("Theme")) {
                Picker(localized("Theme"), selection: themeSelection) {
                    ForEach(Config.allThemes.map(\.name), id: \.self) { Text($0) }
                    if model.config.matchingThemeName == nil {
                        Text(localized("Custom")).tag("Personalizado")
                    }
                }
                Toggle(localized("Follow system light/dark"), isOn: model.binding(\.followSystemAppearance))
                if model.config.followSystemAppearance {
                    Picker(localized("Light theme"), selection: model.binding(\.lightTheme)) {
                        ForEach(Config.allThemes.map(\.name), id: \.self) { Text($0) }
                    }
                    Picker(localized("Dark theme"), selection: model.binding(\.darkTheme)) {
                        ForEach(Config.allThemes.map(\.name), id: \.self) { Text($0) }
                    }
                }
                Button(localized("Import Theme…")) {
                    model.onImportTheme?()
                }
                ColorPicker(localized("Background"), selection: model.colorBinding(\.background), supportsOpacity: false)
                ColorPicker(localized("Text"), selection: model.colorBinding(\.foreground), supportsOpacity: false)
                ColorPicker(localized("Cursor"), selection: model.colorBinding(\.cursor), supportsOpacity: false)
                ColorPicker(localized("Selection"), selection: model.colorBinding(\.selection), supportsOpacity: false)
                if model.config.ansiHex.count == 16 {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 6) {
                            Text(row == 0 ? "ANSI 0–7" : "ANSI 8–15")
                            Spacer()
                            ForEach(0..<8, id: \.self) { column in
                                ColorPicker("", selection: model.ansiBinding(row * 8 + column), supportsOpacity: false)
                                    .labelsHidden()
                            }
                        }
                    }
                }
            }
            Section(localized("Cursor")) {
                Picker(localized("Shape"), selection: model.binding(\.cursorShape)) {
                    Text(localized("Bar")).tag("bar")
                    Text(localized("Block")).tag("block")
                    Text(localized("Underline")).tag("underline")
                }
                Toggle(localized("Blinks"), isOn: model.binding(\.cursorBlinks))
            }
            Section(localized("Font")) {
                Picker(localized("Family"), selection: fontSelection) {
                    Text(SettingsModel.systemFontLabel).tag(SettingsModel.systemFontLabel)
                    ForEach(model.fontFamilies, id: \.self) { Text($0) }
                }
                Stepper(
                    localized("Size: %ld pt", Int(model.config.fontSize)),
                    value: model.binding(\.fontSize),
                    in: 8...40,
                    step: 1
                )
            }
            Section(localized("Window")) {
                Toggle(localized("Vertical tabs"), isOn: model.binding(\.verticalTabs))
                Toggle(localized("Always show tab bar"), isOn: model.binding(\.alwaysShowTabBar))
                Toggle(localized("Show full directory paths in tabs"), isOn: model.binding(\.showFullTabPaths))
                HStack {
                    Text(localized("Background opacity"))
                    Slider(value: model.binding(\.backgroundOpacity), in: 0.2...1)
                    Text("\(Int((model.config.backgroundOpacity * 100).rounded())) %")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
                Stepper(
                    localized("Padding: %ld pt", Int(model.config.padding)),
                    value: model.binding(\.padding),
                    in: 0...32,
                    step: 1
                )
                Toggle(localized("GPU rendering (Metal, experimental)"), isOn: model.binding(\.gpuRendering))
            }
        }
        .formStyle(.grouped)
    }

    private var notificationsEnabled: Binding<Bool> {
        Binding(
            get: { model.config.notifyAfterSeconds > 0 },
            set: { enabled in model.update { $0.notifyAfterSeconds = enabled ? 10 : 0 } }
        )
    }

    private var behaviorTab: some View {
        Form {
            Section(localized("Language")) {
                Picker(localized("Interface language"), selection: model.binding(\.language)) {
                    ForEach(Language.allCases, id: \.self) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .id(model.config.language)
            }
            Section(localized("Session")) {
                Toggle(localized("Restore tabs and folders on launch"), isOn: model.binding(\.restoreSession))
                Toggle(localized("Also restore the screen text"), isOn: model.binding(\.restoreScrollback))
                    .disabled(!model.config.restoreSession)
            }
            Section(localized("Command line")) {
                Picker(localized("Completion style"), selection: model.binding(\.completionStyle)) {
                    Text(localized("Popup")).tag("popup")
                    Text(localized("Terminal")).tag("terminal")
                }
                Toggle(localized("Click moves the cursor"), isOn: model.binding(\.clickMovesCursor))
                Toggle(localized("Confirm before pasting multiple lines, sudo or rm"), isOn: model.binding(\.confirmRiskyPaste))
                Toggle(localized("Copy on select"), isOn: model.binding(\.copyOnSelect))
                Picker(localized("Option as Meta"), selection: model.binding(\.optionAsMeta)) {
                    Text(localized("Off")).tag("off")
                    Text(localized("Left Option")).tag("left")
                    Text(localized("Right Option")).tag("right")
                    Text(localized("Both")).tag("both")
                }
                Picker(localized("Editor for file:line"), selection: model.binding(\.editor)) {
                    Text(localized("Automatic")).tag("auto")
                    Text("VS Code").tag("code")
                    Text("Cursor").tag("cursor")
                    Text("Zed").tag("zed")
                    Text("Sublime Text").tag("subl")
                    Text("Xcode").tag("xcode")
                }
            }
            Section(localized("Security")) {
                Toggle(localized("Secure keyboard entry"), isOn: model.binding(\.secureKeyboardEntry))
                Toggle(localized("Let programs read the clipboard (OSC 52)"), isOn: model.binding(\.clipboardRead))
            }
            Section(localized("Bell")) {
                Picker(localized("Bell"), selection: model.binding(\.bell)) {
                    Text(localized("None")).tag("none")
                    Text(localized("Sound")).tag("sound")
                    Text(localized("Flash")).tag("visual")
                    Text(localized("Sound and flash")).tag("both")
                }
            }
            Section(localized("Closing")) {
                Toggle(localized("Confirm before closing a window with multiple tabs"), isOn: model.binding(\.confirmCloseMultipleTabs))
                Toggle(localized("Confirm before closing while a command is running"), isOn: model.binding(\.confirmClose))
                Toggle(localized("Quit when the last window closes"), isOn: model.binding(\.quitOnLastWindowClose))
            }
            Section(localized("Quick Terminal")) {
                Picker(localized("Position"), selection: model.binding(\.quickTerminalPosition)) {
                    Text(localized("Top")).tag("top")
                    Text(localized("Bottom")).tag("bottom")
                    Text(localized("Left")).tag("left")
                    Text(localized("Right")).tag("right")
                }
                Picker(localized("Screen"), selection: model.binding(\.quickTerminalScreen)) {
                    Text(localized("Main")).tag("main")
                    Text(localized("Where the pointer is")).tag("mouse")
                }
                HStack {
                    Text(localized("Size"))
                    Slider(value: model.binding(\.quickTerminalSize), in: 0.2...1)
                    Text("\(Int((model.config.quickTerminalSize * 100).rounded())) %")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
                Toggle(localized("Hide when it loses focus"), isOn: model.binding(\.quickTerminalAutohide))
                Toggle(localized("Animate"), isOn: model.binding(\.quickTerminalAnimates))
            }
            Section(localized("Notifications")) {
                Toggle(localized("Notify when a long command finishes"), isOn: notificationsEnabled)
                Toggle(localized("Show notifications sent by programs"), isOn: model.binding(\.programNotifications))
                if model.config.notifyAfterSeconds > 0 {
                    Stepper(
                        localized("After %ld s", model.config.notifyAfterSeconds),
                        value: model.binding(\.notifyAfterSeconds),
                        in: 5...600,
                        step: 5
                    )
                }
            }
            Section(localized("Updates")) {
                Toggle(localized("Check for new versions once a day"), isOn: model.binding(\.checkForUpdates))
            }
            Section(localized("Scrollback")) {
                Stepper(
                    localized("Saved lines: %ld", model.config.scrollback),
                    value: model.binding(\.scrollback),
                    in: 1000...100_000,
                    step: 1000
                )
            }
        }
        .formStyle(.grouped)
    }

    private var shortcutsTab: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(SettingsModel.shortcutActions + [SettingsModel.globalQuickTerminalShortcut], id: \.name) { action in
                        HStack {
                            Text(action.label)
                            Spacer()
                            Button(model.recordingAction == action.name ? localized("Press keys…") : model.chordLabel(for: action.name)) {
                                model.recordingAction = model.recordingAction == action.name ? nil : action.name
                            }
                            .frame(minWidth: 130, alignment: .trailing)
                        }
                    }
                } footer: {
                    Text(localized("Click a shortcut and press the new combination. Esc cancels. Delete clears the shortcut. Text editing shortcuts are changed in config.json."))
                }
            }
            .formStyle(.grouped)
            HStack {
                Button(localized("Reset Shortcuts")) {
                    model.recordingAction = nil
                    model.update { $0.resetBindings(); $0.quickTerminalHotkey = Config().quickTerminalHotkey }
                }
                Spacer()
                Button(localized("Open config.json")) {
                    NSWorkspace.shared.open(Config.fileURL)
                }
            }
            .padding(12)
        }
    }
}

extension SettingsView {
    var snippetsTab: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(model.config.snippets) { snippet in
                        VStack(alignment: .leading, spacing: 10) {
                            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                                GridRow {
                                    Text(localized("Name"))
                                    TextField(localized("Name"), text: model.snippetBinding(snippet.id, \.name),
                                              prompt: Text(localized("Snippet name")))
                                        .labelsHidden()
                                        .textFieldStyle(.roundedBorder)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity)
                                    Button(role: .destructive) {
                                        model.update { $0.snippets.removeAll { $0.id == snippet.id } }
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                    .help(localized("Delete Snippet"))
                                    .accessibilityLabel(localized("Delete Snippet"))
                                }
                                GridRow {
                                    Text(localized("Command"))
                                    TextField(localized("Command"), text: model.snippetBinding(snippet.id, \.command),
                                              prompt: Text(localized("e.g. git status")))
                                        .labelsHidden()
                                        .textFieldStyle(.roundedBorder)
                                        .multilineTextAlignment(.leading)
                                        .font(.system(.body, design: .monospaced))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            Toggle(localized("Run when inserted"), isOn: model.snippetRunsBinding(snippet.id))
                        }
                        .padding(.vertical, 4)
                    }
                } footer: {
                    Text(localized("Snippets appear in the command palette. For a shortcut, use \"snippet:Name\" in keys of config.json."))
                }
            }
            .formStyle(.grouped)
            HStack {
                Button(localized("Add Snippet")) {
                    model.update { config in
                        var number = config.snippets.count + 1
                        while config.snippets.contains(where: { $0.name == "Snippet \(number)" }) { number += 1 }
                        config.snippets.append(Config.Snippet(name: "Snippet \(number)", command: ""))
                    }
                }
                Spacer()
            }
            .padding(12)
        }
    }
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model: SettingsModel
    private var keyMonitor: Any?

    var onChange: ((Config) -> Void)? {
        get { model.onChange }
        set { model.onChange = newValue }
    }

    var isRecordingShortcut: Bool { model.recordingAction != nil }
    var onRecordingChange: ((Bool) -> Void)? {
        get { model.onRecordingChange }
        set { model.onRecordingChange = newValue }
    }

    var onImportTheme: (() -> Void)? {
        get { model.onImportTheme }
        set { model.onImportTheme = newValue }
    }

    init(config: Config) {
        model = SettingsModel(config: config)
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .resizable]
        window.contentMinSize = NSSize(width: 740, height: 480)
        window.setContentSize(NSSize(width: 820, height: 620))
        window.tabbingMode = .disallowed
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        updateTitle()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.captureShortcut(from: event) ? nil : event
        }
    }

    required init?(coder: NSCoder) { nil }

    private func captureShortcut(from event: NSEvent) -> Bool {
        guard event.window === window, let actionName = model.recordingAction else { return false }
        if event.keyCode == 53 {
            model.recordingAction = nil
            return true
        }
        if [51, 117].contains(event.keyCode), event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            model.clearShortcut(for: actionName)
            model.recordingAction = nil
            return true
        }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        guard !modifiers.isEmpty, let chord = Chord.from(event) else { return true }
        if actionName == SettingsModel.globalQuickTerminalShortcut.name, !GlobalHotkey.isSupported(chord: chord) {
            NSSound.beep()
            return true
        }
        defer { model.recordingAction = nil }
        model.assignShortcut(chord: chord, toAction: actionName) { existing in
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = localized("Replace shortcut?")
            let shortcut = SettingsModel.display(chord)
            let destination = SettingsModel.actionLabel(for: actionName)
            alert.informativeText = localized("%1$@ is assigned to “%2$@”. Using it for “%3$@” will remove it from “%2$@”.", shortcut, existing, destination)
            let cancel = alert.addButton(withTitle: localized("Cancel"))
            cancel.keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: localized("Replace Shortcut"))
            return alert.runModal() == .alertSecondButtonReturn
        }
        return true
    }

    func windowWillClose(_ notification: Notification) { model.recordingAction = nil }

    func updateTitle() {
        window?.title = localized("Settings")
    }

    func replaceConfig(_ config: Config) {
        model.config = config
        updateTitle()
    }

    func show(config: Config) {
        model.config = config
        if window?.isVisible != true {
            window?.center()
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
