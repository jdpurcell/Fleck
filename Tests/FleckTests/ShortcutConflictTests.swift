import AppKit
import XCTest
@testable import Fleck

final class ShortcutConflictTests: XCTestCase {
    @MainActor
    func testCancelPreservesBothBindingsWithoutSaving() {
        var config = Config()
        config.resetBindings()
        let model = SettingsModel(config: config)
        var saves = 0
        model.onChange = { _ in saves += 1 }
        var prompts: [String] = []
        XCTAssertFalse(model.assignShortcut(chord: "cmd+1", toAction: "find") { existing in
            prompts.append(existing)
            return false
        })
        XCTAssertEqual(prompts, [SettingsModel.actionLabel(for: "tab_1")])
        XCTAssertEqual(model.config.bindingTexts, config.bindingTexts)
        XCTAssertEqual(saves, 0)
    }

    @MainActor
    func testConfirmReplacesConflictingChordAndPreviousShortcut() {
        var config = Config()
        config.resetBindings()
        let model = SettingsModel(config: config)
        var saves = 0
        model.onChange = { _ in saves += 1 }
        XCTAssertTrue(model.assignShortcut(chord: "cmd+1", toAction: "find") { _ in true })
        XCTAssertEqual(model.config.bindings["cmd+1"]?.name, "find")
        XCTAssertNil(model.config.firstChord(for: "tab_1"))
        XCTAssertNil(model.config.bindings["cmd+f"])
        XCTAssertEqual(saves, 1)
    }

    @MainActor
    func testFreeAndUnchangedShortcutsDoNotPrompt() {
        var config = Config()
        config.resetBindings()
        let model = SettingsModel(config: config)
        XCTAssertTrue(model.assignShortcut(chord: "cmd+1", toAction: "tab_1") { _ in
            XCTFail("Same action should not prompt")
            return false
        })
        XCTAssertTrue(model.assignShortcut(chord: "ctrl+opt+1", toAction: "tab_1") { _ in
            XCTFail("Unused chord should not prompt")
            return false
        })
        XCTAssertEqual(model.config.firstChord(for: "tab_1"), "ctrl+opt+1")
        XCTAssertNil(model.config.bindings["cmd+1"])
    }
}
