import AppKit

final class QuickTerminalWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// A real window containing independently running terminal tabs.
final class TerminalWindowController: NSWindowController, NSWindowDelegate {
    private(set) var tabs: [TerminalTabController] = []
    private(set) var selectedTab: TerminalTabController?
    private var showsTabBar: Bool { !isQuickTerminal && (config.alwaysShowTabBar || tabs.count > 1) }
    let isQuickTerminal: Bool
    private var config: Config
    private let blurView = NSVisualEffectView()
    private let tintView = NSView()
    private let workspace = NSView()
    private let content = NSView()
    private let tabStrip = TabStripContainer()
    private let tabScroll = NSScrollView()
    private let tabBar = TerminalTabBar()
    private let sidebarResizeHandle = SidebarResizeHandle()
    private let horizontalTabDivider = HorizontalTabDivider()
    private var sidebarWidthConstraint: NSLayoutConstraint?
    private var tabBarHeightConstraint: NSLayoutConstraint?
    private let titleLabel = NSTextField(labelWithString: "")
    private var layoutConstraints: [NSLayoutConstraint] = []
    private var responderObservation: NSKeyValueObservation?
    private var tabScrollObservation: NSObjectProtocol?
    private var shortcutHintTimer: Timer?
    private var shortcutModifiers: NSEvent.ModifierFlags = []
    private var showsShortcutHints = false
    var onClose: (() -> Void)?
    var onStateChange: (() -> Void)?
    var onSidebarWidthChange: ((CGFloat) -> Void)?

