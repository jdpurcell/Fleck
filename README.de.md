<h1 align="center">Fleck</h1>

<p align="center">
  Das macOS-Terminal, das sofort startklar ist.<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">Herunterladen</a><br>
  <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.ru.md">Русский</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="Version" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 oder neuer" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="GPL-3.0-Lizenz" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img width="715" height="388" alt="Fleck" src="https://github.com/user-attachments/assets/a2c610c9-7fee-444b-add8-46bed8480206" />
</p>

Ein leichtgewichtiges Terminal für macOS, geschrieben in Swift auf Basis von [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). Es bringt mit, was du sonst separat installieren würdest: Befehlszeilenbearbeitung im Stil von Warp, automatische Vorschläge, Syntaxhervorhebung, einen git-fähigen Prompt und eine Verlaufssuche. Es installiert nichts auf deinem System und verändert deine `.zshrc` nicht.

## Voraussetzungen

- macOS 13 oder neuer, Apple Silicon oder Intel
- zsh, die Standard-Shell von macOS, für den vollen Funktionsumfang. bash und fish funktionieren ebenfalls: Sie bieten Befehlsblöcke, Ordnerverfolgung und den Befehl `fleck`, jedoch keine Vorschläge, Hervorhebung, Prompt-Anpassung, `z` oder Kurzbefehle zur Zeilenbearbeitung.

## Installation

