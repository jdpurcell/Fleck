<p align="center">
  <img src="website/src/assets/brisa-icon.png" width="128" height="128" alt="Fleck icon">
</p>

<h1 align="center">Fleck</h1>

<p align="center">
  The macOS terminal that arrives ready.<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">Download</a> ·
  <a href="README.es.md">Español</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 or later" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="GPL-3.0 license" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img src="docs/screenshot.png" width="800" alt="Fleck with two split panes: a git log on the left; on the right a failed command marked in red, the git-aware prompt and a grey autosuggestion">
</p>

A lightweight terminal for macOS, written in Swift on top of [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). It ships with what you would normally install separately: Warp-style line editing, autosuggestions, syntax highlighting, a git-aware prompt and history search. It installs nothing on your system and never touches your `.zshrc`.

The app's interface is in Spanish and English.

## Requirements

- macOS 13 or later, Apple Silicon or Intel
- zsh, the default macOS shell, for every feature. bash and fish also work: they get command blocks, folder tracking and the `fleck` command, but not the suggestions, highlighting, prompt, `z` or the line-editing shortcuts.

## Install

1. Download `Fleck-<version>.dmg` from [Releases](https://github.com/jdpurcell/Fleck/releases/latest).
2. Open it and drag Fleck to Applications.

The app is signed with a Developer ID and notarized by Apple, so it opens without warnings.

### Updates

Fleck checks for new versions once a day; turn that off with `check_for_updates`. You can also check manually with Fleck > Check for Updates. When a new version is available, **View Download** opens the GitHub release page in your browser so you can download and install it manually.

## Features

### Command line (zsh)

- Mac editing shortcuts: Cmd/Option + arrows, Shift selection, Cmd+C/X/Z, click to move the cursor.
- History suggestions (→ to accept), syntax highlighting and history search with Ctrl+R.
- Two-line prompt with folder, git branch and status (computed in the background) and command duration.
- Jump to frequent folders with `z`.

### Commands and output

- Every command is a block: Cmd+↑/↓ jumps between commands, failed output is marked in red.
- Cmd+Shift+C copies the last output and Cmd+Shift+E runs the last command again.
- Right-click a command to copy it, run it again, or copy or select its output.
- Notification when a long command finishes, and notifications that programs send with OSC 9 and OSC 777.
- Progress that programs report with OSC 9;4 shows on the tab and on the Dock icon.

### Tabs, panes and sessions

- Tabs, windows and split panes (Cmd+D, Cmd+Shift+D). Move between panes with Option+Cmd+arrows and zoom one with Cmd+Shift+Return.
- Type in every pane of a tab at once with Option+Cmd+I.
- Tab titles follow the title a program sets, such as `ssh`, `vim` or `htop`. A bell in a background tab marks it.
- On relaunch Fleck restores windows, tabs, splits and their sizes, folders, text size and the text that was on screen.
- Tabs appear across the top by default. Enable **Vertical tabs** in Settings → Window to move them to the left (`vertical_tabs` in config.json). The bar hides with one tab unless **Always show tab bar** is enabled. Drag tabs to reorder them within the same window.
- Hold the modifier keys of any tab-switch shortcut for one second to reveal shortcut badges on the tabs.
- Quick terminal over any app (Ctrl+Option+Space), at the top, bottom or sides of the screen, optionally hidden when it loses focus.

### Find and open

- Command palette (Cmd+Shift+P) with fuzzy search over actions, themes, settings, snippets, profiles, tabs, folders, SSH hosts from `~/.ssh/config` and your shell history.
- On-screen search (Cmd+F).
- Cmd+click opens paths. A `file:line:column` path opens in VS Code, Cursor, Zed, Sublime Text or Xcode at that line.
- Drag files onto a pane to paste their escaped paths. Inline images with `imgcat`.

### Themes and settings

- Four built-in themes (Bruma, Tinta, Grafito, Papel). Follow the system light/dark mode with one theme for each.
- Import themes from iTerm2 (`.itermcolors`), Ghostty and base16; they are kept in `~/.config/fleck/themes/`.
- Settings (Cmd+,) for theme, the 16 ANSI colors, font, cursor, opacity, shortcuts, snippets and interface language (Spanish or English). Everything is saved to `~/.config/fleck/config.json`, which reloads by itself when you edit it.
- Profiles give a tab its own theme, font, start command and folder, chosen by hand or applied when you enter a folder.
- Snippets are saved commands you run from the palette or bind to a shortcut.
- Option as Meta, copy on select, bell style and optional GPU rendering with Metal (experimental).

### Safety

- Programs cannot read the clipboard (OSC 52) unless you allow it with `clipboard_read`.
- Secure Keyboard Entry in the app menu.
- Warning before closing with commands running, and confirmation before pasting multiple lines, `sudo` or `rm`.

### Other apps and scripts

- Inside Fleck, the `fleck` command opens tabs, windows, splits and commands:

  ```bash
  fleck                     # new tab in the current folder
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # runs in a new tab
  fleck ssh my-server
  ```

- From other apps, `fleck://` links do the same, for example `fleck://new-tab?dir=/tmp` or `fleck://run?cmd=make`. A link that runs a command asks you first.
- You can choose Fleck as the app that opens `ssh://` links and folders. It also adds an "Open in Fleck" service to Finder.
- VoiceOver reads the terminal text and announces when a command finishes.

## Configuration

Settings covers the common options. Everything else lives in `~/.config/fleck/config.json`, for example:

```json
{
  "shell": "/opt/homebrew/bin/fish",
  "editor": "code",
  "option_as_meta": "left",
  "follow_system_appearance": true,
  "light_theme": "Papel",
  "dark_theme": "Bruma",
  "snippets": [
    { "name": "Tests", "command": "npm test", "run": true }
  ],
  "profiles": [
    { "name": "Work", "theme": "Tinta", "match_directory": "~/work", "command": "git status" }
  ],
  "keys": { "ctrl+cmd+t": "snippet:Tests" }
}
```

## Project structure

- `terminal/`: the macOS app (Swift).
- `website/`: the original Brisa website (Astro), retained as upstream reference. It has not been rebranded or deployed for Fleck.

## Build from source

Requires Xcode 15 or later (Swift 5.9). Internal Swift module names and the existing `BRISA_*` build flags are retained for now.

```bash
cd terminal
BRISA_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # terminal/dist/Fleck.app
swift test                                      # unit tests
```

### Releasing

```bash
./scripts/build-app.sh   # signs with "Developer ID Application" and notarizes with the notarytool profile "fleck"
./scripts/build-dmg.sh   # terminal/dist/Fleck-<version>.dmg, signed and notarized
```

Bump `version` in `terminal/scripts/build-app.sh` first, then upload the DMG to the `v<version>` release in `jdpurcell/Fleck`.

### GitHub Actions

Run **Actions → Release → Run workflow** to build a universal DMG on `xcode-27`. The workflow signs and notarizes the app, staples its ticket before packaging, then signs, notarizes, and staples the DMG. The DMG is uploaded as a single unzipped artifact; it is not published to GitHub Releases automatically.

Configure these repository secrets:

- `APPLE_DEVID_APP_CERT_DATA`: base64-encoded Developer ID Application `.p12` certificate.
- `APPLE_DEVID_APP_CERT_PASS`: certificate password.
- `APPLE_ID_USER`: Apple ID used for notarization.
- `APPLE_ID_PASS`: Apple app-specific password.

Missing credentials fail the release build. Packaging uses only native macOS tools: CI tries the existing Finder styling for up to 30 seconds, then falls back to a plain DMG if Finder is unavailable. Local `build-dmg.sh` builds still require the styled layout by default. The filename is `Fleck-<version>.dmg`, using the version in `terminal/scripts/build-app.sh`.

## Contributing

Issues and pull requests are welcome. For larger changes, open an issue first to discuss them.

## License

Fleck is released under the [GNU General Public License v3.0](LICENSE).

## Credits

Fleck is a fork of [Brisa](https://github.com/KevinArce98/brisa), created by Kevin Arias. Original attribution and license notices are retained.

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

The full license texts are in `terminal/Resources/licenses/`.