    init(config: Config, frame savedFrame: NSRect?, isQuickTerminal: Bool) {
        self.config = config
        self.isQuickTerminal = isQuickTerminal
        let frame = NSRect(x: 0, y: 0, width: 920, height: 580)
        let window = (isQuickTerminal ? QuickTerminalWindow.self : NSWindow.self).init(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.tabbingMode = .disallowed
        if isQuickTerminal {
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        }
        window.title = "Fleck"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 480, height: 240)
        let backdrop = NSView(frame: frame)
        window.contentView = backdrop
        super.init(window: window)
        window.delegate = self

        for layer in [blurView, tintView] {
            layer.frame = backdrop.bounds
            layer.autoresizingMask = [.width, .height]
            backdrop.addSubview(layer)
        }
        blurView.blendingMode = .behindWindow
        blurView.state = .active
        tintView.wantsLayer = true
        workspace.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(workspace)
        NSLayoutConstraint.activate([
            workspace.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            workspace.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            workspace.topAnchor.constraint(equalTo: (window.contentLayoutGuide as! NSLayoutGuide).topAnchor),
            workspace.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
        ])
        for view in [tabStrip, content] {
            view.translatesAutoresizingMaskIntoConstraints = false
            workspace.addSubview(view)
        }
        tabStrip.addSubview(tabScroll)
        tabStrip.addSubview(tabBar.newButton)
        horizontalTabDivider.translatesAutoresizingMaskIntoConstraints = false
        workspace.addSubview(horizontalTabDivider)
        sidebarResizeHandle.translatesAutoresizingMaskIntoConstraints = false
        workspace.addSubview(sidebarResizeHandle)
        sidebarResizeHandle.widthProvider = { [weak self] in self?.tabStrip.frame.width ?? Config.defaultTabSidebarWidth }
        sidebarResizeHandle.onResize = { [weak self] width in self?.resizeSidebar(to: width) }
        sidebarResizeHandle.onResizeEnd = { [weak self] in
            guard let self else { return }
            self.onSidebarWidthChange?(self.config.tabSidebarWidth)
        }
        sidebarResizeHandle.onReset = { [weak self] in
            guard let self else { return }
            self.resizeSidebar(to: Config.defaultTabSidebarWidth)
            self.onSidebarWidthChange?(self.config.tabSidebarWidth)
        }
        tabScroll.drawsBackground = false
        tabScroll.borderType = .noBorder
        tabScroll.autohidesScrollers = false
        tabScroll.documentView = tabBar
        tabScroll.contentView.postsBoundsChangedNotifications = true
        tabScrollObservation = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: tabScroll.contentView, queue: .main
        ) { [weak self] _ in self?.onStateChange?() }
        tabBar.onSelect = { [weak self] tab in self?.select(tab) }
        tabBar.onClose = { [weak self] tab in self?.closeTab(tab) }
        tabBar.onMenu = { [weak self] tab in self?.tabMenu(for: tab) }
        tabBar.onReorder = { [weak self] tab, index in self?.moveTab(tab, toInsertionIndex: index) }
        tabBar.onNew = { [weak self] in
            guard let tab = self?.selectedTab else { return }
            tab.onNewTabRequest?(tab)
        }
        if let titlebar = window.standardWindowButton(.closeButton)?.superview {
            titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            titlebar.addSubview(titleLabel)
            NSLayoutConstraint.activate([
                titleLabel.centerXAnchor.constraint(equalTo: titlebar.centerXAnchor),
                titleLabel.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),
            ])
        }
        updateLayout()
        applyAppearance()
        if let savedFrame, savedFrame.width >= 320, savedFrame.height >= 200 {
            window.setFrame(savedFrame, display: false)
        } else {
            window.center()
        }
        responderObservation = window.observe(\.firstResponder) { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.selectedTab?.panes.forEach { $0.clearSearchHighlightIfFindClosed() }
            }
        }
    }

    deinit {
        shortcutHintTimer?.invalidate()
        if let tabScrollObservation { NotificationCenter.default.removeObserver(tabScrollObservation) }
    }

    required init?(coder: NSCoder) { nil }

    func add(_ tab: TerminalTabController, after parent: TerminalTabController? = nil) {
        tab.host = self
        if let index = tabs.firstIndex(where: { $0 === parent }) {
            tabs.insert(tab, at: index + 1)
        } else {
            tabs.append(tab)
        }
        tab.container.frame = content.bounds
        tab.container.autoresizingMask = [.width, .height]
        content.addSubview(tab.container)
        select(tab)
        // Finish attaching restored tabs and applying their layout before a
        // shell can draw a prompt using an intermediate terminal size.
        DispatchQueue.main.async { [weak tab] in tab?.startShells() }
    }

    func select(_ tab: TerminalTabController) {
        guard tabs.contains(where: { $0 === tab }) else { return }
        if selectedTab !== tab {
            selectedTab?.panes.forEach { $0.terminal.dismissCompletions() }
        }
        selectedTab = tab
        tabs.forEach { $0.container.isHidden = $0 !== tab }
        window?.contentView?.layoutSubtreeIfNeeded()
        applyAppearance()
        tab.didSelect()
        refreshTabs()
        if showsTabBar { tabBar.reveal(tab, in: tabs) }
        onStateChange?()
    }

    func selectAdjacent(forward: Bool) {
        guard let index = tabs.firstIndex(where: { $0 === selectedTab }), tabs.count > 1 else { return }
        select(tabs[(index + (forward ? 1 : tabs.count - 1)) % tabs.count])
    }

    func moveTab(_ tab: TerminalTabController, toInsertionIndex insertionIndex: Int) {
        guard let source = tabs.firstIndex(where: { $0 === tab }) else { return }
        let destination = min(max(insertionIndex > source ? insertionIndex - 1 : insertionIndex, 0), tabs.count - 1)
        guard source != destination else { return }
        tabs.remove(at: source)
        tabs.insert(tab, at: destination)
        refreshTabs()
        tabBar.reveal(tab, in: tabs)
        onStateChange?()
    }

    func closeTab(_ tab: TerminalTabController) {
        guard let index = tabs.firstIndex(where: { $0 === tab }),
              tab.closeIsConfirmed || tab.confirmClosing(tab.panes) else { return }
        if tabs.count == 1 {
            tab.closeIsConfirmed = true
            window?.performClose(nil)
            return
        }
        let wasSelected = tab === selectedTab
        tabs.remove(at: index)
        tab.container.removeFromSuperview()
        tab.terminate()
        tab.host = nil
        if wasSelected {
            select(tabs[min(index, tabs.count - 1)])
        } else {
            refreshTabs()
            onStateChange?()
        }
    }

    func tabMenu(for tab: TerminalTabController) -> NSMenu? {
        guard tabs.contains(where: { $0 === tab }) else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ClosureMenuItem(title: localized("Rename Tab…")) { [weak self, weak tab] in
            guard let self, let tab else { return }
            self.select(tab)
            tab.promptForTabName()
        })
        let colors: NSMenu
        if #available(macOS 14.0, *) {
            var selection = TabColor.names.firstIndex { $0 == tab.tabColorName }
            let titles = TabColor.names.map { name in
                let display = TabColor.displayName(of: name)
                return display.prefix(1).uppercased() + display.dropFirst()
            }
            colors = NSMenu.palette(colors: TabColor.names.map { TabColor.color(named: $0)! }, titles: titles) { [weak tab] palette in
                // The native palette toggles a swatch before calling us. Keep
                // that ability to clear it, but allow only one color at a time.
                let selected = palette.selectedItems.first { $0.tag != selection }
                selection = selected?.tag
                for item in palette.items { item.state = item === selected ? .on : .off }
                tab?.setTabColor(named: selection.map { TabColor.names[$0] })
            }
            colors.title = localized("Tab Color")
            colors.autoenablesItems = false
            for (index, item) in colors.items.enumerated() {
                item.tag = index
                item.state = index == selection ? .on : .off
            }
        } else {
            colors = NSMenu(title: localized("Tab Color"))
            colors.autoenablesItems = false
            let none = ClosureMenuItem(title: localized("None", table: "TabColors")) { [weak tab] in tab?.setTabColor(named: nil) }
            none.state = tab.tabColorName == nil ? .on : .off
            colors.addItem(none)
            for name in TabColor.names {
                let display = TabColor.displayName(of: name)
                let item = ClosureMenuItem(title: display.prefix(1).uppercased() + display.dropFirst()) { [weak tab] in
                    tab?.setTabColor(named: name)
                }
                item.state = tab.tabColorName == name ? .on : .off
                colors.addItem(item)
            }
        }
        let colorItem = NSMenuItem(title: colors.title, action: nil, keyEquivalent: "")
        colorItem.submenu = colors
        menu.addItem(colorItem)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: localized("Close Tab")) { [weak self, weak tab] in
            if let tab { self?.closeTab(tab) }
        })
        let others = ClosureMenuItem(title: localized("Close Other Tabs")) { [weak self, weak tab] in
            if let tab { self?.closeOtherTabs(keeping: tab) }
        }
        others.isEnabled = tabs.count > 1
        menu.addItem(others)
        return menu
    }

    func closeOtherTabs(keeping tab: TerminalTabController,
                        confirm: ([String]) -> Bool = CloseConfirmation.confirm) {
        guard tabs.contains(where: { $0 === tab }) else { return }
        let others = tabs.filter { $0 !== tab }
        guard !others.isEmpty else { return }
        let commands = others.filter { !$0.closeIsConfirmed && $0.config.confirmClose }.flatMap(\.runningCommands)
        guard confirm(commands) else { return }
        select(tab)
        for other in others {
            other.closeIsConfirmed = true
            closeTab(other)
        }
    }

    func apply(_ config: Config) {
        let changedLayout = self.config.verticalTabs != config.verticalTabs
            || self.config.alwaysShowTabBar != config.alwaysShowTabBar
        let changedWidth = self.config.tabSidebarWidth != config.tabSidebarWidth
        let bindingsChanged = self.config.bindingTexts != config.bindingTexts
        self.config = config
        if bindingsChanged {
            updateTabShortcutModifiers([])
            if window?.isKeyWindow == true { updateTabShortcutModifiers(NSEvent.modifierFlags) }
        }
        if changedLayout { updateLayout() }
        else if changedWidth { updateSidebarWidth() }
        applyAppearance()
        refreshTabs()
        if changedLayout, showsTabBar, let selectedTab {
            tabBar.reveal(selectedTab, in: tabs)
        }
    }

    private func clampedSidebarWidth(_ width: CGFloat) -> CGFloat {
        let availableWidth = window?.contentLayoutRect.width ?? workspace.bounds.width
        return min(max(width, 160), min(420, max(160, availableWidth - 240)))
    }

    func resizeSidebar(to width: CGFloat) {
        guard config.verticalTabs, showsTabBar else { return }
        config.tabSidebarWidth = clampedSidebarWidth(width)
        updateSidebarWidth()
    }

    private func updateSidebarWidth() {
        sidebarWidthConstraint?.constant = clampedSidebarWidth(config.tabSidebarWidth)
        window?.contentView?.layoutSubtreeIfNeeded()
        refreshTabs()
    }

    private func updateLayout() {
        NSLayoutConstraint.deactivate(layoutConstraints)
        sidebarWidthConstraint = nil
        tabBarHeightConstraint = nil
        sidebarResizeHandle.isHidden = !showsTabBar || !config.verticalTabs
        horizontalTabDivider.isHidden = !showsTabBar || config.verticalTabs
        tabStrip.isHidden = !showsTabBar
        tabScroll.isHidden = !showsTabBar
        var constraints = [
            content.trailingAnchor.constraint(equalTo: workspace.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: workspace.bottomAnchor),
        ]
        if !showsTabBar {
            constraints += [
                content.leadingAnchor.constraint(equalTo: workspace.leadingAnchor),
                content.topAnchor.constraint(equalTo: workspace.topAnchor),
            ]
        } else if config.verticalTabs {
            let width = tabStrip.widthAnchor.constraint(equalToConstant: clampedSidebarWidth(config.tabSidebarWidth))
            sidebarWidthConstraint = width
            constraints += [
                width,
                sidebarResizeHandle.centerXAnchor.constraint(equalTo: tabStrip.trailingAnchor),
                sidebarResizeHandle.widthAnchor.constraint(equalToConstant: 6),
                sidebarResizeHandle.topAnchor.constraint(equalTo: workspace.topAnchor),
                sidebarResizeHandle.bottomAnchor.constraint(equalTo: workspace.bottomAnchor),
                tabStrip.leadingAnchor.constraint(equalTo: workspace.leadingAnchor),
                tabStrip.topAnchor.constraint(equalTo: workspace.topAnchor),
                tabStrip.bottomAnchor.constraint(equalTo: workspace.bottomAnchor),
                content.leadingAnchor.constraint(equalTo: tabStrip.trailingAnchor),
                content.topAnchor.constraint(equalTo: workspace.topAnchor),
            ]
        } else {
            let height = tabStrip.heightAnchor.constraint(equalToConstant: TerminalTabBar.horizontalHeight(for: tabScroll.scrollerStyle))
            tabBarHeightConstraint = height
            constraints += [
                height,
                horizontalTabDivider.leadingAnchor.constraint(equalTo: workspace.leadingAnchor),
                horizontalTabDivider.trailingAnchor.constraint(equalTo: workspace.trailingAnchor),
                horizontalTabDivider.bottomAnchor.constraint(equalTo: tabStrip.bottomAnchor),
                horizontalTabDivider.heightAnchor.constraint(equalToConstant: 1),
                tabStrip.leadingAnchor.constraint(equalTo: workspace.leadingAnchor),
                tabStrip.trailingAnchor.constraint(equalTo: workspace.trailingAnchor),
                tabStrip.topAnchor.constraint(equalTo: workspace.topAnchor),
                content.leadingAnchor.constraint(equalTo: workspace.leadingAnchor),
                content.topAnchor.constraint(equalTo: tabStrip.bottomAnchor),
            ]
        }
        layoutConstraints = constraints
        NSLayoutConstraint.activate(constraints)
        tabScroll.hasVerticalScroller = config.verticalTabs
        tabScroll.hasHorizontalScroller = !config.verticalTabs
        window?.contentView?.layoutSubtreeIfNeeded()
        refreshTabs()
    }

    func applyAppearance() {
        guard let window else { return }
        let appearance = selectedTab?.config ?? config
        window.isOpaque = !appearance.isTranslucent
        window.appearance = NSAppearance(named: appearance.usesDarkBackground ? .darkAqua : .aqua)
        blurView.material = appearance.usesDarkBackground ? .hudWindow : .underWindowBackground
        blurView.isHidden = !appearance.isTranslucent
        window.backgroundColor = appearance.isTranslucent ? .clear : appearance.background
        tintView.layer?.backgroundColor = appearance.background.withAlphaComponent(appearance.backgroundOpacity).cgColor
        titleLabel.textColor = appearance.foreground.withAlphaComponent(0.45)
    }

    func refreshTabs() {
        window?.title = selectedTab?.title ?? "Fleck"
        titleLabel.stringValue = window?.title ?? "Fleck"
        if tabScroll.isHidden == showsTabBar {
            updateLayout()
            return
        }
        guard showsTabBar else { return }
        if let height = tabBarHeightConstraint {
            let value = TerminalTabBar.horizontalHeight(for: tabScroll.scrollerStyle)
            if height.constant != value {
                height.constant = value
                window?.contentView?.layoutSubtreeIfNeeded()
            }
        }
        // Leave a stationary slot for +; when tabs fit, it sits in the blank
        // space immediately after them instead of at the edge of the strip.
        let size = tabStrip.bounds.size
        tabScroll.frame = NSRect(x: 0, y: 0,
                                 width: max(0, size.width - (config.verticalTabs ? 0 : 40)),
                                 height: max(0, size.height - (config.verticalTabs ? 44 : 0)))
        tabScroll.tile()
        tabBar.update(tabs: tabs, selected: selectedTab, vertical: config.verticalTabs,
                      viewport: tabScroll.contentSize, scrollerStyle: tabScroll.scrollerStyle,
                      showShortcuts: showsShortcutHints, config: selectedTab?.config ?? config)
    }

    func snapshot(savingScrollback: Bool = false) -> SessionWindow? {
        guard let window else { return nil }
        return SessionWindow(
            frame: NSStringFromRect(window.frame),
            tabs: tabs.map { $0.snapshot(savingScrollback: savingScrollback) },
            selectedTab: tabs.firstIndex { $0 === selectedTab } ?? 0,
            tabNames: tabs.map(\.customTitle),
            tabColors: tabs.map(\.tabColorName),
            tabProfiles: tabs.map { $0.profileIsManual ? $0.profileName : nil },
            tabBarScrollOffset: Double(config.verticalTabs ? tabScroll.contentView.bounds.minY : tabScroll.contentView.bounds.minX)
        )
    }

    func restoreTabBarScrollOffset(_ offset: Double?) {
        guard let offset, offset.isFinite else { return }
        window?.contentView?.layoutSubtreeIfNeeded()
        refreshTabs()
        let viewport = tabScroll.contentView.bounds.size
        var origin = NSPoint.zero
        if config.verticalTabs {
            origin.y = min(max(CGFloat(offset), 0), max(0, tabBar.bounds.height - viewport.height))
        } else {
            origin.x = min(max(CGFloat(offset), 0), max(0, tabBar.bounds.width - viewport.width))
        }
        tabScroll.contentView.scroll(to: origin)
        tabScroll.reflectScrolledClipView(tabScroll.contentView)
    }

    func updateTabShortcutModifiers(_ flags: NSEvent.ModifierFlags) {
        let modifiers = window?.isKeyWindow == true ? flags.intersection(TabShortcuts.modifierMask) : []
        guard modifiers != shortcutModifiers else { return }
        shortcutModifiers = modifiers
        shortcutHintTimer?.invalidate()
        shortcutHintTimer = nil
        setTabShortcutHintsVisible(false)
        guard window?.isKeyWindow == true, TabShortcuts.matchesModifiers(modifiers, config: config) else { return }
        let timer = Timer(timeInterval: 1, repeats: false) { [weak self] _ in
            guard let self, self.window?.isKeyWindow == true,
                  NSEvent.modifierFlags.intersection(TabShortcuts.modifierMask) == self.shortcutModifiers else { return }
            self.setTabShortcutHintsVisible(true)
        }
        RunLoop.main.add(timer, forMode: .common)
        shortcutHintTimer = timer
    }

    func setTabShortcutHintsVisible(_ visible: Bool) {
        guard showsShortcutHints != visible else { return }
        showsShortcutHints = visible
        refreshTabs()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        selectedTab?.didSelect()
        updateTabShortcutModifiers(NSEvent.modifierFlags)
    }

    func windowDidResignKey(_ notification: Notification) {
        updateTabShortcutModifiers([])
        guard let tab = selectedTab else { return }
        tab.onResignKey?(tab)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        confirmClosingWindow()
    }

    func confirmClosingWindow(confirmTabs: (Int) -> Bool = CloseConfirmation.confirmTabs,
                              confirmCommands: ([String]) -> Bool = CloseConfirmation.confirm) -> Bool {
        // Quitting preconfirms all tabs after the app-wide running-command check.
        guard !tabs.allSatisfy(\.closeIsConfirmed) else { return true }
        if config.confirmCloseMultipleTabs, tabs.count > 1, !confirmTabs(tabs.count) { return false }
        let commands = tabs.filter { !$0.closeIsConfirmed && $0.config.confirmClose }.flatMap(\.runningCommands)
        return confirmCommands(commands)
    }

    func windowWillClose(_ notification: Notification) {
        let closing = tabs
        tabs = []
        selectedTab = nil
        closing.forEach {
            $0.terminate()
            $0.host = nil
        }
        onClose?()
    }

    func windowDidResize(_ notification: Notification) {
        window?.contentView?.layoutSubtreeIfNeeded()
        updateSidebarWidth()
        onStateChange?()
    }

    func windowDidMove(_ notification: Notification) {
        onStateChange?()
    }
}

