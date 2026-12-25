# Changelog

All notable changes to Fleck are documented here. Entries before 0.6.1 describe upstream Brisa releases. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2026-12-25

### Added

- Confirmation before closing a window with multiple tabs, enabled by default. Quitting skips this confirmation; running-command warnings still apply.

### Fixed

- Selecting text in scrollback no longer jumps to the input cursor.
- Stray `%` markers after session restore, caused by shells starting before tabs and splits reached their final sizes.

## [1.0.0] - 2026-12-09

### Added

- Native inline tab-color palette on macOS 14 and later. Click the selected color again to clear it; macOS 13 retains the color submenu.
- Translations for German, French, Russian, Simplified Chinese, Japanese, and Korean.

### Changed

- Session restore preserves text colors, formatting, wrapped lines, error bars, prompt navigation, and per-command actions. Screen text saved by older versions is not restored; saved tabs and folders remain compatible.
- Redesigned Settings with sidebar navigation and a resizable window.
- Parent paths in tab titles are dimmed so the final directory name stands out, including when the path is truncated.

### Fixed

- Red error bars survive window resizing and cover the full output when lines wrap or unwrap.

## [0.6.2] - 2026-12-08

### Added

- Optional full directory paths in tab titles, with truncation that preserves the beginning of the final directory name. Off by default.
- Tab context menu with Rename, Tab Color, Close Tab, and Close Other Tabs, including a combined confirmation for running commands.
- Independent “Quit when the last window closes” setting, off by default.

### Changed

- Completion popup now shows file, directory, option, and other-candidate icons, plus command descriptions, with tighter spacing and content-based width.
- The new-tab button follows the tabs while they fit and stays pinned at the edge when they overflow. New tabs open immediately after the active tab.
- Quick Terminal’s global shortcut now uses the standard recorder in Settings > Shortcuts. Clearing it disables global listening without changing quit behavior.
- Shortcut recording supports clearing bindings with Delete and confirms conflicts between global and app-only shortcuts.
- Snippet editor now has aligned, bordered fields, and visible placeholders.

### Fixed

- Mouse selections released below the terminal now become editable when they remain within the input. Double-click drags starting before or after the input extend by whole words.
- Tab spinners and color indicators no longer disappear when earlier tabs close or tabs are reordered.
- Editing selections survive redraw-only shell widgets while changes to the input or caret invalidate stale selections.
- Directory tracking accepts both kernel and Foundation hostname aliases, including short names.

## [0.6.1] - 2026-12-07

First release of Fleck, a fork of Brisa.

### Added

- Editable mouse selections, drag selection, word and whole-input selection, and support for wrapped and multiline input.
- Completion popup for browsing and choosing shell completions, with the original terminal-style completion available as an option.
- Customizable tabs: horizontal or vertical layouts, adjustable sidebar width, drag-to-reorder, middle-click closing, and optional hiding with a single tab.
- Tab shortcut badges appear when holding a shortcut’s modifiers. Numbered-tab shortcuts are configurable in Settings, with confirmation before replacing an existing shortcut.

### Changed

- Refreshed macOS appearance, including modern window controls.
- Fleck branding and settings stored separately from Brisa.
- Unknown shortcut actions are ignored instead of triggering a configuration warning.

### Removed

- Automatic update downloading. Update checking remains, with downloads handled through the GitHub release page.

### Fixed

- Directory tracking on Macs with inconsistent hostnames, which could prevent tab titles and saved session directories from updating when changing folders.
- Missing or incorrect English/Spanish translations in user-facing messages.

## [0.5.1] - 2026-12-05

### Fixed

- Cmd+click on a path opened it twice, in your editor and in the default app. It now opens once.
- VoiceOver read only the first screen of the terminal and placed the cursor on the first line. It now reads the current text and cursor line.
- A `brisa://` or `ssh://` link opened from another app could show its confirmation twice and also open in Terminal. It now shows one confirmation and stays in Brisa.

## [0.5.0] - 2026-12-04

### Added

- Secure Keyboard Entry (app menu and Settings > Behavior).
- Drag files onto a pane to paste their escaped paths.
- Cmd+click on `file:line:col` opens the file at that line in VS Code, Cursor, Zed, Sublime Text or Xcode (`editor` in `config.json`).
- Tab titles follow the title a running program sets (OSC 0/2), for example `ssh`, `vim` or `htop`.
- Follow the system light/dark appearance with a theme for each (`follow_system_appearance`, `light_theme`, `dark_theme`).
- Right-click context menu: copy, paste, open link or path, per-command actions (copy command, run again, copy or select output), splits.
- Option as Meta, for the left, right or both Option keys (`option_as_meta`).
- Notifications that programs send with OSC 9 and OSC 777 (`program_notifications`), a visual bell and a tab mark for a bell in the background (`bell`).
- OSC 9;4 progress on the tab and on the Dock icon.
- `config.json` reloads by itself when it changes on disk.
- Copy on select (`copy_on_select`).
- Move focus between panes by direction (Opt+Cmd+arrows).
- Snippets: saved commands in the command palette, in Settings > Snippets and as `snippet:Name` shortcuts.
- Command palette: fuzzy matching, themes, setting toggles, snippets, profiles, SSH hosts and shell history.
- Type in all panes of a tab at once (Opt+Cmd+I).
- Import themes from iTerm2 (`.itermcolors`), Ghostty, base16 (`.yaml`) and Brisa JSON, stored in `~/.config/brisa/themes`. The 16 ANSI colors are editable in Settings.
- Profiles in `config.json` (`profiles`): theme, font, start command and folder for a tab, applied by hand or by folder (`match_directory`).
- Session restore keeps divider positions, per-pane text size and the screen text (`restore_scrollback`).
- Quick terminal: slide animation, position, size, screen, hide on focus loss, and a shortcut field in Settings.
- Run the last command again (Cmd+Shift+E), copy the last command, select the last output.
- `brisa` command inside Brisa, the `brisa://` URL scheme, `ssh://` links, opening folders with Brisa and an "Open in Brisa" Finder service. A link from outside Brisa asks before it runs a command.
- Daily check for a new release on GitHub (`check_for_updates`), and Check for Updates in the app menu.
- Universal build (Apple Silicon and Intel).
- Optional GPU rendering with Metal (`gpu_rendering`, experimental).
- bash and fish support with shell integration (`shell` in `config.json`, or your login shell).
- SSH hosts from `~/.ssh/config` in the command palette and Shell > New SSH Tab.
- VoiceOver can read the terminal text; command results are announced.

### Security

- Programs can no longer read the clipboard with OSC 52 unless you allow it (`clipboard_read`). Writing to the clipboard still works.

## [0.4.0] - 2026-12-04

### Added

- Interface language setting: Spanish, English or follow macOS. Change it in Settings > Behavior or with the `language` key in `config.json`. It applies without restarting.

### Changed

- The interface now follows the macOS language by default. It was always Spanish before.

## [0.3.1] - 2026-11-28

First public release.

### Added

- Tabs, windows and split panes, restored on relaunch.
- Warp-style command-line editing with Mac shortcuts.
- History suggestions, syntax highlighting and history search (Ctrl+R).
- Two-line prompt with folder, git branch and status, and command duration.
- Command blocks, command palette, frequent folders with `z` and a global quick terminal.
- Four built-in themes (Bruma, Tinta, Grafito, Papel) and a settings window.