1. Lade `Fleck-<version>.dmg` von [Releases](https://github.com/jdpurcell/Fleck/releases/latest) herunter.
2. Öffne die Datei und ziehe Fleck in den Ordner „Programme“.

Die App ist mit einer Developer ID signiert und von Apple notarisiert, sodass sie ohne Warnungen geöffnet wird.

### Updates

Fleck sucht einmal täglich nach neuen Versionen; mit `check_for_updates` lässt sich das abschalten. Du kannst auch manuell über Fleck > Nach Updates suchen prüfen. Ist eine neue Version verfügbar, öffnet **Download anzeigen** die GitHub-Release-Seite im Browser, damit du sie manuell herunterladen und installieren kannst.

## Funktionen

### Befehlszeile (zsh)

- Mac-Kurzbefehle zur Bearbeitung: Cmd/Option + Pfeiltasten, Auswahl mit Shift, Cmd+C/X/Z, Klick zum Bewegen des Cursors.
- Vorschläge aus dem Verlauf (→ zum Übernehmen), Syntaxhervorhebung und Verlaufssuche mit Ctrl+R.
- Zweizeiliger Prompt mit Ordner, git-Branch und -Status (im Hintergrund berechnet) sowie Befehlsdauer.
- Mit `z` zu häufig besuchten Ordnern springen.

### Befehle und Ausgabe

- Jeder Befehl ist ein Block: Cmd+↑/↓ springt zwischen Befehlen; die Ausgabe fehlgeschlagener Befehle wird rot markiert.
- Cmd+Shift+C kopiert die letzte Ausgabe; Cmd+Shift+E führt den letzten Befehl erneut aus.
- Rechtsklick auf einen Befehl zum Kopieren, erneuten Ausführen oder zum Kopieren bzw. Auswählen seiner Ausgabe.
- Mitteilung beim Abschluss eines langen Befehls sowie Mitteilungen, die Programme mit OSC 9 und OSC 777 senden.
- Fortschritt, den Programme mit OSC 9;4 melden, erscheint im Tab und am Dock-Symbol.

### Tabs, Bereiche und Sitzungen

- Tabs, Fenster und geteilte Bereiche (Cmd+D, Cmd+Shift+D). Mit Option+Cmd+Pfeiltasten zwischen Bereichen wechseln, mit Cmd+Shift+Return einen Bereich maximieren.
- Mit Option+Cmd+I gleichzeitig in alle Bereiche eines Tabs schreiben.
- Tabtitel folgen dem Titel des laufenden Programms, etwa `ssh`, `vim` oder `htop`. Ein Signalton in einem Hintergrund-Tab markiert diesen.
- Beim Neustart stellt Fleck Fenster, Tabs, Teilungen und deren Größen, Ordner, Textgröße und Bildschirminhalt wieder her.
- Tabs erscheinen standardmäßig oben. Aktiviere **Vertikale Tabs** unter Einstellungen → Fenster, um sie links anzuzeigen (`vertical_tabs` in config.json). Die Leiste wird bei nur einem Tab ausgeblendet, sofern **Tableiste immer anzeigen** nicht aktiviert ist. Ziehe Tabs zum Umordnen innerhalb desselben Fensters.
- Halte die Modifikatortasten eines Tabwechsel-Kurzbefehls eine Sekunde lang gedrückt, um die Kurzbefehle an den Tabs anzuzeigen.
- Schnellterminal über jeder App (Ctrl+Option+Leertaste), oben, unten oder seitlich am Bildschirm; auf Wunsch bei Fokusverlust ausgeblendet.

### Suchen und Öffnen

- Befehlspalette (Cmd+Shift+P) mit unscharfer Suche nach Aktionen, Themes, Einstellungen, Snippets, Profilen, Tabs, Ordnern, SSH-Hosts aus `~/.ssh/config` und Shell-Verlauf.
- Suche im Bildschirminhalt (Cmd+F).
- Cmd+Klick öffnet Pfade. Ein Pfad wie `Datei:Zeile:Spalte` wird in VS Code, Cursor, Zed, Sublime Text oder Xcode an der entsprechenden Zeile geöffnet.
- Ziehe Dateien auf einen Bereich, um ihre maskierten Pfade einzufügen. Bilder direkt im Terminal mit `imgcat`.

### Themes und Einstellungen

- Vier integrierte Themes (Bruma, Tinta, Grafito, Papel). Dem Hell-/Dunkelmodus des Systems mit jeweils einem Theme folgen.
- Themes aus iTerm2 (`.itermcolors`), Ghostty und base16 importieren; sie werden unter `~/.config/fleck/themes/` gespeichert.
- Einstellungen (Cmd+,) für Theme, die 16 ANSI-Farben, Schrift, Cursor, Deckkraft, Kurzbefehle, Snippets und Oberflächensprache. Alles wird in `~/.config/fleck/config.json` gespeichert und nach Änderungen automatisch neu geladen.
- Profile geben einem Tab ein eigenes Theme, eine Schrift, einen Startbefehl und einen Ordner; manuell gewählt oder beim Betreten eines Ordners angewendet.
- Snippets sind gespeicherte Befehle, die du über die Palette ausführst oder einem Kurzbefehl zuweist.
- Wahltaste als Meta, Kopieren bei Auswahl, Signalstil und optionales GPU-Rendering mit Metal (experimentell).

### Sicherheit

- Programme dürfen die Zwischenablage (OSC 52) nur lesen, wenn du es mit `clipboard_read` erlaubst.
- Sichere Tastatureingabe im App-Menü.
- Warnung vor dem Schließen bei laufenden Befehlen und Bestätigung beim Einfügen mehrerer Zeilen, `sudo` oder `rm`.

### Andere Apps und Skripte

- In Fleck öffnet der Befehl `fleck` Tabs, Fenster, Teilungen und Befehle:

  ```bash
  fleck                     # neuer Tab im aktuellen Ordner
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # Ausführung in einem neuen Tab
  fleck ssh my-server
  ```

- Links wie `fleck://new-tab?dir=/tmp` oder `fleck://run?cmd=make` machen aus anderen Apps heraus dasselbe. Ein Link, der einen Befehl ausführt, fragt vorher nach.
- Fleck kann als Standard-App für `ssh://`-Links und Ordner gewählt werden. Außerdem fügt es Finder den Dienst „Open in Fleck“ hinzu.
- VoiceOver liest den Terminaltext und meldet den Abschluss von Befehlen.

## Konfiguration

Die Einstellungen decken die üblichen Optionen ab. Weitere Optionen stehen in `~/.config/fleck/config.json`, zum Beispiel:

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

## Aus dem Quellcode bauen

Benötigt Xcode 15 oder neuer (Swift 5.9).

```bash
FLECK_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # dist/Fleck.app
swift test                                  # Unit-Tests
```

### Veröffentlichung

```bash
./scripts/build-app.sh   # signiert mit „Developer ID Application“ und notarisiert mit dem notarytool-Profil „fleck“
./scripts/build-dmg.sh   # dist/Fleck-<version>.dmg, signiert und notarisiert
```

Erhöhe zuerst `version` in `scripts/build-app.sh` und lade dann das DMG zum Release `v<version>` in `jdpurcell/Fleck` hoch.

### GitHub Actions

Starte **Actions → Release → Run workflow**, um auf `xcode-27` ein universelles DMG zu bauen. Der Workflow signiert und notarisiert die App, heftet ihr Ticket vor dem Verpacken an und signiert, notarisiert und heftet anschließend auch das DMG. Es wird als einzelnes, nicht gezipptes Artefakt hochgeladen, jedoch nicht automatisch auf GitHub Releases veröffentlicht.

Konfiguriere diese Repository-Secrets:

- `APPLE_DEVID_APP_CERT_DATA`: Base64-kodiertes Developer ID Application-Zertifikat (`.p12`).
- `APPLE_DEVID_APP_CERT_PASS`: Passwort des Zertifikats.
- `APPLE_ID_USER`: Apple ID für die Notarisierung.
- `APPLE_ID_PASS`: App-spezifisches Apple-Passwort.

Ohne Zugangsdaten schlägt der Release-Build fehl. Das Verpacken verwendet nur native macOS-Werkzeuge: CI versucht bis zu 30 Sekunden lang das vorhandene Finder-Layout und fällt auf ein schlichtes DMG zurück, wenn Finder nicht verfügbar ist. Lokale Builds mit `build-dmg.sh` erfordern standardmäßig weiterhin das gestaltete Layout. Der Dateiname lautet `Fleck-<version>.dmg`, mit der Version aus `scripts/build-app.sh`.

## Lizenz

Fleck wird unter der [GNU General Public License v3.0](LICENSE) veröffentlicht.

## Danksagungen

Fleck ist ein Fork der ursprünglichen Swift/SwiftTerm-Version von [Brisa](https://github.com/KevinArce98/brisa), entwickelt von Kevin Arias. Die ursprünglichen Urheber- und Lizenzhinweise bleiben erhalten.

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

Die vollständigen Lizenztexte befinden sich in `Resources/licenses/`.