private final class TabStripContainer: NSView {
    override var isFlipped: Bool { true }
}

private final class TerminalTabBar: NSView {
    // Expanded overlay scrollers may cover the outer edges of tabs.
    static let scrollbarGutter: CGFloat = 8

    static func horizontalHeight(for style: NSScroller.Style) -> CGFloat {
        40 + (style == .overlay ? scrollbarGutter : NSScroller.scrollerWidth(for: .regular, scrollerStyle: style))
    }

    override var isFlipped: Bool { true }
    var onSelect: ((TerminalTabController) -> Void)?
    var onClose: ((TerminalTabController) -> Void)?
    var onMenu: ((TerminalTabController) -> NSMenu?)?
    var onNew: (() -> Void)?
    var onReorder: ((TerminalTabController, Int) -> Void)?
    static let dragType = NSPasteboard.PasteboardType("com.jdpurcell.fleck.tab")
    private var vertical = false
    private var insertionIndex: Int?
    private var dragLocation: NSPoint?
    private weak var activeDraggedTab: TerminalTabController?
    private var scrollTimer: Timer?
    private let insertionMarker = TabInsertionMarker()
    private var rows: [TerminalTabRow] = []
    let newButton = TabButton()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        newButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: localized("New Tab"))
        newButton.isBordered = false
        newButton.target = self
        newButton.action = #selector(newTab)
        newButton.toolTip = localized("New Tab")
        identifier = NSUserInterfaceItemIdentifier("terminal-tab-bar")
        setAccessibilityElement(true)
        setAccessibilityRole(.tabGroup)
        registerForDraggedTypes([Self.dragType])
        insertionMarker.wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    deinit { scrollTimer?.invalidate() }

    private func draggedTab(from sender: NSDraggingInfo) -> TerminalTabController? {
        guard let source = sender.draggingSource as? TerminalTabRow, source.superview === self,
              let tab = source.draggedTab, rows.contains(where: { $0.tab === tab }) else { return nil }
        return tab
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let tab = draggedTab(from: sender) else { clearDragIndicator(); return [] }
        activeDraggedTab = tab
        dragLocation = sender.draggingLocation
        updateInsertionMarker()
        if scrollTimer == nil {
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.scrollDragAtEdge() }
            RunLoop.main.add(timer, forMode: .common)
            scrollTimer = timer
        }
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { clearDragIndicator() }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        draggedTab(from: sender) != nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let tab = draggedTab(from: sender) else { clearDragIndicator(); return false }
        activeDraggedTab = tab
        dragLocation = sender.draggingLocation
        updateInsertionMarker()
        let index = insertionIndex
        clearDragIndicator()
        guard let index else { return false }
        onReorder?(tab, index)
        return true
    }

    func clearDragIndicator() {
        insertionMarker.removeFromSuperview()
        insertionIndex = nil
        dragLocation = nil
        activeDraggedTab = nil
        scrollTimer?.invalidate()
        scrollTimer = nil
    }

    private func updateInsertionMarker() {
        guard let dragLocation, let first = rows.first, let last = rows.last else { return }
        let point = convert(dragLocation, from: nil)
        let index = rows.firstIndex { vertical ? point.y < $0.frame.midY : point.x < $0.frame.midX } ?? rows.count
        insertionIndex = index
        if let source = rows.firstIndex(where: { $0.tab === activeDraggedTab }),
           index == source || index == source + 1 {
            insertionMarker.removeFromSuperview()
            return
        }
        if vertical {
            let y = index == rows.count ? last.frame.maxY + 2 : rows[index].frame.minY - 2
            insertionMarker.frame = NSRect(x: first.frame.minX, y: y - 1, width: first.frame.width, height: 2)
        } else {
            let x = index == rows.count ? last.frame.maxX + 2 : rows[index].frame.minX - 2
            insertionMarker.frame = NSRect(x: x - 1, y: first.frame.minY, width: 2, height: first.frame.height)
        }
        if insertionMarker.superview == nil { addSubview(insertionMarker, positioned: .above, relativeTo: nil) }
    }

    private func scrollDragAtEdge() {
        guard let dragLocation, let scroll = enclosingScrollView else { return }
        let point = convert(dragLocation, from: nil)
        let visible = visibleRect
        let position = vertical ? point.y : point.x
        let start = vertical ? visible.minY : visible.minX
        let end = vertical ? visible.maxY : visible.maxX
        let delta: CGFloat = position < start + 24 ? -12 : (position > end - 24 ? 12 : 0)
        guard delta != 0 else { return }
        var origin = scroll.contentView.bounds.origin
        if vertical {
            origin.y = min(max(origin.y + delta, 0), max(0, bounds.height - visible.height))
        } else {
            origin.x = min(max(origin.x + delta, 0), max(0, bounds.width - visible.width))
        }
        scroll.contentView.scroll(to: origin)
        scroll.reflectScrolledClipView(scroll.contentView)
        updateInsertionMarker()
    }

    @objc private func newTab() { onNew?() }

    func reveal(_ tab: TerminalTabController, in tabs: [TerminalTabController]) {
        guard let index = tabs.firstIndex(where: { $0 === tab }) else { return }
        scrollToVisible(rows[index].frame)
    }

    func update(tabs: [TerminalTabController], selected: TerminalTabController?, vertical: Bool,
                viewport: NSSize, scrollerStyle: NSScroller.Style, showShortcuts: Bool, config: Config) {
        self.vertical = vertical
        setAccessibilityLabel(localized("Tabs"))
        let previousSelection = accessibilitySelectedChildren()?.first as? NSButton
        insertionMarker.layer?.backgroundColor = config.foreground.withAlphaComponent(0.7).cgColor
        // Keep rows with their tabs: recycling by position can remove an
        // accessory that has already moved into another row during this update.
        let previousRows = rows
        let rowsByTab = Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            row.tab.map { (ObjectIdentifier($0), row) }
        })
        rows = tabs.map { tab in
            if let row = rowsByTab[ObjectIdentifier(tab)] { return row }
            let row = TerminalTabRow()
            addSubview(row)
            return row
        }
        for row in previousRows where !rows.contains(where: { $0 === row }) {
            row.removeFromSuperview()
        }
        let width: CGFloat = vertical ? max(0, viewport.width) : 180
        let height: CGFloat = 34
        let gutter = scrollerStyle == .overlay ? Self.scrollbarGutter : 0
        frame.size = vertical
            ? NSSize(width: width, height: max(viewport.height, CGFloat(tabs.count) * (height + 4) + 2))
            : NSSize(width: max(viewport.width, CGFloat(tabs.count) * (width + 4) + 2), height: viewport.height)
        for (index, tab) in tabs.enumerated() {
            let row = rows[index]
            row.frame = vertical
                ? NSRect(x: 6, y: 6 + CGFloat(index) * (height + 4), width: width - 12 - gutter, height: height)
                : NSRect(x: 6 + CGFloat(index) * (width + 4), y: 3, width: width, height: height)
            row.update(tab: tab, selected: tab === selected,
                       shortcut: showShortcuts ? TabShortcuts.label(for: index, count: tabs.count, config: config) : nil, config: config)
            row.onSelect = { [weak self, weak tab] in if let tab { self?.onSelect?(tab) } }
            row.onClose = { [weak self, weak tab] in if let tab { self?.onClose?(tab) } }
            row.onMenu = { [weak self, weak tab] in
                guard let tab else { return nil }
                return self?.onMenu?(tab)
            }
        }
        let accessibleTabs = rows.map(\.accessibilityTab)
        let selectedButton = rows.first { $0.tab === selected }?.accessibilityTab
        setAccessibilityTabs(accessibleTabs)
        setAccessibilitySelectedChildren(selectedButton.map { [$0] } ?? [])
        if previousRows.map(ObjectIdentifier.init) != rows.map(ObjectIdentifier.init) {
            NSAccessibility.post(element: self, notification: .layoutChanged)
        }
        if previousSelection !== selectedButton {
            NSAccessibility.post(element: self, notification: .selectedChildrenChanged)
        }
        if dragLocation != nil { updateInsertionMarker() }
        newButton.contentTintColor = config.foreground.withAlphaComponent(0.65)
        newButton.hoverBackgroundColor = config.foreground.withAlphaComponent(0.1)
        newButton.toolTip = localized("New Tab")
        newButton.setAccessibilityLabel(localized("New Tab"))
        let strip = newButton.superview?.bounds.size ?? viewport
        newButton.frame = vertical
            ? NSRect(x: 6, y: min(6 + CGFloat(tabs.count) * (height + 4), max(0, strip.height - 40)),
                     width: max(0, width - 12 - gutter), height: height)
            : NSRect(x: min(6 + CGFloat(tabs.count) * (width + 4), max(0, strip.width - 36)),
                     y: 3, width: 30, height: height)
    }
}

