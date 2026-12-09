import AppKit

struct CompletionCandidate: Equatable {
    enum Kind: String {
        case directory = "d", file = "f", option = "o", other = "c"

        var symbol: String {
            switch self {
            case .directory: "folder"
            case .file: "doc"
            case .option: "flag"
            case .other: "chevron.forward"
            }
        }
    }

    let index: Int
    let label: String
    let kind: Kind
    let detail: String
    var isDirectory: Bool { kind == .directory }
}

private final class CompletionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
}

private final class CompletionRow: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
        NSColor.controlAccentColor.withAlphaComponent(0.22).setFill()
        shape.fill()
    }
}

final class CompletionPopup: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let panel = CompletionPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                        backing: .buffered, defer: false)
    private var observers: [NSObjectProtocol] = []
    var onCancel: (() -> Void)?
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let surface = NSVisualEffectView()
    private let labelFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private let detailFont = NSFont.systemFont(ofSize: 11)
    private(set) var items: [CompletionCandidate] = []
    var onAccept: ((CompletionCandidate) -> Void)?
    var isVisible: Bool { panel.isVisible }
    var isUpdating = false {
        didSet { table.alphaValue = isUpdating ? 0.5 : 1 }
    }

    override init() {
        super.init()
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        surface.material = .popover
        surface.blendingMode = .behindWindow
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 10
        surface.layer?.masksToBounds = true
        surface.layer?.borderWidth = 1
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("completion")))
        table.headerView = nil
        table.rowHeight = 24
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.autoresizingMask = [.width]
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.style = .plain
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(acceptSelection)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 4),
            scroll.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -4),
            scroll.topAnchor.constraint(equalTo: surface.topAnchor, constant: 4),
            scroll.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -4),
        ])
        panel.contentView = surface
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    func show(_ items: [CompletionCandidate], near rect: NSRect, in view: NSView) {
        guard let window = view.window else { return }
        if panel.parent !== window { dismiss() }
        isUpdating = false
        self.items = items
        surface.appearance = view.effectiveAppearance
        surface.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        table.reloadData()
        if items.isEmpty {
            table.deselectAll(nil)
        } else {
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        let anchor = window.convertToScreen(view.convert(rect, to: nil))
        let height = CGFloat(min(max(items.count, 1), 8)) * table.rowHeight + 8
        let screen = window.screen?.visibleFrame ?? window.frame
        let widest = items.map { item in
            let label = (item.label as NSString).size(withAttributes: [.font: labelFont]).width
            let detail = item.detail.isEmpty ? 0 : (item.detail as NSString).size(withAttributes: [.font: detailFont]).width + 12
            return label + detail
        }.max() ?? 140
        let width = min(max(widest + 44, 200), 640, screen.width)
        var y = anchor.minY - height
        if y < screen.minY { y = min(anchor.maxY, screen.maxY - height) }
        let x = min(max(anchor.minX, screen.minX), screen.maxX - width)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: false)
        table.tableColumns[0].width = width - 8
        if panel.parent !== window { window.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
        guard observers.isEmpty else { return }
        for name in [NSWindow.didResignKeyNotification, NSWindow.didResizeNotification,
                     NSWindow.didMoveNotification, NSWindow.willCloseNotification, NSWindow.didUpdateNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self, weak view, weak window] note in
                if note.name != NSWindow.didUpdateNotification || window?.firstResponder !== view {
                    self?.onCancel?()
                }
            })
        }
    }

    func dismiss() {
        isUpdating = false
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    func move(by delta: Int) {
        guard !isUpdating, !items.isEmpty else { return }
        let row = (table.selectedRow + delta + items.count) % items.count
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc func acceptSelection() {
        guard !isUpdating else { return }
        guard items.indices.contains(table.selectedRow) else { dismiss(); return }
        let item = items[table.selectedRow]
        if !item.isDirectory { dismiss() }
        onAccept?(item)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { max(items.count, 1) }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { !isUpdating && !items.isEmpty }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = CompletionRow()
        view.backgroundColor = .clear
        return view
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: items.isEmpty
            ? localized("Sin coincidencias", "No completions") : items[row].label)
        label.font = labelFont
        label.lineBreakMode = .byTruncatingMiddle
        label.textColor = items.isEmpty ? .secondaryLabelColor : .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        let symbol = items.isEmpty ? "text.alignleft" : items[row].kind.symbol
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
        icon.contentTintColor = .secondaryLabelColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(icon)
        cell.imageView = icon
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 14),
            icon.heightAnchor.constraint(equalToConstant: 14),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        if !items.isEmpty, !items[row].detail.isEmpty {
            let detail = NSTextField(labelWithString: items[row].detail)
            detail.font = detailFont
            detail.textColor = .secondaryLabelColor
            detail.lineBreakMode = .byTruncatingTail
            detail.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            detail.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(detail)
            cell.toolTip = "\(items[row].label) — \(items[row].detail)"
            NSLayoutConstraint.activate([
                label.widthAnchor.constraint(greaterThanOrEqualToConstant: 48),
                label.trailingAnchor.constraint(equalTo: detail.leadingAnchor, constant: -12),
                detail.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                detail.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        } else {
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6).isActive = true
        }
        return cell
    }
}
