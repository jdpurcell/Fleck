import XCTest

final class LocalizationTests: XCTestCase {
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
                compdef() { :; }
                source "$1/zsh/completion.zsh"
                zstyle -s ':completion:*:warnings' format warning
                print -r -- "$warning"
                source "$1/zsh/history-search.zsh"
                zle() { :; }
                reply=()
                COLUMNS=80
                _brisa_history_render '' 0 1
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
            let credits = try String(contentsOf: resources.appendingPathComponent("\(language).lproj/Credits.html"), encoding: .utf8)
            XCTAssertTrue(credits.contains(licenses))
        }
    }
}