private final class TerminalTabRow: NSView, NSDraggingSource {
    weak var tab: TerminalTabController?
    private(set) var draggedTab: TerminalTabController?
    private var mouseDownPoint: NSPoint?
    private let selectButton = TabButton()
    var accessibilityTab: NSButton { selectButton }
    private let closeButton = TabButton()
    private let shortcutBadge = TabShortcutBadge(labelWithString: "")
    private var hoverArea: NSTrackingArea?
    private var isHovered = false
    private var isSelected = false
    private var foreground = NSColor.labelColor
    private var accessory: NSView?
    var onSelect: (() -> Void)?
    var onClose: (() -> Void)?
    var onMenu: (() -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? { onMenu?() }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        selectButton.isBordered = false
        selectButton.alignment = .left
        selectButton.font = .systemFont(ofSize: 12, weight: .medium)
        selectButton.lineBreakMode = .byTruncatingTail
        selectButton.target = self
        selectButton.action = #selector(selectTab)
        selectButton.setAccessibilityRole(.radioButton)
        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: localized("Close Tab"))
        closeButton.imageScaling = .scaleProportionallyDown
        closeButton.target = self
        closeButton.action = #selector(closeTab)
        addSubview(selectButton)
        addSubview(closeButton)
        shortcutBadge.cell = CenteredTabShortcutCell(textCell: "")
        shortcutBadge.isEditable = false
        shortcutBadge.isSelectable = false
        shortcutBadge.isBezeled = false
        shortcutBadge.isBordered = false
        shortcutBadge.drawsBackground = false
        shortcutBadge.font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        shortcutBadge.alignment = .center
        shortcutBadge.wantsLayer = true
        shortcutBadge.layer?.cornerRadius = 4
        shortcutBadge.layer?.borderWidth = 1
        shortcutBadge.isHidden = true
        addSubview(shortcutBadge)
        selectButton.onPrimaryMouseEvent = { [weak self] event in
            switch event.type {
            case .leftMouseDown: self?.mouseDown(with: event)
            case .leftMouseDragged: self?.mouseDragged(with: event)
            case .leftMouseUp: self?.mouseUp(with: event)
            default: break
            }
        }
        for button in [selectButton, closeButton] {
            button.onMiddleClick = { [weak self] event in self?.otherMouseUp(with: event) }
            button.onMenu = { [weak self] event in self?.menu(for: event) }
        }
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
        isHovered = window?.isKeyWindow == true && visibleRect.contains(convert(window!.mouseLocationOutsideOfEventStream, from: nil))
        updateAppearance()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    private func updateAppearance() {
        layer?.backgroundColor = foreground.withAlphaComponent(isSelected ? 0.11 : (isHovered ? 0.065 : 0.025)).cgColor
        updateTitle()
    }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber != 2 { super.otherMouseDown(with: event) }
    }

    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2 else { super.otherMouseUp(with: event); return }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClose?() }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), let menu = menu(for: event) {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        mouseDownPoint = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint, draggedTab == nil, let tab,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 5,
              let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return }
        cacheDisplay(in: bounds, to: bitmap)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        let writer = NSPasteboardItem()
        writer.setString("tab", forType: TerminalTabBar.dragType)
        let item = NSDraggingItem(pasteboardWriter: writer)
        item.setDraggingFrame(bounds, contents: image)
        draggedTab = tab
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func mouseUp(with event: NSEvent) {
        if mouseDownPoint != nil, draggedTab == nil, bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect?()
        }
        mouseDownPoint = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        mouseDownPoint = nil
        draggedTab = nil
        (superview as? TerminalTabBar)?.clearDragIndicator()
    }
    @objc private func selectTab() { onSelect?() }
    @objc private func closeTab() { onClose?() }

    override func layout() {
        super.layout()
        let inset: CGFloat = accessory == nil ? 10 : 30
        let badgeWidth = shortcutBadge.isHidden ? 0 : ceil(shortcutBadge.intrinsicContentSize.width) + 8
        let titleEnd = shortcutBadge.isHidden ? bounds.width - 28 : bounds.width - 31 - badgeWidth - 6
        selectButton.frame = NSRect(x: inset, y: 0, width: max(0, titleEnd - inset), height: bounds.height)
        updateTitle()
        shortcutBadge.frame = NSRect(x: bounds.width - 31 - badgeWidth, y: 8, width: badgeWidth, height: 18)
        closeButton.frame = NSRect(x: bounds.width - 27, y: 7, width: 20, height: 20)
    }

    private func updateTitle() {
        guard let tab, let font = selectButton.font else { return }
        selectButton.title = tab.title
        let color = foreground.withAlphaComponent(isSelected ? 1 : (isHovered ? 0.85 : 0.6))
        let title = NSMutableAttributedString(string: tab.title, attributes: [.font: font, .foregroundColor: color])
        if tab.customTitle == nil, let path = tab.activePane?.tabDirectoryPath {
            let prefix = tab.isBroadcasting ? "⦿ " : ""
            let prefixWidth = (prefix as NSString).size(withAttributes: [.font: font]).width
            let titleWidth = selectButton.cell!.titleRect(forBounds: selectButton.bounds).width
            title.mutableString.setString(prefix)
            title.append(TabPathTitle.attributed(path, width: max(0, titleWidth - prefixWidth), font: font, color: color))
        }
        selectButton.attributedTitle = title
    }

    func update(tab: TerminalTabController, selected: Bool, shortcut: String?, config: Config) {
        self.tab = tab
        selectButton.title = tab.title
        selectButton.toolTip = tab.activePane?.currentDirectory ?? tab.title
        selectButton.setAccessibilityLabel(tab.title)
        selectButton.setAccessibilityValue(selected)
        shortcutBadge.stringValue = shortcut ?? ""
        shortcutBadge.isHidden = shortcut == nil
        shortcutBadge.textColor = config.foreground.withAlphaComponent(0.8)
        shortcutBadge.layer?.backgroundColor = config.foreground.withAlphaComponent(0.05).cgColor
        shortcutBadge.layer?.borderColor = config.foreground.withAlphaComponent(0.15).cgColor
        let selectionChanged = isSelected != selected
        isSelected = selected
        if selectionChanged {
            NSAccessibility.post(element: selectButton, notification: .valueChanged)
        }
        foreground = config.foreground
        updateAppearance()
        closeButton.contentTintColor = config.foreground.withAlphaComponent(0.5)
        closeButton.toolTip = localized("Close Tab")
        closeButton.setAccessibilityLabel(localized("Close Tab"))
        closeButton.hoverBackgroundColor = config.foreground.withAlphaComponent(0.13)
        if accessory !== tab.tabAccessory {
            accessory?.removeFromSuperview()
            accessory = tab.tabAccessory
            if let accessory {
                accessory.translatesAutoresizingMaskIntoConstraints = false
                addSubview(accessory)
                NSLayoutConstraint.activate([
                    accessory.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                    accessory.centerYAnchor.constraint(equalTo: centerYAnchor),
                ])
            }
        }
        needsLayout = true
    }
}

