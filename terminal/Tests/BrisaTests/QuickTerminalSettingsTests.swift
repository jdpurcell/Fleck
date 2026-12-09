import AppKit
import XCTest
@testable import Brisa

final class QuickTerminalSettingsTests: XCTestCase {
    @MainActor
    func testQuittingIsIndependentOfGlobalShortcut() {
        var config = Config()
        XCTAssertFalse(config.quitOnLastWindowClose)
        for shortcut in ["", "ctrl+opt+space"] {
            config.quickTerminalHotkey = shortcut
            for quit in [false, true] {
                config.quitOnLastWindowClose = quit
                let app = AppDelegate(config: config)
                XCTAssertEqual(app.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared), quit)
            }
        }
    }

    func testLegacyOptOutAndEmptyShortcutRemainDisabled() {
        var config = Config()
        config.applyQuickTerminalSettings(["quick_terminal": false, "quick_terminal_hotkey": "ctrl+opt+x"])
        XCTAssertEqual(config.quickTerminalHotkey, "")
        XCTAssertFalse(config.quitOnLastWindowClose)
        config = Config()
        config.applyQuickTerminalSettings(["quick_terminal_hotkey": "", "quit_on_last_window_close": true])
        XCTAssertEqual(config.quickTerminalHotkey, "")
        XCTAssertTrue(config.quitOnLastWindowClose)
        config = Config()
        config.applyQuickTerminalSettings(["quick_terminal": true, "quick_terminal_hotkey": "ctrl+opt+x"])
        XCTAssertEqual(config.quickTerminalHotkey, "ctrl+opt+x")
        XCTAssertFalse(config.quitOnLastWindowClose)
    }

    @MainActor
    func testGlobalShortcutRecordsWithSymbolsAndClearsWithoutAffectingLocalAction() {
        var config = Config()
        config.resetBindings()
        config.quitOnLastWindowClose = true
        config.assign(chord: "cmd+shift+space", toAction: "toggle_quick_terminal")
        let model = SettingsModel(config: config)
        let global = SettingsModel.globalQuickTerminalShortcut.name
        XCTAssertTrue(model.assignShortcut(chord: "control+option+x", toAction: global) { _ in
            XCTFail("Unused chord should not conflict")
            return false
        })
        XCTAssertEqual(model.config.quickTerminalHotkey, "ctrl+opt+x")
        XCTAssertEqual(model.chordLabel(for: global), "⌃⌥X")
        XCTAssertNil(model.config.bindings["ctrl+opt+x"])
        model.clearShortcut(for: global)
        XCTAssertEqual(model.config.quickTerminalHotkey, "")
        XCTAssertEqual(model.chordLabel(for: global), localized("Sin atajo", "No shortcut"))
        XCTAssertEqual(model.config.firstChord(for: "toggle_quick_terminal"), "shift+cmd+space")
        XCTAssertTrue(model.config.quitOnLastWindowClose)
    }

    @MainActor
    func testGlobalAndLocalConflictsRequireConfirmationInBothDirections() {
        var config = Config()
        config.resetBindings()
        let model = SettingsModel(config: config)
        let global = SettingsModel.globalQuickTerminalShortcut.name
        XCTAssertFalse(model.assignShortcut(chord: "cmd+1", toAction: global) { existing in
            XCTAssertEqual(existing, SettingsModel.actionLabel(for: "tab_1"))
            return false
        })
        XCTAssertEqual(model.config.quickTerminalHotkey, config.quickTerminalHotkey)
        XCTAssertEqual(model.config.firstChord(for: "tab_1"), "cmd+1")
        XCTAssertTrue(model.assignShortcut(chord: "cmd+1", toAction: global) { _ in true })
        XCTAssertEqual(model.config.quickTerminalHotkey, "cmd+1")
        XCTAssertNil(model.config.firstChord(for: "tab_1"))
        XCTAssertEqual(model.config.keyBindingsForSaving["cmd+1"], "none")
        XCTAssertFalse(model.assignShortcut(chord: "cmd+1", toAction: "find") { existing in
            XCTAssertEqual(existing, SettingsModel.globalQuickTerminalShortcut.label)
            return false
        })
        XCTAssertEqual(model.config.quickTerminalHotkey, "cmd+1")
        XCTAssertTrue(model.assignShortcut(chord: "cmd+1", toAction: "find") { _ in true })
        XCTAssertEqual(model.config.quickTerminalHotkey, "")
        XCTAssertEqual(model.config.firstChord(for: "find"), "cmd+1")
    }

    @MainActor
    func testClearingRegularShortcutDoesNotRestoreDefaultOnSave() {
        var config = Config()
        config.resetBindings()
        let model = SettingsModel(config: config)
        model.clearShortcut(for: "tab_1")
        XCTAssertNil(model.config.firstChord(for: "tab_1"))
        XCTAssertEqual(model.config.keyBindingsForSaving["cmd+1"], "none")
        XCTAssertEqual(model.config.quickTerminalHotkey, config.quickTerminalHotkey)
    }

    @MainActor
    func testRecordingSuspensionSpansSwitchingBetweenActions() {
        let model = SettingsModel(config: Config())
        var recording: [Bool] = []
        model.onRecordingChange = { recording.append($0) }
        model.recordingAction = SettingsModel.globalQuickTerminalShortcut.name
        model.recordingAction = "find"
        model.recordingAction = nil
        XCTAssertEqual(recording, [true, false])
    }

    func testGlobalShortcutValidationDoesNotRegisterAnySystemHotkeys() {
        XCTAssertTrue(GlobalHotkey.isSupported(chord: "ctrl+opt+space"))
        XCTAssertTrue(GlobalHotkey.isSupported(chord: "command+shift+x"))
        XCTAssertFalse(GlobalHotkey.isSupported(chord: ""))
        XCTAssertFalse(GlobalHotkey.isSupported(chord: "space"))
        XCTAssertFalse(GlobalHotkey.isSupported(chord: "invalid+space"))
        XCTAssertFalse(GlobalHotkey.isSupported(chord: "ctrl+unknown"))
    }
}
