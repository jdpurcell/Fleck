import AppKit
import XCTest
@testable import Brisa

final class CustomBindingTests: XCTestCase {
    func testFileRebindingsReplaceOmittedDefaults() throws {
        var keys = Dictionary(uniqueKeysWithValues: Config.defaultKeys.map { ($0.chord, $0.action) })
        keys["cmd+2"] = nil
        keys["cmd+3"] = nil
        keys["opt+2"] = "tab_2"
        keys["cmd+shift+3"] = "tab_3"
        var config = Config()
        config.resetBindings()
        XCTAssertTrue(config.applyKeyBindings(keys).isEmpty)
        XCTAssertNil(config.bindings["cmd+2"])
        XCTAssertNil(config.bindings["cmd+3"])
        XCTAssertEqual(config.firstChord(for: "tab_2"), "opt+2")
        XCTAssertEqual(config.firstChord(for: "tab_3"), "shift+cmd+3")
        XCTAssertEqual(TabShortcuts.label(for: 1, count: 3, config: config), "⌥2")
        XCTAssertEqual(TabShortcuts.label(for: 2, count: 3, config: config), "⇧⌘3")
        XCTAssertEqual(config.bindings["cmd+1"]?.name, "tab_1")
        let data = try JSONSerialization.data(withJSONObject: config.keyBindingsForSaving)
        let savedKeys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(savedKeys["cmd+2"] as? String, "none")
        XCTAssertEqual(savedKeys["cmd+3"] as? String, "none")
        var reloaded = Config()
        reloaded.resetBindings()
        XCTAssertTrue(reloaded.applyKeyBindings(savedKeys).isEmpty)
        XCTAssertEqual(reloaded.firstChord(for: "tab_2"), "opt+2")
        XCTAssertEqual(reloaded.firstChord(for: "tab_3"), "shift+cmd+3")
        XCTAssertEqual(reloaded.bindingTexts.values.filter { $0 == "tab_2" }.count, 1)
    }

    func testExplicitAliasesAndDisabledBindingsStillWork() {
        var config = Config()
        config.resetBindings()
        XCTAssertTrue(config.applyKeyBindings(["cmd+2": "tab_2", "opt+2": "tab_2"]).isEmpty)
        XCTAssertEqual(config.bindings["cmd+2"]?.name, "tab_2")
        XCTAssertEqual(config.bindings["opt+2"]?.name, "tab_2")
        config.resetBindings()
        XCTAssertTrue(config.applyKeyBindings(["cmd+2": "none", "opt+2": "tab_2"]).isEmpty)
        XCTAssertNil(config.bindings["cmd+2"])
        XCTAssertEqual(config.bindings["opt+2"]?.name, "tab_2")
    }

    func testUnknownAndMalformedEntriesDoNotSuppressDefaults() {
        var config = Config()
        config.resetBindings()
        XCTAssertTrue(config.applyKeyBindings(["opt+2": "future_action"]).isEmpty)
        XCTAssertEqual(config.bindings["cmd+2"]?.name, "tab_2")
        XCTAssertEqual(config.applyKeyBindings(["bogus+2": "tab_2", "opt+3": 123]).count, 2)
        XCTAssertEqual(config.bindings["cmd+2"]?.name, "tab_2")
        XCTAssertEqual(config.bindings["cmd+3"]?.name, "tab_3")
    }

    @MainActor
    func testCustomTabBindingsDispatchKeyboardEvents() throws {
        var config = Config()
        config.resetBindings()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        XCTAssertTrue(config.applyKeyBindings(["opt+2": "tab_2", "shift+cmd+3": "tab_3"]).isEmpty)
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        for _ in 0..<3 {
            host.add(TerminalTabController(layout: .pane(directory: "/tmp"), config: config))
        }
        let window = try XCTUnwrap(host.window)
        let delegate = AppDelegate(config: config, controllers: host.tabs)
        for (code, flags, index): (CGKeyCode, CGEventFlags, Int) in [
            (19, .maskAlternate, 1), (20, [.maskShift, .maskCommand], 2)
        ] {
            let keyboard = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
            keyboard.flags = flags
            let physical = try XCTUnwrap(NSEvent(cgEvent: keyboard))
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: physical.modifierFlags, timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: physical.characters ?? "", charactersIgnoringModifiers: physical.charactersIgnoringModifiers ?? "",
                isARepeat: false, keyCode: code))
            XCTAssertTrue(event.window === window)
            XCTAssertTrue(delegate.handleKeyDown(event))
            XCTAssertTrue(host.selectedTab === host.tabs[index])
            XCTAssertTrue(window.firstResponder === host.tabs[index].activePane?.terminal)
        }
    }

    @MainActor
    func testAllNumberedTabActionsAreEditableInSettings() {
        for number in 1...9 {
            XCTAssertTrue(SettingsModel.shortcutActions.contains { $0.name == "tab_\(number)" })
        }
    }
}
