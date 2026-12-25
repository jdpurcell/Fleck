import AppKit
import XCTest
@testable import Fleck

final class TabPathTitleTests: XCTestCase {
    func testParentPathTrimsBeforeFinalDirectoryName() {
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let path = "~/Downloads/ImageFormats/ColorSpace"
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        XCTAssertEqual(TabPathTitle.truncated(path, width: width(path), font: font), path)
        for expected in ["…geFormats/ColorSpace", "…/ColorSpace", "…ColorSpace", "…ColorS…"] {
            XCTAssertEqual(TabPathTitle.truncated(path, width: width(expected) + 0.1, font: font), expected)
        }
        XCTAssertEqual(TabPathTitle.truncated(path, width: 0, font: font), "")
        XCTAssertEqual(TabPathTitle.truncated("/", width: width("/"), font: font), "/")
        XCTAssertEqual(TabPathTitle.truncated("~", width: width("~"), font: font), "~")
    }

    func testResizingFitsTextAndPreservesUnicodeDirectoryPrefix() {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let path = "~/Documents/Photos/日本e\u{301}ColorSpace"
        let name = (path as NSString).lastPathComponent
        let fullNameWidth = (("…" + name) as NSString).size(withAttributes: [.font: font]).width
        for points in 0...350 {
            let width = CGFloat(points)
            let title = TabPathTitle.truncated(path, width: width, font: font)
            XCTAssertLessThanOrEqual((title as NSString).size(withAttributes: [.font: font]).width, width + 0.01)
            if title != path, width >= fullNameWidth {
                XCTAssertTrue(title.hasSuffix(name), title)
            } else if title.count > 2, title != path {
                XCTAssertTrue(name.hasPrefix(String(title.dropFirst().dropLast())), title)
            }
        }
    }

    @MainActor
    func testSidebarTitleExpandsAgainAndAccountsForShortcutBadge() throws {
        var config = Config()
        config.resetBindings()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        config.verticalTabs = true
        config.showFullTabPaths = true
        config.tabSidebarWidth = 420
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let directory = FileManager.default.homeDirectoryForCurrentUser.path + "/Downloads/ImageFormats/ColorSpace"
        let tab = TerminalTabController(layout: .pane(directory: directory), config: config)
        host.add(tab)
        let root = try XCTUnwrap(host.window?.contentView)
        func findTitle(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.toolTip == directory { return button }
            return view.subviews.lazy.compactMap { findTitle(in: $0) }.first
        }
        let button = try XCTUnwrap(findTitle(in: root))
        root.layoutSubtreeIfNeeded()
        XCTAssertEqual(button.title, "~/Downloads/ImageFormats/ColorSpace")
        config.tabSidebarWidth = 160
        host.apply(config)
        root.layoutSubtreeIfNeeded()
        XCTAssertTrue(button.title.hasPrefix("…"))
        XCTAssertTrue(button.title.hasSuffix("ColorSpace"), button.title)
        host.setTabShortcutHintsVisible(true)
        root.layoutSubtreeIfNeeded()
        XCTAssertTrue(button.title.hasPrefix("…C"), button.title)
        XCTAssertTrue(button.title.hasSuffix("…"), button.title)
        host.setTabShortcutHintsVisible(false)
        config.tabSidebarWidth = 420
        host.apply(config)
        root.layoutSubtreeIfNeeded()
        XCTAssertEqual(button.title, "~/Downloads/ImageFormats/ColorSpace")
        XCTAssertEqual(button.toolTip, directory)
    }

    @MainActor
    func testFullPathsAreOptionalAndCustomAndProgramTitlesTakePrecedence() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        XCTAssertFalse(config.showFullTabPaths)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let tab = TerminalTabController(layout: .pane(directory: home + "/Downloads/ImageFormats/ColorSpace"), config: config)
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        host.add(tab)
        let deadline = Date().addingTimeInterval(3)
        while tab.activePane?.terminal.process.running != true, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertTrue(tab.activePane?.terminal.process.running == true)
        XCTAssertEqual(tab.title, "ColorSpace")
        config.showFullTabPaths = true
        tab.apply(config)
        XCTAssertEqual(tab.title, "~/Downloads/ImageFormats/ColorSpace")
        tab.customTitle = "My tab"
        XCTAssertEqual(tab.title, "My tab")
        tab.customTitle = nil
        let pane = try XCTUnwrap(tab.activePane)
        pane.setTerminalTitle(source: pane.terminal, title: "Running program")
        XCTAssertEqual(tab.title, "Running program")
        config.showFullTabPaths = false
        tab.apply(config)
        XCTAssertEqual(tab.title, "Running program")
    }
}
