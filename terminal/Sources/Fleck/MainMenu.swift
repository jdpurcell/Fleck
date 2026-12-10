import AppKit

enum MainMenu {
    static func build(config: Config) -> NSMenu {
        let mainMenu = NSMenu()
        mainMenu.addItem(submenuItem(applicationMenu(config)))
        mainMenu.addItem(submenuItem(shellMenu(config)))
        mainMenu.addItem(submenuItem(editMenu(config)))
        mainMenu.addItem(submenuItem(viewMenu(config)))
        let windowMenu = windowMenu(config)
        mainMenu.addItem(submenuItem(windowMenu))
        NSApp.windowsMenu = windowMenu
        return mainMenu
    }

    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem()
        item.submenu = menu
        return item
    }

    private static func standardItem(
        _ title: String,
        _ action: Selector?,
        _ key: String = "",
        modifiers: NSEvent.ModifierFlags = [.command]
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    private static func assignShortcut(of actionName: String, to item: NSMenuItem, config: Config) {
        guard let chord = config.firstChord(for: actionName),
              let equivalent = Chord.menuEquivalent(for: chord) else { return }
        item.keyEquivalent = equivalent.key
        item.keyEquivalentModifierMask = equivalent.modifiers
    }

    private static func actionItem(_ title: String, _ actionName: String, _ config: Config) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.performMenuAction(_:)), keyEquivalent: "")
        item.representedObject = actionName
        assignShortcut(of: actionName, to: item, config: config)
        return item
    }

    private static func responderItem(
        _ title: String,
        _ action: Selector,
        _ actionName: String,
        _ config: Config
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        assignShortcut(of: actionName, to: item, config: config)
        return item
    }

    private static func applicationMenu(_ config: Config) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(standardItem(localized("About Fleck"), #selector(AppDelegate.showAbout(_:))))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Settings…"), "open_config", config))
        menu.addItem(actionItem(localized("Reload Settings"), "reload_config", config))
        menu.addItem(actionItem(localized("Check for Updates…"), "check_for_updates", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Secure Keyboard Entry"), "toggle_secure_input", config))
        menu.addItem(.separator())
        menu.addItem(standardItem(localized("Hide Fleck"), #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(standardItem(
            localized("Hide Others"),
            #selector(NSApplication.hideOtherApplications(_:)),
            "h",
            modifiers: [.command, .option]
        ))
        menu.addItem(.separator())
        menu.addItem(standardItem(localized("Quit Fleck"), #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    private static func shellMenu(_ config: Config) -> NSMenu {
        let menu = NSMenu(title: "Shell")
        menu.addItem(actionItem(localized("New Tab"), "new_tab", config))
        menu.addItem(actionItem(localized("New Window"), "new_window", config))
        menu.addItem(actionItem(localized("New SSH Tab…"), "new_ssh_tab", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Split Right"), "split_right", config))
        menu.addItem(actionItem(localized("Split Down"), "split_down", config))
        menu.addItem(actionItem(localized("Next Pane"), "focus_next_pane", config))
        menu.addItem(actionItem(localized("Previous Pane"), "focus_previous_pane", config))
        menu.addItem(actionItem(localized("Pane on the Left"), "focus_pane_left", config))
        menu.addItem(actionItem(localized("Pane on the Right"), "focus_pane_right", config))
        menu.addItem(actionItem(localized("Pane Above"), "focus_pane_up", config))
        menu.addItem(actionItem(localized("Pane Below"), "focus_pane_down", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Type in All Panes"), "toggle_broadcast", config))
        menu.addItem(actionItem(localized("Zoom Pane"), "zoom_pane", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Rename Tab…"), "rename_tab", config))
        let colorItem = NSMenuItem(title: localized("Tab Color"), action: nil, keyEquivalent: "")
        let colorMenu = NSMenu(title: localized("Tab Color"))
        let noColor = NSMenuItem(title: localized("None", table: "TabColors"), action: #selector(AppDelegate.setTabColor(_:)), keyEquivalent: "")
        colorMenu.addItem(noColor)
        for name in TabColor.names {
            let displayName = TabColor.displayName(of: name)
            let entry = NSMenuItem(
                title: displayName.prefix(1).uppercased() + displayName.dropFirst(),
                action: #selector(AppDelegate.setTabColor(_:)),
                keyEquivalent: ""
            )
            entry.representedObject = name
            colorMenu.addItem(entry)
        }
        colorItem.submenu = colorMenu
        menu.addItem(colorItem)
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Close Pane"), "close_pane", config))
        menu.addItem(actionItem(localized("Close Tab"), "close_tab", config))
        return menu
    }

    private static func editMenu(_ config: Config) -> NSMenu {
        let menu = NSMenu(title: localized("Edit"))
        menu.addItem(responderItem(localized("Copy"), #selector(NSText.copy(_:)), "copy", config))
        menu.addItem(responderItem(localized("Paste"), #selector(NSText.paste(_:)), "paste", config))
        menu.addItem(responderItem(localized("Select All"), #selector(NSText.selectAll(_:)), "select_all", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Find…"), "find", config))
        menu.addItem(actionItem(localized("Find Next"), "find_next", config))
        menu.addItem(actionItem(localized("Find Previous"), "find_previous", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Copy Last Command Output"), "copy_last_output", config))
        menu.addItem(actionItem(localized("Select Last Command Output"), "select_last_output", config))
        menu.addItem(actionItem(localized("Copy Last Command"), "copy_last_command", config))
        menu.addItem(actionItem(localized("Run Last Command Again"), "rerun_last_command", config))
        menu.addItem(actionItem(localized("Clear"), "clear", config))
        return menu
    }

    private static func viewMenu(_ config: Config) -> NSMenu {
        let menu = NSMenu(title: localized("View"))
        menu.addItem(actionItem(localized("Make Text Bigger"), "font_bigger", config))
        menu.addItem(actionItem(localized("Make Text Smaller"), "font_smaller", config))
        menu.addItem(actionItem(localized("Actual Size"), "font_reset", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Command Palette"), "command_palette", config))
        menu.addItem(actionItem(localized("Jump to Previous Command"), "previous_prompt", config))
        menu.addItem(actionItem(localized("Jump to Next Command"), "next_prompt", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Import Theme…"), "import_theme", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Toggle Full Screen"), "toggle_fullscreen", config))
        return menu
    }

    private static func windowMenu(_ config: Config) -> NSMenu {
        let menu = NSMenu(title: localized("Window"))
        menu.addItem(standardItem(localized("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(standardItem("Zoom", #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Quick Terminal"), "toggle_quick_terminal", config))
        menu.addItem(.separator())
        menu.addItem(actionItem(localized("Previous Tab"), "previous_tab", config))
        menu.addItem(actionItem(localized("Next Tab"), "next_tab", config))
        return menu
    }
}
