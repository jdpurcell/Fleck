import AppKit
import XCTest
@testable import Fleck

final class TerminalTabsTests: XCTestCase {
    @MainActor
    private func waitForShells(in host: TerminalWindowController,
                               file: StaticString = #filePath, line: UInt = #line) throws {
        func started() -> Bool { host.tabs.flatMap(\.panes).allSatisfy { $0.terminal.process.running } }
        let deadline = Date().addingTimeInterval(3)
        while !started(), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        _ = try XCTUnwrap(started() ? true : nil, "Shells must start after layout", file: file, line: line)
    }

    @MainActor
    func testAccessibleTabsSelectRenameReorderAndCloseInBothLayouts() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let nested = directory.appendingPathComponent("ParentDirectory/VeryLongFinalDirectoryName")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let previousLanguage = Localization.language
        defer { Localization.language = previousLanguage }
        Localization.language = .en
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.showFullTabPaths = true
            config.tabSidebarWidth = 160
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            let second = TerminalTabController(layout: .pane(directory: nested.path), config: config)
            host.add(first)
            host.add(second)
            let root = try XCTUnwrap(host.window?.contentView)
            root.layoutSubtreeIfNeeded()
            func findGroup(_ view: NSView) -> NSView? {
                if view.accessibilityRole() == .tabGroup { return view }
                return view.subviews.lazy.compactMap { findGroup($0) }.first
            }
            let group = try XCTUnwrap(findGroup(root))
            let buttons = try XCTUnwrap(group.accessibilityTabs() as? [NSButton])
            XCTAssertEqual(group.accessibilityLabel(), "Tabs")
            XCTAssertEqual(buttons.count, 2)
            XCTAssertTrue(buttons.allSatisfy { $0.accessibilityRole() == .radioButton })
            XCTAssertEqual(buttons[1].accessibilityLabel(), second.title)
            XCTAssertNotEqual(buttons[1].title, second.title, "The accessible label must retain the truncated path")
            XCTAssertEqual(buttons.map { ($0.accessibilityValue() as? NSNumber)?.boolValue }, [false, true])
            XCTAssertTrue(buttons[0].accessibilityPerformPress())
            XCTAssertTrue(host.selectedTab === first)
            XCTAssertEqual(buttons.map { ($0.accessibilityValue() as? NSNumber)?.boolValue }, [true, false])
            XCTAssertTrue((group.accessibilitySelectedChildren()?.first as? NSButton) === buttons[0])
            host.moveTab(second, toInsertionIndex: 0)
            let reordered = try XCTUnwrap(group.accessibilityTabs() as? [NSButton])
            XCTAssertTrue(reordered[0] === buttons[1])
            XCTAssertTrue(reordered[1] === buttons[0])
            second.customTitle = "Renamed tab"
            host.refreshTabs()
            XCTAssertEqual(buttons[1].accessibilityLabel(), "Renamed tab")
            Localization.language = .es
            host.refreshTabs()
            XCTAssertEqual(group.accessibilityLabel(), "Pestañas")
            Localization.language = .en
            let close = try XCTUnwrap(buttons[1].superview?.subviews.compactMap { $0 as? NSButton }.first { $0 !== buttons[1] })
            XCTAssertEqual(close.accessibilityRole(), .button)
            XCTAssertTrue(close.accessibilityPerformPress())
            XCTAssertEqual(host.tabs.count, 1)
            XCTAssertTrue(host.selectedTab === first)
            XCTAssertEqual(group.accessibilityTabs()?.count, 1)
        }
    }

    @MainActor
    func testTabIndicatorsStayAttachedWhenEarlierTabsCloseOrMove() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let tabs = (0..<4).map { _ in TerminalTabController(layout: .pane(directory: "/tmp"), config: config) }
            tabs.forEach { host.add($0) }
            tabs[1].setTabColor(named: "rojo")
            tabs[2].activePane?.terminal.feed(text: "\u{1b}]7770;start;running command\u{7}")
            tabs[2].updateTabIndicator()
            tabs[3].setTabColor(named: "azul")
            host.select(tabs[3])
            let root = try XCTUnwrap(host.window?.contentView)
            let indicators = try tabs.dropFirst().map { try XCTUnwrap($0.tabAccessory) }
            let rows = try indicators.map { try XCTUnwrap($0.superview) }
            XCTAssertTrue(indicators[1].subviews.contains { $0 is NSProgressIndicator })
            host.closeTab(tabs[0])
            for (indicator, row) in zip(indicators, rows) {
                XCTAssertTrue(indicator.superview === row)
                XCTAssertTrue(indicator.isDescendant(of: root))
            }
            host.moveTab(tabs[2], toInsertionIndex: 0)
            for (indicator, row) in zip(indicators, rows) {
                XCTAssertTrue(indicator.superview === row)
                XCTAssertTrue(indicator.isDescendant(of: root))
            }
        }
    }

    @MainActor
    func testContextMenuTargetsInactiveTabInBothLayouts() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.verticalTabs = vertical
            config.alwaysShowTabBar = true
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            let second = TerminalTabController(layout: .pane(directory: "/"), config: config)
            first.customTitle = "first"
            second.customTitle = "second"
            host.add(first)
            host.add(second)
            host.select(first)
            let window = try XCTUnwrap(host.window)
            func findButton(in view: NSView) -> NSButton? {
                if let button = view as? NSButton, button.title == "second" { return button }
                return view.subviews.lazy.compactMap { findButton(in: $0) }.first
            }
            let button = try XCTUnwrap(findButton(in: XCTUnwrap(window.contentView)))
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: .rightMouseDown, location: button.convert(NSPoint(x: 5, y: 5), to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let menu = try XCTUnwrap(button.menu(for: event))
            XCTAssertTrue(host.selectedTab === first)
            XCTAssertEqual(menu.items.count, 5)
            XCTAssertEqual(menu.items[0].title, localized("Rename Tab…"))
            XCTAssertTrue(menu.items[4].isEnabled)
            let colors = try XCTUnwrap(menu.items[1].submenu)
            if #available(macOS 14.0, *) {
                XCTAssertEqual(colors.presentationStyle, .palette)
                XCTAssertEqual(colors.selectionMode, .selectAny)
                XCTAssertEqual(colors.items.count, TabColor.names.count)
                XCTAssertTrue(colors.selectedItems.isEmpty)
                colors.performActionForItem(at: 0)
                XCTAssertEqual(second.tabColorName, TabColor.names[0])
                XCTAssertNil(first.tabColorName)
                XCTAssertTrue(host.selectedTab === first)
                let updated = try XCTUnwrap(host.tabMenu(for: second)?.items[1].submenu)
                XCTAssertEqual(updated.items[0].state, .on)
                updated.performActionForItem(at: 3)
                XCTAssertEqual(second.tabColorName, TabColor.names[3])
                XCTAssertEqual(updated.selectedItems.count, 1)
                XCTAssertEqual(updated.items[0].state, .off)
                XCTAssertEqual(updated.items[3].state, .on)
                updated.performActionForItem(at: 3)
                XCTAssertNil(second.tabColorName)
                XCTAssertTrue(updated.selectedItems.isEmpty)
                XCTAssertTrue(host.selectedTab === first)
            } else {
                XCTAssertEqual(colors.items.count, TabColor.names.count + 1)
                XCTAssertEqual(colors.items[0].state, .on)
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(colors.items[1].action), to: colors.items[1].target, from: colors.items[1]))
                XCTAssertEqual(second.tabColorName, TabColor.names[0])
                XCTAssertNil(first.tabColorName)
                XCTAssertTrue(host.selectedTab === first)
                let updated = try XCTUnwrap(host.tabMenu(for: second)?.items[1].submenu)
                XCTAssertEqual(updated.items[0].state, .off)
                XCTAssertEqual(updated.items[1].state, .on)
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(updated.items[0].action), to: updated.items[0].target, from: updated.items[0]))
                XCTAssertNil(second.tabColorName)
            }
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(menu.items[3].action), to: menu.items[3].target, from: menu.items[3]))
            XCTAssertEqual(host.tabs.count, 1)
            XCTAssertTrue(host.selectedTab === first)
            XCTAssertNil(second.host)
            XCTAssertEqual(host.tabMenu(for: first)?.items[4].isEnabled, false)
            XCTAssertNil(host.tabMenu(for: second))
        }
    }

    @MainActor
    func testCloseOtherTabsConfirmsTogetherAndCancellationKeepsEverything() throws {
        var config = Config()
        config.shell = "/bin/cat"
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let keeper = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        let running = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        var noConfirmation = config
        noConfirmation.confirmClose = false
        let unprompted = TerminalTabController(layout: .pane(directory: "/tmp"), config: noConfirmation)
        host.add(keeper)
        host.add(running)
        running.split(sideBySide: true)
        host.add(unprompted)
        try waitForShells(in: host)
        keeper.activePane?.terminal.feed(text: "\u{1b}]7770;start;keep running\u{7}")
        running.panes[0].terminal.feed(text: "\u{1b}]7770;start;sleep first\u{7}")
        running.panes[1].terminal.feed(text: "\u{1b}]7770;start;sleep second\u{7}")
        unprompted.activePane?.terminal.feed(text: "\u{1b}]7770;start;no prompt\u{7}")
        host.select(running)
        var confirmations: [[String]] = []
        host.closeOtherTabs(keeping: keeper) { commands in
            confirmations.append(commands)
            return false
        }
        XCTAssertEqual(confirmations, [["sleep first", "sleep second"]])
        XCTAssertEqual(host.tabs.count, 3)
        XCTAssertTrue(host.selectedTab === running)
        XCTAssertTrue(host.tabs.allSatisfy { !$0.closeIsConfirmed && $0.host === host })
        host.closeOtherTabs(keeping: keeper) { commands in
            confirmations.append(commands)
            return true
        }
        XCTAssertEqual(confirmations, [["sleep first", "sleep second"], ["sleep first", "sleep second"]])
        XCTAssertEqual(host.tabs.count, 1)
        XCTAssertTrue(host.selectedTab === keeper)
        XCTAssertTrue(keeper.activePane?.terminal.process.running == true)
        XCTAssertNil(running.host)
        XCTAssertNil(unprompted.host)
    }

    @MainActor
    func testSwitchingLayoutsPreservesSessionsSplitsAndFocus() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        XCTAssertFalse(config.verticalTabs)
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        let second = TerminalTabController(layout: .pane(directory: "/"), config: config)
        host.add(first)
        first.split(sideBySide: true)
        let splitPanes = first.panes
        let focusedPane = try XCTUnwrap(first.activePane)
        let firstProcess = focusedPane.terminal.process
        host.add(second)
        try waitForShells(in: host)
        XCTAssertTrue(host.selectedTab === second)
        XCTAssertTrue(first.container.isHidden)
        XCTAssertTrue(first.activePane === focusedPane)
        XCTAssertNil(first.focusedTerminal)
        XCTAssertTrue(firstProcess?.running == true)
        XCTAssertTrue(host.window?.firstResponder === second.activePane?.terminal)

        for vertical in [true, false, true] {
            config.verticalTabs = vertical
            host.apply(config)
            host.select(first)
            XCTAssertTrue(host.window?.firstResponder === focusedPane.terminal)
            XCTAssertTrue(first.activePane === focusedPane)
            XCTAssertEqual(first.panes.count, 2)
            XCTAssertTrue(first.panes[0] === splitPanes[0])
            XCTAssertTrue(first.panes[1] === splitPanes[1])
            XCTAssertTrue(focusedPane.terminal.process === firstProcess)
            XCTAssertTrue(firstProcess?.running == true)
            XCTAssertGreaterThan(first.container.bounds.width, 200)
            XCTAssertGreaterThan(first.container.bounds.height, 100)
            if vertical {
                XCTAssertGreaterThan(first.container.superview!.frame.minX, 100)
            } else {
                XCTAssertEqual(first.container.superview!.frame.minX, 0)
            }
            host.select(second)
        }
        host.selectAdjacent(forward: true)
        XCTAssertTrue(host.selectedTab === first)
        host.selectAdjacent(forward: false)
        XCTAssertTrue(host.selectedTab === second)

        var closed = 0
        second.onClose = { _ in closed += 1 }
        host.closeTab(second)
        XCTAssertEqual(closed, 1)
        XCTAssertEqual(host.tabs.count, 1)
        XCTAssertTrue(host.selectedTab === first)
        XCTAssertNil(second.host)
        XCTAssertTrue(firstProcess?.running == true)
        XCTAssertTrue(host.window?.firstResponder === focusedPane.terminal)
        host.closeTab(first)
        XCTAssertTrue(host.tabs.isEmpty)
        XCTAssertNil(host.selectedTab)
    }

    @MainActor
    func testSessionSnapshotKeepsTabMetadataAndSelectedIndex() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let first = TerminalTabController(layout: .pane(directory: "/tmp", fontSize: 17), config: config)
        let second = TerminalTabController(layout: .split(sideBySide: false, children: [
            .pane(directory: "/"), .pane(directory: "/tmp")
        ], ratios: [0.4, 0.6]), config: config)
        first.customTitle = "Build"
        first.tabColorName = "azul"
        host.add(first)
        host.add(second)
        second.equalizeAllSplits()
        host.select(first)
        let saved = try XCTUnwrap(host.snapshot())
        let decoded = try JSONDecoder().decode(SessionWindow.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(decoded.selectedTab, 0)
        XCTAssertEqual(decoded.tabs.count, 2)
        XCTAssertEqual(decoded.tabNames, ["Build", nil])
        XCTAssertEqual(decoded.tabColors, ["azul", nil])
        guard case .pane(let directory, let fontSize, _) = decoded.tabs[0] else { return XCTFail("pane") }
        XCTAssertEqual(directory, "/tmp")
        XCTAssertEqual(fontSize, 17)
        guard case .split(let sideBySide, let children, let ratios) = decoded.tabs[1] else { return XCTFail("split") }
        XCTAssertFalse(sideBySide)
        XCTAssertEqual(children.count, 2)
        XCTAssertEqual(try XCTUnwrap(ratios)[0], 0.4, accuracy: 0.02)
        XCTAssertEqual(host.window?.tabbingMode, .disallowed)
    }

    @MainActor
    func testMiddleClickClosesTabsFromBackgroundTitleAndCloseButton() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            for _ in 0..<3 {
                host.add(TerminalTabController(layout: .pane(directory: "/tmp"), config: config))
            }
            let window = try XCTUnwrap(host.window)
            func findBar(in view: NSView) -> NSView? {
                if let scroll = view as? NSScrollView,
                   let document = scroll.documentView,
                   document.identifier?.rawValue == "terminal-tab-bar" { return document }
                return view.subviews.lazy.compactMap { findBar(in: $0) }.first
            }
            let bar = try XCTUnwrap(findBar(in: XCTUnwrap(window.contentView)))
            func event(_ type: NSEvent.EventType, at point: NSPoint) throws -> NSEvent {
                let cgEvent = try XCTUnwrap(CGEvent(mouseEventSource: nil,
                    mouseType: type == .otherMouseDown ? .otherMouseDown : .otherMouseUp,
                    mouseCursorPosition: .zero, mouseButton: .center))
                let origin = try XCTUnwrap(NSEvent(cgEvent: cgEvent)).locationInWindow
                cgEvent.location = NSPoint(x: point.x - origin.x, y: origin.y - point.y)
                let event = try XCTUnwrap(NSEvent(cgEvent: cgEvent))
                XCTAssertEqual(event.buttonNumber, 2)
                XCTAssertEqual(event.locationInWindow, point)
                return event
            }
            for index in 0..<3 {
                window.contentView?.layoutSubtreeIfNeeded()
                let row = try XCTUnwrap(bar.subviews.first { !($0 is NSButton) })
                let target = index == 0 ? row : row.subviews[index - 1]
                let point = target.convert(NSPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
                let count = host.tabs.count
                let selected = host.selectedTab
                target.otherMouseDown(with: try event(.otherMouseDown, at: point))
                XCTAssertEqual(host.tabs.count, count)
                // Releasing outside the tab cancels the gesture.
                target.otherMouseUp(with: try event(.otherMouseUp, at: row.convert(NSPoint(x: -10, y: -10), to: nil)))
                XCTAssertEqual(host.tabs.count, count)
                target.otherMouseDown(with: try event(.otherMouseDown, at: point))
                target.otherMouseUp(with: try event(.otherMouseUp, at: point))
                XCTAssertEqual(host.tabs.count, count - 1)
                if count > 1 {
                    XCTAssertTrue(host.selectedTab === selected)
                    XCTAssertTrue(window.firstResponder === selected?.activePane?.terminal)
                }
            }
        }
    }

    @MainActor
    func testSidebarDragLimitsResetAndPreferredWidthAcrossLayouts() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        config.verticalTabs = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        host.add(tab)
        let window = try XCTUnwrap(host.window)
        let content = try XCTUnwrap(tab.container.superview)
        let divider = try XCTUnwrap(content.superview?.subviews.last)
        XCTAssertEqual(content.frame.minX, Config.defaultTabSidebarWidth)
        var savedWidths: [CGFloat] = []
        host.onSidebarWidthChange = { savedWidths.append($0) }
        func event(_ type: NSEvent.EventType, x: CGFloat, clicks: Int = 1) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 100), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 0))
        }
        divider.mouseDown(with: try event(.leftMouseDown, x: 210))
        divider.mouseDragged(with: try event(.leftMouseDragged, x: 300))
        XCTAssertEqual(content.frame.minX, 300)
        XCTAssertTrue(savedWidths.isEmpty)
        divider.mouseUp(with: try event(.leftMouseUp, x: 300))
        XCTAssertEqual(savedWidths, [300])
        XCTAssertTrue(window.firstResponder === tab.activePane?.terminal)
        host.resizeSidebar(to: 1000)
        XCTAssertEqual(content.frame.minX, 420)
        window.setContentSize(NSSize(width: 480, height: 600))
        XCTAssertEqual(content.frame.minX, 240)
        window.setContentSize(NSSize(width: 920, height: 600))
        XCTAssertEqual(content.frame.minX, 420)
        host.resizeSidebar(to: 0)
        XCTAssertEqual(content.frame.minX, 160)
        divider.mouseDown(with: try event(.leftMouseDown, x: 160, clicks: 2))
        divider.mouseUp(with: try event(.leftMouseUp, x: 160, clicks: 2))
        XCTAssertEqual(content.frame.minX, Config.defaultTabSidebarWidth)
        XCTAssertEqual(savedWidths, [300, Config.defaultTabSidebarWidth])
        config.tabSidebarWidth = 320
        config.verticalTabs = false
        host.apply(config)
        XCTAssertTrue(divider.isHidden)
        XCTAssertEqual(content.frame.minX, 0)
        config.verticalTabs = true
        host.apply(config)
        XCTAssertFalse(divider.isHidden)
        XCTAssertEqual(content.frame.minX, 320)
    }

    @MainActor
    func testSingleTabAutoHidingAndAlwaysShowSettingInBothLayouts() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.verticalTabs = vertical
            XCTAssertFalse(config.alwaysShowTabBar)
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            host.add(first)
            try waitForShells(in: host)
            let window = try XCTUnwrap(host.window)
            let content = try XCTUnwrap(first.container.superview)
            func assertHidden(_ hidden: Bool, file: StaticString = #filePath, line: UInt = #line) {
                XCTAssertEqual(content.frame.minX == 0 && content.frame.height == window.contentLayoutRect.height,
                               hidden, file: file, line: line)
                XCTAssertTrue(window.firstResponder === first.activePane?.terminal, file: file, line: line)
            }
            assertHidden(true)
            let second = TerminalTabController(layout: .pane(directory: "/"), config: config)
            host.add(second)
            host.select(first)
            assertHidden(false)
            host.closeTab(second)
            assertHidden(true)
            config.alwaysShowTabBar = true
            host.apply(config)
            assertHidden(false)
            config.alwaysShowTabBar = false
            host.apply(config)
            assertHidden(true)
            XCTAssertTrue(first.activePane?.terminal.process.running == true)
        }
    }

    @MainActor
    func testReorderingPreservesSessionsSelectionAndSavedOrder() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            let tabs = ["A", "B", "C", "D"].map { title in
                let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
                tab.customTitle = title
                host.add(tab)
                return tab
            }
            try waitForShells(in: host)
            host.select(tabs[1])
            let terminal = try XCTUnwrap(tabs[1].activePane?.terminal)
            let processes = tabs.map { $0.activePane!.terminal.process! }
            var changes = 0
            host.onStateChange = { changes += 1 }
            host.moveTab(tabs[0], toInsertionIndex: 4)
            XCTAssertEqual(host.tabs.map(\.title), ["B", "C", "D", "A"])
            host.moveTab(tabs[3], toInsertionIndex: 0)
            XCTAssertEqual(host.tabs.map(\.title), ["D", "B", "C", "A"])
            host.moveTab(tabs[0], toInsertionIndex: 1)
            XCTAssertEqual(host.tabs.map(\.title), ["D", "A", "B", "C"])
            XCTAssertTrue(host.selectedTab === tabs[1])
            XCTAssertTrue(host.window?.firstResponder === terminal)
            XCTAssertEqual(changes, 3)
            host.moveTab(tabs[0], toInsertionIndex: 2)
            XCTAssertEqual(changes, 3)
            for (index, tab) in tabs.enumerated() {
                XCTAssertTrue(tab.activePane?.terminal.process === processes[index])
                XCTAssertTrue(processes[index].running)
            }
            let saved = try XCTUnwrap(host.snapshot())
            let decoded = try JSONDecoder().decode(SessionWindow.self, from: JSONEncoder().encode(saved))
            XCTAssertEqual(decoded.tabNames, ["D", "A", "B", "C"])
            XCTAssertEqual(decoded.selectedTab, 2)
        }
    }

    @MainActor
    func testSmallMouseMovementStillSelectsTabWithoutReordering() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        let second = TerminalTabController(layout: .pane(directory: "/"), config: config)
        host.add(first)
        host.add(second)
        func findBar(in view: NSView) -> NSView? {
            if let scroll = view as? NSScrollView, let document = scroll.documentView,
               document.identifier?.rawValue == "terminal-tab-bar" { return document }
            return view.subviews.lazy.compactMap { findBar(in: $0) }.first
        }
        let window = try XCTUnwrap(host.window)
        window.contentView?.layoutSubtreeIfNeeded()
        let bar = try XCTUnwrap(findBar(in: XCTUnwrap(window.contentView)))
        let row = try XCTUnwrap(bar.subviews.first { !($0 is NSButton) })
        let title = try XCTUnwrap(row.subviews.first as? NSButton)
        let point = title.convert(NSPoint(x: 10, y: 10), to: nil)
        func event(_ type: NSEvent.EventType, dx: CGFloat = 0) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x + dx, y: point.y),
                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
        }
        title.mouseDown(with: try event(.leftMouseDown))
        title.mouseDragged(with: try event(.leftMouseDragged, dx: 3))
        title.mouseUp(with: try event(.leftMouseUp, dx: 3))
        XCTAssertTrue(host.selectedTab === first)
        XCTAssertTrue(host.tabs[0] === first)
        XCTAssertTrue(host.tabs[1] === second)
        XCTAssertTrue(window.firstResponder === first.activePane?.terminal)
    }

    @MainActor
    func testTabScrollOffsetRestoresAfterSelectionWithoutRevealingActiveTab() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            func makeWindow() -> TerminalWindowController {
                let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
                host.window?.setContentSize(NSSize(width: 900, height: 300))
                for _ in 0..<10 {
                    host.add(TerminalTabController(layout: .pane(directory: "/tmp"), config: config))
                }
                host.select(host.tabs[0])
                return host
            }
            func findScroll(in view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView,
                   scroll.documentView?.identifier?.rawValue == "terminal-tab-bar" { return scroll }
                return view.subviews.lazy.compactMap { findScroll(in: $0) }.first
            }
            let original = makeWindow()
            defer { original.window?.close() }
            let scroll = try XCTUnwrap(findScroll(in: XCTUnwrap(original.window?.contentView)))
            let offset: CGFloat = vertical ? 80 : 300
            let origin = NSPoint(x: vertical ? 0 : offset, y: vertical ? offset : 0)
            scroll.contentView.scroll(to: origin)
            scroll.reflectScrolledClipView(scroll.contentView)
            let saved = try XCTUnwrap(original.snapshot())
            let decoded = try JSONDecoder().decode(SessionWindow.self, from: JSONEncoder().encode(saved))
            XCTAssertEqual(decoded.tabBarScrollOffset, Double(offset))
            XCTAssertEqual(decoded.selectedTab, 0)

            let restored = makeWindow()
            defer { restored.window?.close() }
            restored.restoreTabBarScrollOffset(decoded.tabBarScrollOffset)
            let restoredScroll = try XCTUnwrap(findScroll(in: XCTUnwrap(restored.window?.contentView)))
            XCTAssertEqual(restoredScroll.contentView.bounds.origin, origin)
            XCTAssertTrue(restored.selectedTab === restored.tabs[0])
            let document = try XCTUnwrap(restoredScroll.documentView)
            let firstRow = try XCTUnwrap(document.subviews.first { !($0 is NSButton) })
            XCTAssertFalse(document.visibleRect.intersects(firstRow.frame))
            restored.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
            XCTAssertEqual(restoredScroll.contentView.bounds.origin, origin)
            restored.restoreTabBarScrollOffset(nil)
            XCTAssertEqual(restoredScroll.contentView.bounds.origin, origin)

            var saves = 0
            restored.onStateChange = { saves += 1 }
            let next = NSPoint(x: vertical ? 0 : offset + 10, y: vertical ? offset + 10 : 0)
            restoredScroll.contentView.scroll(to: next)
            XCTAssertGreaterThan(saves, 0)
        }
    }

    @MainActor
    func testNewTabButtonStaysVisibleWhenTabsOverflow() throws {
        for vertical in [false, true] {
            var config = Config()
            config.shell = "/bin/cat"
            config.confirmClose = false
            config.alwaysShowTabBar = true
            config.verticalTabs = vertical
            let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
            defer { host.window?.close() }
            host.window?.setContentSize(NSSize(width: 480, height: 240))
            func findBar(in view: NSView) -> NSView? {
                if let scroll = view as? NSScrollView, let document = scroll.documentView,
                   document.identifier?.rawValue == "terminal-tab-bar" { return document }
                return view.subviews.lazy.compactMap { findBar(in: $0) }.first
            }
            for _ in 0..<12 {
                let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
                host.add(tab)
                host.select(tab)
                let bar = try XCTUnwrap(findBar(in: XCTUnwrap(host.window?.contentView)))
                let strip = try XCTUnwrap(bar.enclosingScrollView?.superview)
                let plus = try XCTUnwrap(strip.subviews.first { $0 is NSButton })
                let row = try XCTUnwrap(bar.subviews.last { !($0 is NSButton) })
                XCTAssertTrue(strip.bounds.contains(plus.frame))
                XCTAssertTrue(bar.visibleRect.contains(row.frame))
                if host.tabs.count == 1 {
                    let rect = strip.convert(row.bounds, from: row)
                    XCTAssertEqual(vertical ? plus.frame.minY - rect.maxY : plus.frame.minX - rect.maxX, 4, accuracy: 0.5)
                }
                XCTAssertTrue(host.selectedTab === tab)
                XCTAssertTrue(host.window?.firstResponder === tab.activePane?.terminal)
            }
            XCTAssertGreaterThan(try XCTUnwrap(host.snapshot()?.tabBarScrollOffset), 0)
            let bar = try XCTUnwrap(findBar(in: XCTUnwrap(host.window?.contentView)))
            let scroll = try XCTUnwrap(bar.enclosingScrollView)
            let strip = try XCTUnwrap(scroll.superview)
            let plus = try XCTUnwrap(strip.subviews.first { $0 is NSButton })
            let pinned = plus.frame
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            host.refreshTabs()
            XCTAssertEqual(plus.frame, pinned)
            XCTAssertEqual(vertical ? strip.bounds.maxY - plus.frame.maxY : strip.bounds.maxX - plus.frame.maxX, 6, accuracy: 0.5)
            XCTAssertFalse(strip.convert(scroll.contentView.bounds, from: scroll.contentView).intersects(plus.frame))

            // Enlarging the window lets + follow the last tab again.
            host.window?.setContentSize(vertical ? NSSize(width: 480, height: 900) : NSSize(width: 2700, height: 240))
            let lastTitle = host.tabs.last!.title
            let lastRow = try XCTUnwrap(bar.subviews.last { view in
                view.subviews.contains { ($0 as? NSButton)?.title == lastTitle }
            })
            let lastRect = strip.convert(lastRow.bounds, from: lastRow)
            XCTAssertEqual(vertical ? plus.frame.minY - lastRect.maxY : plus.frame.minX - lastRect.maxX, 4, accuracy: 0.5)
            host.window?.setContentSize(NSSize(width: 480, height: 240))
            XCTAssertEqual(plus.frame, pinned)
            for tab in host.tabs.dropFirst() { host.closeTab(tab) }
            let firstRow = try XCTUnwrap(bar.subviews.first { !($0 is NSButton) })
            let firstRect = strip.convert(firstRow.bounds, from: firstRow)
            XCTAssertEqual(vertical ? plus.frame.minY - firstRect.maxY : plus.frame.minX - firstRect.maxX, 4, accuracy: 0.5)
        }
    }

    @MainActor
    func testNewTabButtonInsertsAfterActiveTab() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let tabs = (0..<3).map { _ in TerminalTabController(layout: .pane(directory: "/tmp"), config: config) }
        tabs.forEach { host.add($0) }
        host.select(tabs[0])
        var created: TerminalTabController?
        tabs[0].onNewTabRequest = { [weak host] parent in
            let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            created = tab
            host?.add(tab, after: parent)
        }
        func findPlus(in view: NSView) -> NSButton? {
            if let scroll = view as? NSScrollView, scroll.documentView?.identifier?.rawValue == "terminal-tab-bar" {
                return scroll.superview?.subviews.compactMap { $0 as? NSButton }.first
            }
            return view.subviews.lazy.compactMap { findPlus(in: $0) }.first
        }
        let plus = try XCTUnwrap(findPlus(in: XCTUnwrap(host.window?.contentView)))
        plus.performClick(nil)
        let newTab = try XCTUnwrap(created)
        XCTAssertEqual(host.tabs.map(ObjectIdentifier.init), [tabs[0], newTab, tabs[1], tabs[2]].map(ObjectIdentifier.init))
        XCTAssertTrue(host.selectedTab === newTab)
        XCTAssertTrue(host.window?.firstResponder === newTab.activePane?.terminal)
    }

    @MainActor
    func testTabScrollbarGuttersStayStableWhileResizing() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        config.verticalTabs = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        for _ in 0..<9 {
            host.add(TerminalTabController(layout: .pane(directory: "/tmp"), config: config))
        }
        func findTabScroll(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView,
               scroll.documentView?.identifier?.rawValue == "terminal-tab-bar" {
                return scroll
            }
            return view.subviews.lazy.compactMap { findTabScroll(in: $0) }.first
        }
        let window = try XCTUnwrap(host.window)
        let scroll = try XCTUnwrap(findTabScroll(in: XCTUnwrap(window.contentView)))
        let document = try XCTUnwrap(scroll.documentView)
        let row = try XCTUnwrap(document.subviews.first { !($0 is NSButton) })
        XCTAssertEqual(scroll.scrollerStyle, NSScroller.preferredScrollerStyle)
        for style: NSScroller.Style in [.legacy, .overlay] {
            scroll.scrollerStyle = style
            config.verticalTabs = true
            host.apply(config)
            let width = row.frame.width
            for height: CGFloat in [700, 300, 800, 260, 700] {
                window.setContentSize(NSSize(width: 900, height: height))
                window.contentView?.layoutSubtreeIfNeeded()
                XCTAssertEqual(row.frame.width, width, accuracy: 0.5)
                XCTAssertEqual(document.bounds.width, scroll.contentSize.width, accuracy: 0.5)
                if style == .overlay {
                    XCTAssertEqual(document.bounds.width - row.frame.maxX, 6 + 8, accuracy: 0.5)
                }
                let scroller = try XCTUnwrap(scroll.verticalScroller)
                if style == .legacy {
                    XCTAssertFalse(scroll.convert(row.bounds, from: row).intersects(scroll.convert(scroller.bounds, from: scroller)))
                }
            }
            config.verticalTabs = false
            host.apply(config)
            for width: CGFloat in [2000, 500, 1000, 2000] {
                window.setContentSize(NSSize(width: width, height: 600))
                window.contentView?.layoutSubtreeIfNeeded()
                XCTAssertEqual(document.bounds.height - row.frame.maxY, style == .overlay ? 3 + 8 : 3, accuracy: 0.5)
                XCTAssertEqual(document.bounds.height, scroll.contentSize.height, accuracy: 0.5)
                let scroller = try XCTUnwrap(scroll.horizontalScroller)
                if style == .legacy {
                    XCTAssertFalse(scroll.convert(row.bounds, from: row).intersects(scroll.convert(scroller.bounds, from: scroller)))
                }
            }
        }
    }

    @MainActor
    func testBackgroundProcessExitKeepsSelectedTabAndFocus() throws {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let background = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        let foreground = TerminalTabController(layout: .pane(directory: "/"), config: config)
        host.add(background)
        host.add(foreground)
        try waitForShells(in: host)
        let process = try XCTUnwrap(background.activePane?.terminal.process)
        process.terminate()
        let deadline = Date().addingTimeInterval(3)
        while host.tabs.count > 1, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(host.tabs.count, 1)
        XCTAssertTrue(host.selectedTab === foreground)
        XCTAssertTrue(host.window?.firstResponder === foreground.activePane?.terminal)
        XCTAssertTrue(foreground.activePane?.terminal.process.running == true)
        XCTAssertNil(background.host)
    }

    @MainActor
    func testWindowCloseConfirmationsRespectOrderCancellationAndQuit() throws {
        _ = NSApplication.shared
        var config = Config()
        XCTAssertTrue(config.confirmCloseMultipleTabs)
        config.shell = "/bin/cat"
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        defer { host.window?.close() }
        let first = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
        host.add(first)
        XCTAssertTrue(host.confirmClosingWindow(confirmTabs: { _ in
            XCTFail("A single tab must not trigger the multiple-tabs prompt")
            return false
        }, confirmCommands: { $0.isEmpty }))

        host.add(TerminalTabController(layout: .pane(directory: "/tmp"), config: config))
        let terminal = try XCTUnwrap(first.activePane?.terminal)
        terminal.feed(text: "\u{1b}]7770;start;sleep 60\u{7}")
        XCTAssertFalse(first.runningCommands.isEmpty)
        var prompts: [String] = []
        XCTAssertFalse(host.confirmClosingWindow(confirmTabs: { count in
            XCTAssertEqual(count, 2)
            prompts.append("tabs")
            return false
        }, confirmCommands: { _ in
            XCTFail("Canceling the first prompt must stop closing")
            return true
        }))
        XCTAssertEqual(prompts, ["tabs"])
        XCTAssertEqual(host.tabs.count, 2)
        for allowCommands in [false, true] {
            prompts = []
            XCTAssertEqual(host.confirmClosingWindow(confirmTabs: { _ in
                prompts.append("tabs")
                return true
            }, confirmCommands: { commands in
                XCTAssertFalse(commands.isEmpty)
                prompts.append("commands")
                return allowCommands
            }), allowCommands)
            XCTAssertEqual(prompts, ["tabs", "commands"])
        }

        config.confirmCloseMultipleTabs = false
        host.apply(config)
        XCTAssertTrue(host.confirmClosingWindow(confirmTabs: { _ in
            XCTFail("The multiple-tabs confirmation is disabled")
            return false
        }, confirmCommands: { !$0.isEmpty }))
        config.confirmCloseMultipleTabs = true
        host.apply(config)
        // AppDelegate preconfirms tabs only after its quit confirmation succeeds.
        host.tabs.forEach { $0.closeIsConfirmed = true }
        XCTAssertTrue(host.confirmClosingWindow(confirmTabs: { _ in
            XCTFail("Quitting must skip the multiple-tabs confirmation")
            return false
        }, confirmCommands: { _ in
            XCTFail("Quitting already confirmed running commands")
            return false
        }))
    }

    @MainActor
    func testClosingWindowTerminatesAllTabsAndQuickTerminalStaysSeparate() {
        var config = Config()
        config.shell = "/bin/cat"
        config.confirmClose = false
        config.alwaysShowTabBar = true
        config.verticalTabs = true
        let host = TerminalWindowController(config: config, frame: nil, isQuickTerminal: false)
        var closed = 0
        for _ in 0..<2 {
            let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config)
            tab.onClose = { _ in closed += 1 }
            host.add(tab)
        }
        host.window?.close()
        XCTAssertEqual(closed, 2)
        XCTAssertTrue(host.tabs.isEmpty)
        XCTAssertNil(host.selectedTab)

        let quick = TerminalWindowController(config: config, frame: nil, isQuickTerminal: true)
        defer { quick.window?.close() }
        let tab = TerminalTabController(layout: .pane(directory: "/tmp"), config: config, isQuickTerminal: true)
        quick.add(tab)
        XCTAssertTrue(quick.window is QuickTerminalWindow)
        XCTAssertEqual(tab.container.frame.minX, 0)
        XCTAssertEqual(tab.container.frame.height, quick.window?.contentLayoutRect.height)
    }
}
