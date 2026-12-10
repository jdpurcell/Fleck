<h1 align="center">Fleck</h1>

<p align="center">
  开箱即用的 macOS 终端。<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">下载</a><br>
  <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.ru.md">Русский</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="版本" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 或更高版本" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="GPL-3.0 许可证" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img width="715" height="388" alt="Fleck" src="https://github.com/user-attachments/assets/a2c610c9-7fee-444b-add8-46bed8480206" />
</p>

基于 [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)、使用 Swift 编写的轻量级 macOS 终端。内置通常需要单独安装的功能：Warp 风格的命令行编辑、自动建议、语法高亮、支持 git 状态的提示符和历史记录搜索。它不会向系统安装任何内容，也不会修改您的 `.zshrc`。

## 系统要求

- macOS 13 或更高版本，Apple Silicon 或 Intel
- 要使用全部功能，需要 macOS 默认的 shell：zsh。bash 和 fish 也可使用，支持命令块、目录跟踪和 `fleck` 命令，但不支持建议、高亮、自定义提示符、`z` 和命令行编辑快捷键。

## 安装

1. 从 [Releases](https://github.com/jdpurcell/Fleck/releases/latest) 下载 `Fleck-<version>.dmg`。
2. 打开映像，将 Fleck 拖入“应用程序”。

App 已使用 Developer ID 签名并通过 Apple 公证，可直接打开而不会出现警告。

### 更新

Fleck 每天检查一次新版本，可通过 `check_for_updates` 关闭。也可以选择 Fleck > 检查更新来手动检查。有新版本时，**查看下载**会在浏览器中打开 GitHub 发布页面，供您手动下载并安装。

## 功能

### 命令行（zsh）

- Mac 编辑快捷键：Cmd/Option + 方向键、按住 Shift 选择、Cmd+C/X/Z，以及点击移动光标。
- 历史记录建议（按 → 接受）、语法高亮和 Ctrl+R 历史记录搜索。
- 双行提示符，显示目录、git 分支和状态（后台计算），以及命令运行时间。
- 使用 `z` 跳转到常用目录。

### 命令与输出

- 每条命令都是独立的块：Cmd+↑/↓ 在命令间跳转，失败命令的输出以红色标记。
- Cmd+Shift+C 拷贝上一条命令的输出，Cmd+Shift+E 再次运行上一条命令。
- 右键点击命令可拷贝、重新运行，或拷贝、选择其输出。
- 长时间运行的命令完成时发送通知，并支持程序通过 OSC 9 和 OSC 777 发送的通知。
- 程序通过 OSC 9;4 报告的进度会显示在标签页和程序坞图标上。

### 标签页、窗格与会话

- 标签页、窗口和拆分窗格（Cmd+D、Cmd+Shift+D）。使用 Option+Cmd+方向键切换窗格，使用 Cmd+Shift+Return 最大化某个窗格。
- 使用 Option+Cmd+I 同时向标签页内的所有窗格输入。
- 标签页标题跟随程序设置的标题，如 `ssh`、`vim` 或 `htop`。后台标签页收到响铃时会被标记。
- 重新启动时，Fleck 会恢复窗口、标签页、拆分及其大小、目录、文字大小和屏幕上的文本。
- 标签页默认位于顶部。在“设置 → 窗口”中启用**垂直标签页**可将其移至左侧（config.json 中的 `vertical_tabs`）。只有一个标签页时，标签栏会隐藏，除非启用了**始终显示标签栏**。可拖移标签页以调整同一窗口内的顺序。
- 按住任一标签页切换快捷键的修饰键一秒钟，即可在标签页上显示快捷键标记。
- 快速终端可浮于任何 App 上方（Ctrl+Option+空格），位于屏幕顶部、底部或侧边，并可在失去焦点时自动隐藏。

### 查找与打开

- 命令面板（Cmd+Shift+P）支持模糊搜索操作、主题、设置、代码片段、配置方案、标签页、目录、`~/.ssh/config` 中的 SSH 主机及 shell 历史记录。
- 屏幕内搜索（Cmd+F）。
- Cmd+点击打开路径。`文件:行号:列号` 格式的路径会在 VS Code、Cursor、Zed、Sublime Text 或 Xcode 中打开并跳转至对应行。
- 将文件拖入窗格即可粘贴转义后的路径。通过 `imgcat` 在终端内显示图片。

### 主题与设置

- 四款内置主题（Bruma、Tinta、Grafito、Papel）。可分别为系统浅色和深色模式指定主题。
- 支持导入 iTerm2（`.itermcolors`）、Ghostty 和 base16 主题，保存在 `~/.config/fleck/themes/`。
- “设置”（Cmd+,）可调整主题、16 种 ANSI 颜色、字体、光标、不透明度、快捷键、代码片段和界面语言。所有设置保存在 `~/.config/fleck/config.json`，编辑后会自动重新载入。
- 配置方案为标签页指定主题、字体、启动命令和目录，可手动选择或在进入目录时自动应用。
- 代码片段是保存的命令，可从命令面板运行或绑定快捷键。
- 支持将 Option 用作 Meta、选中时拷贝、响铃样式和可选的 Metal GPU 渲染（实验性）。

### 安全性

- 除非通过 `clipboard_read` 允许，否则程序无法读取剪贴板（OSC 52）。
- App 菜单提供安全键盘输入。
- 命令运行时关闭会显示警告；粘贴多行、`sudo` 或 `rm` 前会要求确认。

### 其他 App 与脚本

- 在 Fleck 内，`fleck` 命令可以打开标签页、窗口、拆分窗格并运行命令：

  ```bash
  fleck                     # 在当前目录新建标签页
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # 在新标签页中运行
  fleck ssh my-server
  ```

- 其他 App 可以使用 `fleck://` 链接实现相同操作，如 `fleck://new-tab?dir=/tmp` 或 `fleck://run?cmd=make`。执行命令的链接会先请求确认。
- 可以将 Fleck 设为打开 `ssh://` 链接和文件夹的默认 App。它还会向访达添加“Open in Fleck”服务。
- VoiceOver 会朗读终端文本，并在命令完成时播报。

## 配置

常用选项可通过“设置”调整，其他选项位于 `~/.config/fleck/config.json`，例如：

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

## 从源码构建

需要 Xcode 15 或更高版本（Swift 5.9）。

```bash
FLECK_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # dist/Fleck.app
swift test                                  # 单元测试
```

### 发布版本

```bash
./scripts/build-app.sh   # 使用“Developer ID Application”签名，并通过 notarytool 的“fleck”配置完成公证
./scripts/build-dmg.sh   # dist/Fleck-<version>.dmg，已签名并公证
```

先修改 `scripts/build-app.sh` 中的 `version`，再将 DMG 上传至 `jdpurcell/Fleck` 的 `v<version>` 发布版本。

### GitHub Actions

运行 **Actions → Release → Run workflow**，在 `xcode-27` 上构建通用 DMG。工作流会对 App 签名、公证，并在打包前附加公证票据，然后对 DMG 签名、公证并附加票据。DMG 会作为单个未压缩为 ZIP 的构建产物上传，不会自动发布至 GitHub Releases。

请配置以下仓库机密：

- `APPLE_DEVID_APP_CERT_DATA`：以 base64 编码的 Developer ID Application `.p12` 证书。
- `APPLE_DEVID_APP_CERT_PASS`：证书密码。
- `APPLE_ID_USER`：用于公证的 Apple ID。
- `APPLE_ID_PASS`：Apple App 专用密码。

缺少凭据会导致发布构建失败。打包仅使用 macOS 原生工具：CI 最多尝试 30 秒应用现有的访达窗口样式；若访达不可用，则生成普通 DMG。本地 `build-dmg.sh` 默认仍要求使用自定义布局。文件名为 `Fleck-<version>.dmg`，版本号取自 `scripts/build-app.sh`。

## 许可证

Fleck 使用 [GNU General Public License v3.0](LICENSE) 发布。

## 致谢

Fleck 是 Kevin Arias 创建的 [Brisa](https://github.com/KevinArce98/brisa) 原始 Swift/SwiftTerm 版本的分支，保留了原始署名和许可证声明。

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

完整许可证文本位于 `Resources/licenses/`。
