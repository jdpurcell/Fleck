<h1 align="center">Fleck</h1>

<p align="center">
  すぐに使える macOS ターミナル。<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">ダウンロード</a><br>
  <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.ru.md">Русский</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="リリース" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 以降" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="GPL-3.0 ライセンス" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img width="715" height="388" alt="Fleck" src="https://github.com/user-attachments/assets/a2c610c9-7fee-444b-add8-46bed8480206" />
</p>

[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) をベースに Swift で書かれた、macOS 用の軽量ターミナルです。通常は別途インストールする機能を標準搭載しています。Warp 風のコマンドライン編集、自動入力候補、構文ハイライト、git の状態を表示するプロンプト、履歴検索が使えます。システムへの追加インストールや `.zshrc` の変更は行いません。

## 動作要件

- macOS 13 以降、Apple Silicon または Intel
- すべての機能を使うには、macOS のデフォルトシェルである zsh が必要です。bash と fish も利用でき、コマンドブロック、フォルダ追跡、`fleck` コマンドに対応していますが、入力候補、ハイライト、プロンプト、`z`、行編集のショートカットは使えません。

## インストール

1. [Releases](https://github.com/jdpurcell/Fleck/releases/latest) から `Fleck-<version>.dmg` をダウンロードします。
2. 開いて Fleck を「アプリケーション」にドラッグします。

アプリは Developer ID で署名され、Apple の公証を受けているため、警告なしで開けます。

### アップデート

Fleck は新しいバージョンを毎日確認します。`check_for_updates` で無効にできます。Fleck > アップデートを確認から手動でも確認できます。新しいバージョンがある場合、**ダウンロードページを開く**を選ぶとブラウザで GitHub のリリースページが開き、手動でダウンロードしてインストールできます。

## 機能

### コマンドライン（zsh）

- Mac の編集ショートカット：Cmd/Option + 矢印、Shift での選択、Cmd+C/X/Z、クリックでのカーソル移動。
- 履歴からの入力候補（→ で確定）、構文ハイライト、Ctrl+R による履歴検索。
- フォルダ、git ブランチと状態（バックグラウンドで計算）、コマンドの実行時間を表示する 2 行のプロンプト。
- `z` でよく使うフォルダへ移動。

### コマンドと出力

- コマンドごとにブロックを作成。Cmd+↑/↓ でコマンド間を移動でき、失敗したコマンドの出力は赤でマークされます。
- Cmd+Shift+C で直前の出力をコピー、Cmd+Shift+E で直前のコマンドを再実行。
- コマンドを右クリックしてコピー、再実行、出力のコピーや選択。
- 長時間のコマンドの完了通知と、プログラムが OSC 9 や OSC 777 で送信する通知。
- プログラムが OSC 9;4 で報告する進捗をタブと Dock アイコンに表示。

### タブ、ペイン、セッション

- タブ、ウインドウ、ペインの分割（Cmd+D、Cmd+Shift+D）。Option+Cmd+矢印でペイン間を移動し、Cmd+Shift+Return でペインを最大化。
- Option+Cmd+I でタブ内のすべてのペインに同時入力。
- タブのタイトルは `ssh`、`vim`、`htop` などのプログラムが設定するタイトルに追従します。バックグラウンドのタブでベルが鳴ると、そのタブに印が付きます。
- 再起動時にはウインドウ、タブ、分割とそのサイズ、フォルダ、文字サイズ、画面上のテキストを復元。
- デフォルトではタブを上部に表示。「設定 → ウインドウ」で**縦型タブ**を有効にすると左側に移動します（config.json の `vertical_tabs`）。タブが 1 つだけの場合、**常にタブバーを表示**が有効でなければバーを非表示にします。同じウインドウ内でタブをドラッグして並べ替えられます。
- タブ切り替えショートカットの修飾キーを 1 秒間押し続けると、タブにショートカットのバッジを表示。
- どのアプリの上にも表示できるクイックターミナル（Ctrl+Option+Space）。画面の上、下、左右に配置でき、フォーカスを失ったときに非表示にすることもできます。

### 検索と表示

- コマンドパレット（Cmd+Shift+P）でアクション、テーマ、設定、スニペット、プロファイル、タブ、フォルダ、`~/.ssh/config` の SSH ホスト、シェルの履歴をあいまい検索。
- 画面内検索（Cmd+F）。
- Cmd+クリックでパスを開く。`ファイル:行:列` 形式のパスは VS Code、Cursor、Zed、Sublime Text、Xcode で指定行を開きます。
- ファイルをペインにドラッグして、エスケープ済みのパスをペースト。`imgcat` でターミナル内に画像を表示。

### テーマと設定

- 4 つの組み込みテーマ（Bruma、Tinta、Grafito、Papel）。システムのライト／ダークモードに合わせ、それぞれのテーマを指定可能。
- iTerm2（`.itermcolors`）、Ghostty、base16 のテーマを読み込み、`~/.config/fleck/themes/` に保存。
- 「設定」（Cmd+,）でテーマ、16 色の ANSI カラー、フォント、カーソル、不透明度、ショートカット、スニペット、インターフェイスの言語を設定。すべて `~/.config/fleck/config.json` に保存され、編集時に自動で再読み込みされます。
- プロファイルでタブ専用のテーマ、フォント、開始コマンド、フォルダを指定。手動で選ぶか、フォルダに移動したときに適用できます。
- スニペットは保存したコマンドです。パレットから実行するか、ショートカットを割り当てられます。
- Option を Meta として使用、選択時にコピー、ベルのスタイル、任意の Metal GPU 描画（実験的）。

### セキュリティ

- `clipboard_read` で許可しない限り、プログラムはクリップボード（OSC 52）を読み取れません。
- アプリメニューからセキュアキーボード入力を有効化。
- コマンド実行中に閉じるときの警告と、複数行、`sudo`、`rm` のペースト前の確認。

### ほかのアプリやスクリプト

- Fleck 内では、`fleck` コマンドでタブ、ウインドウ、分割、コマンドを開けます：

  ```bash
  fleck                     # 現在のフォルダで新規タブ
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # 新規タブで実行
  fleck ssh my-server
  ```

- ほかのアプリからも `fleck://` リンクで同じ操作ができます。例：`fleck://new-tab?dir=/tmp`、`fleck://run?cmd=make`。コマンドを実行するリンクは、実行前に確認を求めます。
- `ssh://` リンクやフォルダを開くアプリとして Fleck を指定できます。Finder に「Open in Fleck」サービスも追加されます。
- VoiceOver がターミナルのテキストを読み上げ、コマンドの完了を通知します。

## 構成

一般的なオプションは「設定」で変更できます。それ以外は `~/.config/fleck/config.json` にあります。例：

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

## ソースからビルド

Xcode 15 以降（Swift 5.9）が必要です。

```bash
FLECK_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # dist/Fleck.app
swift test                                  # ユニットテスト
```

### リリース手順

```bash
./scripts/build-app.sh   #「Developer ID Application」で署名し、notarytool の「fleck」プロファイルで公証
./scripts/build-dmg.sh   # dist/Fleck-<version>.dmg、署名・公証済み
```

まず `scripts/build-app.sh` の `version` を更新し、`jdpurcell/Fleck` の `v<version>` リリースに DMG をアップロードします。

### GitHub Actions

**Actions → Release → Run workflow** を実行すると、`xcode-27` 上でユニバーサル DMG をビルドします。ワークフローはアプリを署名・公証し、パッケージ化の前にチケットを添付します。その後 DMG の署名・公証・チケット添付を行います。DMG は ZIP に圧縮せず単一のアーティファクトとしてアップロードされ、GitHub Releases への自動公開は行われません。

リポジトリに次のシークレットを設定してください：

- `APPLE_DEVID_APP_CERT_DATA`：base64 エンコードした Developer ID Application の `.p12` 証明書。
- `APPLE_DEVID_APP_CERT_PASS`：証明書のパスワード。
- `APPLE_ID_USER`：公証に使う Apple ID。
- `APPLE_ID_PASS`：Apple のアプリ用パスワード。

認証情報がない場合、リリースビルドは失敗します。パッケージ化には macOS 標準ツールだけを使用します。CI は既存の Finder レイアウトの適用を最大 30 秒間試み、Finder が利用できなければ通常の DMG に切り替えます。ローカルの `build-dmg.sh` は、デフォルトでは引き続き装飾付きレイアウトを必要とします。ファイル名は `Fleck-<version>.dmg` で、バージョンは `scripts/build-app.sh` から取得します。

## ライセンス

Fleck は [GNU General Public License v3.0](LICENSE) で公開されています。

## 謝辞

Fleck は、Kevin Arias が作成した [Brisa](https://github.com/KevinArce98/brisa) のオリジナルの Swift/SwiftTerm 版をフォークしたものです。元の著作権者表記とライセンス表記を保持しています。

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

ライセンス全文は `Resources/licenses/` にあります。