private final class TabButton: NSButton {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled, let action else { return false }
        return sendAction(action, to: target)
    }

    var onPrimaryMouseEvent: ((NSEvent) -> Void)?
    var onMiddleClick: ((NSEvent) -> Void)?
    var onMenu: ((NSEvent) -> NSMenu?)?
    override func menu(for event: NSEvent) -> NSMenu? { onMenu?(event) ?? super.menu(for: event) }
    var hoverBackgroundColor = NSColor.clear { didSet { updateBackground() } }
    private var hoverArea: NSTrackingArea?
    private var isHovered = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        wantsLayer = true
        layer?.cornerRadius = 5
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
        isHovered = window?.isKeyWindow == true && visibleRect.contains(convert(window!.mouseLocationOutsideOfEventStream, from: nil))
        updateBackground()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateBackground()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateBackground()
    }

    private func updateBackground() {
        layer?.backgroundColor = (isHovered ? hoverBackgroundColor : .clear).cgColor
    }

    override func mouseDown(with event: NSEvent) {
        if let onPrimaryMouseEvent { onPrimaryMouseEvent(event) } else { super.mouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        if let onPrimaryMouseEvent { onPrimaryMouseEvent(event) } else { super.mouseDragged(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
        if let onPrimaryMouseEvent { onPrimaryMouseEvent(event) } else { super.mouseUp(with: event) }
    }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber != 2 || onMiddleClick == nil { super.otherMouseDown(with: event) }
    }

    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2, let onMiddleClick {
            onMiddleClick(event)
        } else {
            super.otherMouseUp(with: event)
        }
    }
}

