import AppKit

enum TabColor {
    // Persisted session identifiers; display names are localized separately.
    static let names = ["rojo", "ámbar", "verde", "azul", "morado"]

    static func color(named name: String?) -> NSColor? {
        switch name {
        case "rojo": return .systemRed
        case "ámbar": return .systemOrange
        case "verde": return .systemGreen
        case "azul": return .systemBlue
        case "morado": return .systemPurple
        default: return nil
        }
    }

    static func displayName(of name: String) -> String {
        switch name {
        case "rojo": return localized("red")
        case "ámbar": return localized("amber")
        case "verde": return localized("green")
        case "azul": return localized("blue")
        case "morado": return localized("purple")
        default: return name
        }
    }
}

enum CloseConfirmation {
    static func confirmTabs(count: Int) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = localized("Close this window’s %ld tabs?", count)
        alert.informativeText = localized("This window’s tab setup will not be restored when you reopen Fleck.")
        alert.addButton(withTitle: localized("Cancel"))
        alert.addButton(withTitle: localized("Close"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    static func confirm(commands: [String]) -> Bool {
        guard !commands.isEmpty else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = localized("%ld commands are running", commands.count)
        alert.informativeText = commands.prefix(6).joined(separator: "\n") + "\n\n"
            + localized("Closing will stop them.", commands.count)
        alert.addButton(withTitle: localized("Close"))
        alert.addButton(withTitle: localized("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}

extension TerminalTabController {
    var runningCommands: [String] {
        panes.compactMap(\.runningCommandDescription)
    }

    func confirmClosing(_ closingPanes: [Pane]) -> Bool {
        guard config.confirmClose else { return true }
        return CloseConfirmation.confirm(commands: closingPanes.compactMap(\.runningCommandDescription))
    }

    func updateTabIndicator() {
        guard !isQuickTerminal else { return }
        defer { host?.refreshTabs() }
        if let progress = panes.compactMap(\.progress).first {
            let indicator = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 12, height: 12))
            indicator.style = .spinning
            indicator.controlSize = .small
            if let fraction = progress.fraction {
                indicator.isIndeterminate = false
                indicator.minValue = 0
                indicator.maxValue = 1
                indicator.doubleValue = fraction
            } else {
                indicator.startAnimation(nil)
            }
            tabAccessory = fixedSizeAccessory(indicator, side: 12)
            return
        }
        if panes.contains(where: { $0.terminal.commandIsRunning }) {
            let spinner = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 12, height: 12))
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.startAnimation(nil)
            tabAccessory = fixedSizeAccessory(spinner, side: 12)
            return
        }

        let failureColor = Config.hexColor(config.ansiHex.count > 1 ? config.ansiHex[1] : nil) ?? .systemRed
        let bellColor = Config.hexColor(config.ansiHex.count > 3 ? config.ansiHex[3] : nil) ?? .systemYellow
        let attentionColor = hasUnseenFailure ? failureColor : (hasUnseenBell ? bellColor : nil)
        guard let color = attentionColor ?? TabColor.color(named: tabColorName) else {
            tabAccessory = nil
            return
        }
        let dot = NSView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        dot.wantsLayer = true
        dot.layer?.backgroundColor = color.cgColor
        dot.layer?.cornerRadius = 4
        tabAccessory = fixedSizeAccessory(dot, side: 8)
    }

    private func fixedSizeAccessory(_ content: NSView, side: CGFloat) -> NSView {
        let holder = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(content)
        NSLayoutConstraint.activate([
            holder.widthAnchor.constraint(equalToConstant: side + 8),
            holder.heightAnchor.constraint(equalToConstant: side + 4),
            content.widthAnchor.constraint(equalToConstant: side),
            content.heightAnchor.constraint(equalToConstant: side),
            content.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])
        return holder
    }

    func promptForTabName() {
        guard let window else { return }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = customTitle ?? ""
        field.placeholderString = activePane?.title

        let alert = NSAlert()
        alert.messageText = localized("Tab name")
        alert.informativeText = localized("Leave it empty to go back to the folder name.")
        alert.accessoryView = field
        alert.addButton(withTitle: localized("Save"))
        alert.addButton(withTitle: localized("Cancel"))
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let name = field.stringValue.trimmingCharacters(in: .whitespaces)
            self.customTitle = name.isEmpty ? nil : name
            self.updateTitle()
            self.onStateChange?()
        }
    }

    func setTabColor(named name: String?) {
        tabColorName = name
        updateTabIndicator()
        onStateChange?()
    }

    func resizeActivePane(sideBySide: Bool, by delta: CGFloat) {
        unzoom()
        var view: NSView? = activePane
        while let current = view, let split = current.superview as? PaneSplitView {
            if split.isVertical == sideBySide, let index = split.arrangedSubviews.firstIndex(of: current) {
                let dividerIndex = index < split.arrangedSubviews.count - 1 ? index : index - 1
                guard dividerIndex >= 0 else { return }
                let leading = split.arrangedSubviews[dividerIndex].frame
                let position = sideBySide ? leading.maxX : (split.isFlipped ? leading.maxY : split.bounds.height - leading.minY)
                split.setPosition(position + delta, ofDividerAt: dividerIndex)
                onStateChange?()
                return
            }
            view = split
        }
    }

    func toggleZoom() {
        if zoomedPane != nil {
            unzoom()
            return
        }
        guard let target = activePane, panes.count > 1 else { return }

        func hideSiblings(in view: NSView) -> Bool {
            if view === target { return true }
            guard let split = view as? PaneSplitView else { return false }
            var containsTarget = false
            for child in split.arrangedSubviews {
                let holdsTarget = hideSiblings(in: child)
                child.isHidden = !holdsTarget
                containsTarget = containsTarget || holdsTarget
            }
            return containsTarget
        }
        dividerPositionsBeforeZoom = [:]
        func rememberPositions(in view: NSView) {
            guard let split = view as? PaneSplitView else { return }
            dividerPositionsBeforeZoom[ObjectIdentifier(split)] = split.arrangedSubviews.dropLast().map { child in
                split.isVertical ? child.frame.maxX : child.frame.maxY
            }
            split.arrangedSubviews.forEach(rememberPositions)
        }
        if let root = container.subviews.first {
            rememberPositions(in: root)
            _ = hideSiblings(in: root)
        }
        zoomedPane = target
        focus(target)
    }

    func unzoom() {
        guard zoomedPane != nil else { return }
        zoomedPane = nil

        func showAll(in view: NSView) {
            guard let split = view as? PaneSplitView else { return }
            for child in split.arrangedSubviews {
                child.isHidden = false
                showAll(in: child)
            }
        }
        container.subviews.first.map(showAll)

        func restorePositions(in view: NSView) {
            guard let split = view as? PaneSplitView else { return }
            split.layoutSubtreeIfNeeded()
            if let positions = dividerPositionsBeforeZoom[ObjectIdentifier(split)],
               positions.count == split.arrangedSubviews.count - 1 {
                for (index, position) in positions.enumerated() {
                    split.setPosition(position, ofDividerAt: index)
                }
            }
            split.arrangedSubviews.forEach(restorePositions)
        }
        container.subviews.first.map(restorePositions)
        dividerPositionsBeforeZoom = [:]
    }
}
