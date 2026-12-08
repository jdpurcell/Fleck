import AppKit
import XCTest
@testable import Brisa

final class TabShortcutTests: XCTestCase {
    func testNumberedBindingsTakePrecedenceOverLastTab() {
        var config = Config()
        config.resetBindings()
        XCTAssertEqual((0..<7).map { TabShortcuts.label(for: $0, count: 7, config: config) },
                       ["⌘1", "⌘2", "⌘3", "⌘4", "⌘5", "⌘6", "⌘7"])
        XCTAssertEqual(TabShortcuts.label(for: 7, count: 8, config: config), "⌘8")
        XCTAssertEqual(TabShortcuts.label(for: 8, count: 9, config: config), "⌘9")
        XCTAssertNil(TabShortcuts.label(for: 8, count: 11, config: config))
        XCTAssertNil(TabShortcuts.label(for: 9, count: 11, config: config))
        XCTAssertEqual(TabShortcuts.label(for: 10, count: 11, config: config), "⌘9")
    }

    func testMixedModifierBindingsTriggerAllLabels() {
        var config = Config()
        config.resetBindings()
        XCTAssertTrue(TabShortcuts.matchesModifiers(.command, config: config))
        XCTAssertFalse(TabShortcuts.matchesModifiers(.option, config: config))
        XCTAssertFalse(TabShortcuts.matchesModifiers(.control, config: config))
        XCTAssertFalse(TabShortcuts.matchesModifiers([], config: config))
        config.removeBinding(chord: "cmd+7")
        config.setBinding(chord: "opt+7", text: "tab_7")
        XCTAssertTrue(TabShortcuts.matchesModifiers(.command, config: config))
        XCTAssertTrue(TabShortcuts.matchesModifiers(.option, config: config))
        XCTAssertFalse(TabShortcuts.matchesModifiers([.command, .option], config: config))
        XCTAssertTrue(TabShortcuts.matchesModifiers([.command, .capsLock], config: config))
        XCTAssertEqual(TabShortcuts.label(for: 6, count: 7, config: config), "⌥7")
        XCTAssertEqual(TabShortcuts.label(for: 0, count: 7, config: config), "⌘1")
        config.removeBinding(chord: "opt+7")
        config.setBinding(chord: "ctrl+shift+left", text: "tab_7")
        XCTAssertTrue(TabShortcuts.matchesModifiers([.control, .shift], config: config))
        XCTAssertFalse(TabShortcuts.matchesModifiers(.control, config: config))
        XCTAssertEqual(TabShortcuts.label(for: 6, count: 7, config: config), "⌃⇧←")
    }

    @MainActor
    func testBadgesOnlyUseTitleSpaceWhileVisibleInBothLayouts() throws {
        for vertical in [false, true] {
            var config = Config()
            config.resetBindings()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            tab.customTitle = "A very long tab title that will be truncated"
            host.add(tab)
            let window = try XCTUnwrap(host.window)
            func findBar(in view: NSView) -> NSView? {
                if let scroll = view as? NSScrollView, let document = scroll.documentView,
                   document.subviews.contains(where: { $0 is NSButton }) { return document }
                return view.subviews.lazy.compactMap { findBar(in: $0) }.first
            }
            window.contentView?.layoutSubtreeIfNeeded()
            let bar = try XCTUnwrap(findBar(in: XCTUnwrap(window.contentView)))
            let row = try XCTUnwrap(bar.subviews.first { !($0 is NSButton) })
            let title = try XCTUnwrap(row.subviews.first as? NSButton)
            let close = try XCTUnwrap(row.subviews[1] as? NSButton)
            let badge = try XCTUnwrap(row.subviews.first { $0 is NSTextField } as? NSTextField)
            XCTAssertTrue(badge.isHidden)
            let width = title.frame.width
            let focused = window.firstResponder
            host.setTabShortcutHintsVisible(true)
            window.contentView?.layoutSubtreeIfNeeded()
            XCTAssertFalse(badge.isHidden)
            XCTAssertEqual(badge.stringValue, "⌘1")
            let textRect = try XCTUnwrap(badge.cell).drawingRect(forBounds: badge.bounds)
            XCTAssertEqual(textRect.midY, badge.bounds.midY, accuracy: 0.5)
            XCTAssertLessThan(title.frame.width, width)
            XCTAssertLessThan(badge.frame.maxX, close.frame.minX)
            XCTAssertTrue(window.firstResponder === focused)
            host.setTabShortcutHintsVisible(false)
            window.contentView?.layoutSubtreeIfNeeded()
            XCTAssertTrue(badge.isHidden)
            XCTAssertEqual(title.frame.width, width)
        }
    }

    @MainActor
    func testNumberedMenuEntriesAreRemovedWithoutRemovingBindings() {
        var config = Config()
        config.resetBindings()
        let app = NSApplication.shared
        let previous = app.windowsMenu
        defer { app.windowsMenu = previous }
        let menu = MainMenu.build(config: config)
        let actions = menu.items.flatMap { $0.submenu?.items ?? [] }.compactMap { $0.representedObject as? String }
        for number in 1...9 {
            XCTAssertFalse(actions.contains("tab_\(number)"))
            XCTAssertEqual(config.bindings["cmd+\(number)"]?.name, "tab_\(number)")
        }
    }
}
