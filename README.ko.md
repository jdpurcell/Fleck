<h1 align="center">Fleck</h1>

<p align="center">
  설치하자마자 준비된 macOS 터미널.<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">다운로드</a><br>
  <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.ru.md">Русский</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="릴리스" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 이상" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="GPL-3.0 라이선스" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img width="715" height="388" alt="Fleck" src="https://github.com/user-attachments/assets/a2c610c9-7fee-444b-add8-46bed8480206" />
</p>

[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)을 기반으로 Swift로 작성된 가벼운 macOS 터미널입니다. 보통 따로 설치해야 하는 Warp 스타일 명령줄 편집, 자동 제안, 구문 강조, git 상태를 표시하는 프롬프트, 기록 검색을 기본으로 제공합니다. 시스템에 아무것도 설치하지 않으며 `.zshrc`를 변경하지 않습니다.

## 요구 사항

- macOS 13 이상, Apple Silicon 또는 Intel
- 모든 기능을 사용하려면 macOS 기본 셸인 zsh가 필요합니다. bash와 fish도 지원하며 명령 블록, 폴더 추적, `fleck` 명령을 사용할 수 있지만 제안, 강조, 프롬프트, `z`, 줄 편집 단축키는 사용할 수 없습니다.

## 설치

1. [Releases](https://github.com/jdpurcell/Fleck/releases/latest)에서 `Fleck-<version>.dmg`를 다운로드합니다.
2. 파일을 열고 Fleck을 응용 프로그램 폴더로 드래그합니다.

앱은 Developer ID로 서명되고 Apple의 공증을 받아 경고 없이 열립니다.

### 업데이트

Fleck은 하루에 한 번 새 버전을 확인합니다. `check_for_updates`로 끌 수 있으며 Fleck > 업데이트 확인에서 수동으로 확인할 수도 있습니다. 새 버전이 있으면 **다운로드 보기**를 눌러 브라우저에서 GitHub 릴리스 페이지를 열고 직접 다운로드하여 설치할 수 있습니다.

## 기능

### 명령줄(zsh)

- Mac 편집 단축키: Cmd/Option + 방향키, Shift 선택, Cmd+C/X/Z, 클릭하여 커서 이동.
- 기록 기반 제안(→로 수락), 구문 강조, Ctrl+R 기록 검색.
- 폴더, git 브랜치와 상태(백그라운드에서 계산), 명령 실행 시간을 표시하는 두 줄 프롬프트.
- `z`로 자주 사용하는 폴더로 이동.

### 명령과 출력

- 각 명령은 하나의 블록입니다. Cmd+↑/↓로 명령 사이를 이동하며 실패한 명령의 출력은 빨간색으로 표시됩니다.
- Cmd+Shift+C로 마지막 출력을 복사하고 Cmd+Shift+E로 마지막 명령을 다시 실행합니다.
- 명령을 우클릭하여 복사하거나 다시 실행하고, 출력을 복사하거나 선택할 수 있습니다.
- 오래 실행된 명령의 완료 알림과 프로그램이 OSC 9 및 OSC 777로 보내는 알림을 지원합니다.
- 프로그램이 OSC 9;4로 보고하는 진행률을 탭과 Dock 아이콘에 표시합니다.

### 탭, 분할 창, 세션

- 탭, 윈도우, 창 분할(Cmd+D, Cmd+Shift+D). Option+Cmd+방향키로 분할 창을 이동하고 Cmd+Shift+Return으로 한 분할 창을 최대화합니다.
- Option+Cmd+I로 탭 안의 모든 분할 창에 동시에 입력합니다.
- 탭 제목은 `ssh`, `vim`, `htop` 등의 프로그램이 설정하는 제목을 따릅니다. 백그라운드 탭에서 벨이 울리면 해당 탭에 표시됩니다.
- 다시 실행하면 윈도우, 탭, 분할 및 크기, 폴더, 텍스트 크기, 화면의 텍스트를 복원합니다.
- 기본적으로 탭은 위쪽에 표시됩니다. 설정 → 윈도우에서 **세로 탭**을 켜면 왼쪽으로 이동합니다(config.json의 `vertical_tabs`). **항상 탭 막대 표시**가 꺼져 있으면 탭이 하나일 때 막대가 숨겨집니다. 탭을 드래그하여 같은 윈도우 안에서 순서를 바꿀 수 있습니다.
- 탭 전환 단축키의 보조 키를 1초간 누르면 탭에 단축키 배지가 표시됩니다.
- 어떤 앱 위에서도 빠른 터미널(Ctrl+Option+Space)을 사용할 수 있습니다. 화면 위, 아래, 양옆에 배치하고 포커스를 잃으면 가리도록 설정할 수 있습니다.

### 찾기 및 열기

- 명령 팔레트(Cmd+Shift+P)에서 동작, 테마, 설정, 스니펫, 프로파일, 탭, 폴더, `~/.ssh/config`의 SSH 호스트, 셸 기록을 유사 검색합니다.
- 화면 내 검색(Cmd+F).
- Cmd+클릭으로 경로를 엽니다. `파일:행:열` 경로는 VS Code, Cursor, Zed, Sublime Text 또는 Xcode에서 해당 행으로 열립니다.
- 파일을 분할 창에 드래그하면 이스케이프 처리된 경로를 붙여넣습니다. `imgcat`으로 터미널에 이미지를 표시합니다.

### 테마 및 설정

- 네 가지 기본 테마(Bruma, Tinta, Grafito, Papel). 시스템 라이트/다크 모드에 각각 다른 테마를 지정할 수 있습니다.
- iTerm2(`.itermcolors`), Ghostty, base16 테마를 가져와 `~/.config/fleck/themes/`에 보관합니다.
- 설정(Cmd+,)에서 테마, 16개 ANSI 색상, 글꼴, 커서, 불투명도, 단축키, 스니펫, 인터페이스 언어를 변경합니다. 모든 설정은 `~/.config/fleck/config.json`에 저장되며 파일을 편집하면 자동으로 다시 불러옵니다.
- 프로파일은 탭의 테마, 글꼴, 시작 명령, 폴더를 지정합니다. 직접 선택하거나 폴더에 들어갈 때 적용할 수 있습니다.
- 스니펫은 저장된 명령으로, 팔레트에서 실행하거나 단축키에 연결할 수 있습니다.
- Option을 Meta로 사용, 선택 시 복사, 벨 스타일, 선택적인 Metal GPU 렌더링(실험적)을 지원합니다.

### 보안

- `clipboard_read`로 허용하지 않으면 프로그램이 클립보드(OSC 52)를 읽을 수 없습니다.
- 앱 메뉴에서 보안 키보드 입력을 사용할 수 있습니다.
- 명령 실행 중 닫을 때 경고하고, 여러 줄, `sudo` 또는 `rm`을 붙여넣기 전에 확인합니다.

### 다른 앱 및 스크립트

- Fleck 안에서 `fleck` 명령으로 탭, 윈도우, 분할 창을 열고 명령을 실행합니다:

  ```bash
  fleck                     # 현재 폴더에서 새 탭 열기
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # 새 탭에서 실행
  fleck ssh my-server
  ```

- 다른 앱에서도 `fleck://new-tab?dir=/tmp`, `fleck://run?cmd=make` 같은 `fleck://` 링크로 같은 동작을 수행할 수 있습니다. 명령을 실행하는 링크는 먼저 확인을 요청합니다.
- `ssh://` 링크와 폴더를 여는 앱으로 Fleck을 선택할 수 있습니다. Finder에 “Open in Fleck” 서비스도 추가합니다.
- VoiceOver가 터미널 텍스트를 읽고 명령 완료를 알립니다.

## 구성

자주 사용하는 옵션은 설정에서 변경합니다. 나머지는 `~/.config/fleck/config.json`에 있습니다. 예:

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

## 소스에서 빌드

Xcode 15 이상(Swift 5.9)이 필요합니다.

```bash
FLECK_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # dist/Fleck.app
swift test                                  # 단위 테스트
```

### 릴리스 만들기

```bash
./scripts/build-app.sh   # “Developer ID Application”으로 서명하고 notarytool의 “fleck” 프로파일로 공증
./scripts/build-dmg.sh   # dist/Fleck-<version>.dmg, 서명 및 공증됨
```

먼저 `scripts/build-app.sh`의 `version`을 올린 다음 `jdpurcell/Fleck`의 `v<version>` 릴리스에 DMG를 업로드합니다.

### GitHub Actions

**Actions → Release → Run workflow**를 실행하면 `xcode-27`에서 유니버설 DMG를 빌드합니다. 워크플로는 앱을 서명하고 공증한 뒤 패키징 전에 티켓을 첨부합니다. 이후 DMG도 서명, 공증하고 티켓을 첨부합니다. DMG는 ZIP으로 압축하지 않은 단일 아티팩트로 업로드되며 GitHub Releases에 자동으로 게시되지 않습니다.

다음 저장소 시크릿을 설정하세요:

- `APPLE_DEVID_APP_CERT_DATA`: base64로 인코딩된 Developer ID Application `.p12` 인증서.
- `APPLE_DEVID_APP_CERT_PASS`: 인증서 암호.
- `APPLE_ID_USER`: 공증에 사용하는 Apple ID.
- `APPLE_ID_PASS`: Apple 앱 암호.

자격 증명이 없으면 릴리스 빌드가 실패합니다. 패키징에는 macOS 기본 도구만 사용합니다. CI는 기존 Finder 레이아웃 적용을 최대 30초 동안 시도한 뒤 Finder를 사용할 수 없으면 일반 DMG를 만듭니다. 로컬 `build-dmg.sh`는 기본적으로 꾸며진 레이아웃을 계속 요구합니다. 파일 이름은 `Fleck-<version>.dmg`이며 버전은 `scripts/build-app.sh`에서 가져옵니다.

## 라이선스

Fleck은 [GNU General Public License v3.0](LICENSE)으로 배포됩니다.

## 감사의 말

Fleck은 Kevin Arias가 만든 [Brisa](https://github.com/KevinArce98/brisa)의 원래 Swift/SwiftTerm 버전을 포크한 프로젝트입니다. 원래 저작자 표시와 라이선스 고지를 유지합니다.

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

전체 라이선스는 `Resources/licenses/`에 있습니다.
