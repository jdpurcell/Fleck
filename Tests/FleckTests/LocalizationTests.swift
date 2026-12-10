import XCTest
@testable import Fleck

@MainActor
final class LocalizationTests: XCTestCase {
    func testNativeTablesFormattingFallbackAndLanguageSwitching() {
        let previous = Localization.language
        defer { Localization.language = previous }
        for (language, close, tab, command, closing, none) in [
            (Language.en, "Close", "Tab 7", "A command is running", "Closing will stop it.", "None"),
            (.es, "Cerrar", "Pestaña 7", "Hay un comando en ejecución", "Cerrar lo detiene.", "Ninguno"),
            (.de, "Schließen", "Tab 7", "Ein Befehl wird ausgeführt", "Beim Schließen wird er beendet.", "Keine"),
            (.fr, "Fermer", "Onglet 7", "Une commande est en cours", "La fermeture l’arrêtera.", "Aucune"),
            (.ru, "Закрыть", "Вкладка 7", "Выполняется 1 команда", "При закрытии она будет остановлена.", "Нет"),
            (.zhHans, "关闭", "标签页 7", "1 条命令正在运行", "关闭会停止正在运行的命令。", "无"),
            (.ja, "閉じる", "タブ 7", "1 個のコマンドを実行中", "閉じると実行中のコマンドが停止します。", "なし"),
            (.ko, "닫기", "탭 7", "명령 1개 실행 중", "닫으면 실행 중인 명령이 중지됩니다.", "없음")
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

    func testRussianPluralForms() {
        let previous = Localization.language
        defer { Localization.language = previous }
        Localization.language = .ru
        for (count, expected) in [(0, "Выполняется 0 команд"), (1, "Выполняется 1 команда"),
                                  (2, "Выполняются 2 команды"), (5, "Выполняется 5 команд"),
                                  (11, "Выполняется 11 команд"), (21, "Выполняется 21 команда"),
                                  (22, "Выполняются 22 команды"), (25, "Выполняется 25 команд")] {
            XCTAssertEqual(localized("%ld commands are running", count), expected)
            XCTAssertEqual(localized("Closing will stop them.", count),
                           count % 10 == 1 && count % 100 != 11
                               ? "При закрытии она будет остановлена." : "При закрытии они будут остановлены.")
        }
    }

    func testPreferredLanguageUsesSupportedFallbacks() {
        XCTAssertEqual(Language.preferred(for: ["es-MX", "en-US"]), .es)
        XCTAssertEqual(Language.preferred(for: ["fr-FR", "es-ES"]), .fr)
        XCTAssertEqual(Language.preferred(for: ["it-IT"]), .en)
        XCTAssertEqual(Language.preferred(for: ["en-GB", "es"]), .en)
        for (preference, language) in [("de-AT", Language.de), ("fr-CA", .fr), ("ru-RU", .ru),
                                       ("zh-CN", .zhHans), ("zh-Hans-SG", .zhHans), ("ja-JP", .ja), ("ko-KR", .ko)] {
            XCTAssertEqual(Language.preferred(for: [preference]), language)
            XCTAssertFalse(language.displayName.isEmpty)
        }
        XCTAssertEqual(Language.allCases.map(\.rawValue), ["system", "en", "es", "de", "fr", "ru", "zh-Hans", "ja", "ko"])
    }

    func testShellCatalogFallbacksAndFormatting() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources").standardizedFileURL
        for (language, expected) in [("es-MX", "imgcat: no se puede leer"), ("es_ES.UTF-8", "imgcat: no se puede leer"), ("de_DE.UTF-8", "imgcat:"), ("fr-CA", "imgcat: impossible de lire"),
                                     ("ru", "imgcat: не удалось прочитать"), ("zh-Hans", "imgcat: 无法读取"),
                                     ("zh_CN.UTF-8", "imgcat: 无法读取"), ("ja", "imgcat:"), ("ko", "imgcat:"),
                                     ("it", "imgcat: cannot read")] {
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
            XCTAssertTrue(text.contains(expected), text)
            XCTAssertTrue(text.contains("/missing/a file with 100% spaces.png"), text)
        }
    }

    func testBundledShellMessagesFollowAppLanguage() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources").standardizedFileURL
        for (language, noMatches, history, usage, directory, licenses) in [
            ("en", "no matches", "history", "usage: imgcat", "[directory]", "Full licenses in"),
            ("es", "sin coincidencias", "historial", "uso: imgcat", "[carpeta]", "Licencias completas en"),
            ("de", "keine Treffer", "Verlauf", "Aufruf: imgcat", "[Ordner]", "Vollständige Lizenztexte unter"),
            ("fr", "aucun résultat", "historique", "utilisation : imgcat", "[dossier]", "Licences complètes dans"),
            ("ru", "нет совпадений", "история", "использование: imgcat", "[каталог]", "Полные тексты лицензий в"),
            ("zh-Hans", "无匹配项", "历史记录", "用法：imgcat", "[目录]", "完整许可证位于"),
            ("ja", "一致する項目がありません", "履歴", "使い方：imgcat", "[ディレクトリ]", "ライセンス全文の場所"),
            ("ko", "일치 항목 없음", "기록", "사용법: imgcat", "[디렉터리]", "전체 라이선스 위치")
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
            XCTAssertTrue(text.contains(directory), text)
            let creditsURL = try XCTUnwrap(Localization.resources.url(forResource: "Credits", withExtension: "html", subdirectory: nil, localization: language))
            let credits = try String(contentsOf: creditsURL, encoding: .utf8)
            XCTAssertTrue(credits.contains(licenses))
        }
    }
}
