import XCTest
@testable import Fleck

@MainActor
final class LocalizationTests: XCTestCase {
    func testNativeTablesFormattingFallbackAndLanguageSwitching() {
        let previous = Localization.language
        defer { Localization.language = previous }
        for (language, close, tab, command, closing, none) in [
            (Language.en, "Close", "Tab 7", "A command is running", "Closing will stop it.", "None"),
            (.es, "Cerrar", "Pestaña 7", "Hay un comando en ejecución", "Cerrar lo detiene.", "Ninguno")
        ] {
            Localization.language = language
            XCTAssertEqual(localized("Close"), close)
            XCTAssertEqual(localized("Tab %ld", 7), tab)
            XCTAssertEqual(localized("%ld commands are running", 1), command)
            XCTAssertEqual(localized("Closing will stop them.", 1), closing)
            XCTAssertEqual(localized("None", table: "TabColors"), none)
            XCTAssertEqual(localized("Untranslated %@", "100% ✓"), "Untranslated 100% ✓")
            let shortcut = localized("%1$@ is assigned to “%2$@”. Using it for “%3$@” will remove it from “%2$@”.", "⌘1", "First", "Second")
            XCTAssertTrue(shortcut.contains("⌘1"))
            XCTAssertEqual(shortcut.components(separatedBy: "First").count, 3)
            XCTAssertTrue(shortcut.contains("Second"))
        }
        Localization.language = .en
        XCTAssertEqual(localized("%ld commands are running", 0), "0 commands are running")
        XCTAssertEqual(localized("%ld commands are running", 2), "2 commands are running")
        XCTAssertEqual(localized("Closing will stop them.", 2), "Closing will stop them.")
        Localization.language = .es
        XCTAssertEqual(localized("%ld commands are running", 2), "Hay 2 comandos en ejecución")
        XCTAssertEqual(localized("Closing will stop them.", 2), "Cerrar los detiene.")
        XCTAssertEqual(localized("None"), "Ninguna")
    }

    func testPreferredLanguageUsesSupportedFallbacks() {
        XCTAssertEqual(Language.preferred(for: ["es-MX", "en-US"]), .es)
        XCTAssertEqual(Language.preferred(for: ["fr-FR", "es-ES"]), .es)
        XCTAssertEqual(Language.preferred(for: ["fr-FR"]), .en)
        XCTAssertEqual(Language.preferred(for: ["en-GB", "es"]), .en)
    }

    func testShellCatalogFallbacksAndFormatting() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources").standardizedFileURL
        for (language, expected) in [("es-MX", "imgcat: no se puede leer"), ("es_ES.UTF-8", "imgcat: no se puede leer"), ("fr", "imgcat: cannot read")] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-f", "-c", #"""
                source "$1/shell/localization.zsh"
                _fleck_message 'untranslated message'
                print -r -- "$REPLY"
                source "$1/zsh/images.zsh"
                imgcat '/missing/a file with 100% spaces.png'
                """#, "fleck-test", resources.path]
            var environment = ProcessInfo.processInfo.environment
            environment["FLECK_LANGUAGE"] = language
            process.environment = environment
            let output = Pipe()
            process.standardOutput = output
            process.standardError = output
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let text = String(decoding: data, as: UTF8.self)
            XCTAssertTrue(text.contains("untranslated message"), text)
            XCTAssertTrue(text.contains(expected + " /missing/a file with 100% spaces.png"), text)
        }
    }

    func testBundledShellMessagesFollowAppLanguage() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources").standardizedFileURL
        for (language, noMatches, history, usage, licenses) in [
            ("en", "no matches", "history", "usage: imgcat", "Full licenses in"),
            ("es", "sin coincidencias", "historial", "uso: imgcat", "Licencias completas en")
        ] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-f", "-c", #"""
                source "$1/shell/localization.zsh"
                compdef() { :; }
                source "$1/zsh/completion.zsh"
                zstyle -s ':completion:*:warnings' format warning
                print -r -- "$warning"
                source "$1/zsh/history-search.zsh"
                zle() { :; }
                reply=()
                COLUMNS=80
                _fleck_history_render '' 0 1
                print -r -- "$PREDISPLAY$POSTDISPLAY"
                source "$1/zsh/images.zsh"
                imgcat
                "$1/bin/fleck" --help
                """#, "fleck-test", resources.path]
            var environment = ProcessInfo.processInfo.environment
            environment["FLECK_LANGUAGE"] = language
            process.environment = environment
            let output = Pipe()
            process.standardOutput = output
            process.standardError = output
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let text = String(decoding: data, as: UTF8.self)
            XCTAssertEqual(process.terminationStatus, 0, text)
            XCTAssertTrue(text.contains("%F{red}\(noMatches)%f"), text)
            XCTAssertTrue(text.contains("\(history) (0) › "), text)
            XCTAssertTrue(text.contains(usage), text)
            XCTAssertTrue(text.contains(language == "en" ? "[directory]" : "[carpeta]"), text)
            let creditsURL = try XCTUnwrap(Localization.resources.url(forResource: "Credits", withExtension: "html", subdirectory: nil, localization: language))
            let credits = try String(contentsOf: creditsURL, encoding: .utf8)
            XCTAssertTrue(credits.contains(licenses))
        }
    }
}