private final class SidebarResizeHandle: NSView {
    var widthProvider: (() -> CGFloat)?
    var onResize: ((CGFloat) -> Void)?
    var onResizeEnd: (() -> Void)?
    var onReset: (() -> Void)?
    private var startX: CGFloat = 0
    private var startWidth: CGFloat = 0
    private var isDragging = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel(localized("Tab sidebar width"))
        toolTip = localized("Drag to resize. Double-click to reset.")
    }

    required init?(coder: NSCoder) { nil }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onReset?()
            return
        }
        startX = event.locationInWindow.x
        startWidth = widthProvider?() ?? Config.defaultTabSidebarWidth
        isDragging = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        onResize?(startWidth + event.locationInWindow.x - startX)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        onResizeEnd?()
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.15).setFill()
        NSRect(x: bounds.midX, y: 0, width: 1, height: bounds.height).fill()
    }
}

private final class HorizontalTabDivider: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.15).setFill()
        bounds.fill()
    }
}

private final class TabInsertionMarker: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class TabShortcutBadge: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class CenteredTabShortcutCell: NSTextFieldCell {
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        var result = super.drawingRect(forBounds: rect)
        let height = min(result.height, cellSize(forBounds: rect).height)
        result.origin.y += (result.height - height) / 2
        result.size.height = height
        return result
    }
}
