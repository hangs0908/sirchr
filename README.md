<p align="center">
  <img src="AppIcon/icon_1024x1024.png" width="128" alt="sirchr 아이콘" />
</p>

<h1 align="center">sirchr</h1>

<p align="center">
  단축키 하나로 앱·시스템 설정 검색과 클립보드 기록을 함께 쓰는 macOS 메뉴 막대 앱이에요.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13 이상" />
  <img src="https://img.shields.io/badge/Swift-5.9-orange" alt="Swift 5.9" />
  <img src="https://img.shields.io/badge/UI-한국어-informational" alt="한국어 UI" />
</p>

<p align="center">
  <img src="docs/search-recent.png" width="780" alt="검색 창에서 최근 클립보드와 미리보기를 보는 화면" />
</p>

sirchr는 메뉴 막대에 머물다가, 기본 단축키 **⌥Space**를 누르면 창 하나를 열어요. 검색어가 비어 있으면 최근에 복사한 글과 이미지가 보이고, 이름을 입력하면 앱과 시스템 설정, 클립보드 글을 한곳에서 찾아요. 화면 문구는 한국어예요.

레이아웃과 문구는 [DESIGN.md](DESIGN.md), [design/unified-mockup.html](design/unified-mockup.html), [design/settings-mockup.html](design/settings-mockup.html)에 있어요. 화면마다 어떻게 들어가는지는 [.cursor/skills/sirchr-feature-map/SKILL.md](.cursor/skills/sirchr-feature-map/SKILL.md)에 정리되어 있어요.

## 설치

권장 설치는 Homebrew예요. 배포는 [Homebrew tap](https://github.com/hangs0908/homebrew-tap)의 cask `sirchr`이고, 릴리스는 [v1.0](https://github.com/hangs0908/sirchr/releases/tag/v1.0)이에요.

```sh
brew install hangs0908/tap/sirchr
```

처음 열면 macOS가 `"sirchr" Not Opened` 알림을 보여 줘요. 그 알림을 닫은 뒤 **시스템 설정 > 개인정보 보호 및 보안**으로 가서 **그래도 열기**를 눌러 주세요.

업데이트는 설정의 **업데이트 확인** 버튼으로 앱 안에서 해요. `brew upgrade`는 업데이트에 쓰지 않아요.

### DMG로 설치

Homebrew를 쓰지 않으면 [최신 릴리스](https://github.com/hangs0908/sirchr/releases/latest)에서 `sirchr-<버전>.dmg`를 받아도 돼요. DMG를 연 뒤 sirchr를 **Applications**로 끌어다 놓으면 설치돼요.

앱은 공증되어 있지 않아서, 처음 열면 macOS가 `"sirchr" Not Opened` 알림을 보여 줘요. 그 알림을 닫은 뒤 **시스템 설정 > 개인정보 보호 및 보안**으로 가서 **그래도 열기**를 눌러 주세요.

## 이렇게 써요

1. **⌥Space**를 누르거나 메뉴 막대 아이콘에서 **sirchr 열기**를 골라요. 창은 화면 가운데 위쪽에 떠요.
2. 검색어가 없으면 **최근 클립보드**가 보여요. ↑↓로 고르고, 오른쪽에서 글 전문이나 이미지를 확인해요.
3. 글자를 입력하면 **앱 → 시스템 설정 → 클립보드 · 글 내용 일치** 순서로 결과가 나와요.
4. 클립보드 항목은 **↵**로 다시 복사하고, **⌥↵**로 이전에 쓰던 앱에 붙여넣어요. 앱이나 설정 항목은 **↵**로 열어요.
5. 입력어가 있으면 **Esc**가 먼저 검색어를 지우고, 비어 있으면 창을 닫아요. 창 밖을 클릭해도 닫혀요.

메뉴 막대 아이콘은 손쉬운 사용 권한 없이도 창을 열어요. 기본 단축키 ⌥Space도 키 하나라서 그 권한 없이 동작해요.

## 검색 창

검색창 오른쪽에서 범위를 바꿀 수 있어요. **전체 ⌘1**, **클립보드 ⌘2**, **앱·설정 ⌘3**이에요. Tab은 검색창과 범위 버튼 사이를 옮겨요.

| 검색어 | 보이는 목록 | 미리보기 |
|---|---|---|
| 비어 있음, 전체 또는 클립보드 | 최근 클립보드. 글과 이미지, 최신순 | 선택한 글 전문 또는 이미지 |
| 입력 중 | 앱, 시스템 설정, 클립보드 글. 빈 섹션은 숨겨요 | 앱·설정 정보, 또는 일치한 클립보드 글 |
| ⌘3이고 검색어 없음 | `앱이나 설정을 찾아보세요` | 앱 목록을 미리 채우지 않아요 |
| 결과가 없음 | `‘…’에 대한 결과가 없어요` | 이미지는 내용으로 검색되지 않는다는 안내 |

<p align="center">
  <img src="docs/search-results.png" width="780" alt="화면을 검색하면 앱, 시스템 설정, 클립보드 글이 함께 나오는 화면" />
</p>

이미지는 내용으로 검색되지 않아요. 검색어를 지운 최근 목록에서 작은 썸네일과 오른쪽 미리보기로 찾아요. 입력 중 목록 아래에는 `이미지는 내용으로 검색되지 않아요. 검색어를 지우면(esc) 최근 목록에서 미리보기로 찾을 수 있어요.`가 보여요.

<p align="center">
  <img src="docs/search-image.png" width="780" alt="최근 클립보드에서 이미지를 고르고 미리보기를 보는 화면" />
</p>

하단 힌트는 고른 항목에 따라 바뀌어요. 클립보드 행에서는 **↵ 복사**, **⌥↵ 붙여넣기**가 보이고, 앱·설정 행에서는 **↵ 열기**가 보여요.

## 클립보드 기록

복사한 텍스트와 이미지를 자동으로 기록해요. 기록은 `~/Library/Application Support/sirchr`에 최신순으로 쌓여요.

| | |
|---|---|
| **개수** | 고정하지 않은 항목은 최근 50개까지 남겨요. |
| **고정** | 검색 창에서 클립보드 행을 고른 뒤 **⌘P**를 누르거나, 행을 오른쪽 클릭해 **고정** / **고정 해제**를 골라요. 고정한 행에는 핀이 보이고, 미리보기에는 `고정`이 붙어요. |
| **남는 항목** | 고정한 항목은 고정하지 않은 기록이 50개를 넘어도 남고, 앱을 다시 켜도 유지돼요. |
| **삭제** | **⌘⌫**는 선택한 클립보드 행을 지워요. 고정한 항목도 지울 수 있어요. 창은 닫히지 않아요. |
| **기록 비우기** | 메뉴 막대의 **기록 비우기…**를 고르면 `기록을 비울까요?`를 물어요. 확인하면 고정하지 않은 기록과 그 이미지 파일을 지우고, 고정한 항목은 남겨요. |
| **기록하지 않는 복사** | 암호 관리자 등이 붙이는 기록 금지 표시가 있으면 저장하지 않아요. 시스템 클립보드는 그대로라서 ⌘C와 ⌘V는 평소처럼 동작해요. |

오른쪽 클릭 메뉴에는 고정만 있어요. 메뉴를 열거나 고른다고 항목이 복사되거나 창이 닫히지는 않아요. 앱·시스템 설정 행에는 이 메뉴가 없어요.

아직 복사한 항목이 없으면 `아직 복사한 항목이 없어요`가 보여요.

## 붙여넣기와 권한

처음 실행하면 **권한 안내** 창이 한 번 떠요. **손쉬운 사용**과 **클립보드 접근**을 하나씩 보여 주고, 각 권한이 왜 필요한지와 지금 허용됐는지를 알려 줘요. **허용하기**를 누르면 시스템 요청이나 해당 시스템 설정이 열려요. 허용하지 않고 **건너뛰기**를 누르거나 **나중에 하기**로 닫아도 앱은 쓸 수 있어요. 안내를 끝내거나 닫으면 다시 자동으로 뜨지 않아요. 메뉴 막대의 **권한 안내…**나 설정 일반 탭의 **권한 안내 다시 보기**로 다시 열 수 있어요.

**⌥↵**나 ⌥클릭은 이전에 쓰던 앱에 바로 붙여넣어요. 이 동작에는 손쉬운 사용 권한이 필요해요. 권한이 없으면 복사는 되고 창은 그대로 있으며, `붙여넣기에는 손쉬운 사용 권한이 필요해요`라고 알려 줘요. 그때는 **↵**로 다시 복사한 뒤 직접 붙여넣으면 돼요.

macOS 15.4 이상에서 클립보드 읽기가 막혀 있으면, 검색어가 비어 있을 때 `클립보드를 읽을 수 없어요`와 **시스템 설정 열기**가 보여요. 그때도 글자를 입력하면 앱과 시스템 설정은 찾을 수 있어요.

설정에서 ⌘S Space처럼 키를 두 개 쓰는 단축키를 저장하면, 그 조합이 전역으로 동작하려면 손쉬운 사용 권한이 필요해요. 권한이 없어도 저장은 되고, 설정에 노란 안내가 보여요.

## 설정

**⌘,** 또는 메뉴 막대의 **설정…**으로 설정 창을 열어요. 검색 창은 닫혀요. 가운데 탭에서 **일반**과 **단축키**를 바꿔요.

<p align="center">
  <img src="docs/settings.png" width="560" alt="설정 창 일반 탭. 로그인 시 자동 실행과 권한 상태" />
</p>

| 탭 | 바꿀 수 있는 것 |
|---|---|
| **일반** | **로그인 시 자동 실행**. 권한 카드에는 sirchr가 쓰는 **손쉬운 사용**과 **클립보드 접근**만 보여요. **업데이트 확인**은 현재 버전을 보여 주고, 새 버전이 있으면 설정 창에서 바로 받아 설치한 뒤 다시 켜요. 일반 탭은 바로 반영되고 저장 버튼이 없어요. |
| **단축키** | 창을 여는 단축키 하나. 기본값은 **⌥Space**예요. 기록기를 누르고 새 키를 입력하면 돼요. **초기화**로 기본값으로 되돌리고, **저장**을 눌러야 적용돼요. |

<p align="center">
  <img src="docs/settings-shortcuts.png" width="560" alt="설정 창 단축키 탭. 창 열기 단축키가 Option Space로 표시됨" />
</p>

단축키를 기록할 때 Esc는 취소, ⌫는 지우기예요. 단축키를 비워 두면 메뉴 막대 아이콘으로만 창을 열 수 있어요. ⌘Space처럼 시스템이 쓰는 조합은 저장할 수 없어요. ⌘, ⌥, ⌃ 없이 키만 누르면 저장되지 않아요.

## 단축키

창을 여는 단축키만 전역이에요. 나머지 키는 검색 창이 열려 있을 때 동작해요.

| 키 | 동작 |
|---|---|
| ⌥Space (기본, 설정에서 변경) | 검색 창 열기 / 닫기 |
| 글자 입력 | 앱·시스템 설정과 클립보드 글 검색. 이미지는 빠짐 |
| ↑ / ↓ | 목록 이동. 섹션을 넘어가요 |
| ⌘1 / ⌘2 / ⌘3 | 범위: 전체 / 클립보드 / 앱·설정 |
| Tab | 검색 입력과 범위 버튼 사이 이동 |
| ↵ 또는 클릭 | 클립보드 항목은 다시 복사, 앱·설정은 열기 |
| ⌥↵ 또는 ⌥클릭 | 클립보드 항목을 이전 앱에 붙여넣기 |
| ⌘P | 선택한 클립보드 항목 고정 / 고정 해제 |
| 클립보드 행 오른쪽 클릭 | 고정 또는 고정 해제 |
| ⌘⌫ | 선택한 클립보드 항목 삭제 |
| Esc | 입력어가 있으면 지우기, 없으면 창 닫기 |
| ⌘, | 설정 열기 |

## 메뉴 막대

메뉴 막대 아이콘을 누르면 이런 항목이 나와요.

- **sirchr 열기 (⌥Space)** — 단축키를 비우면 **sirchr 열기**만 보여요
- **설정…**
- **권한 안내…**
- **기록 비우기…** — 고정하지 않은 기록이 없으면 선택할 수 없어요
- **손쉬운 사용 허용…** — 저장한 단축키가 키 두 개이고 권한이 없을 때만 보여요
- **sirchr 종료**

## 개발

macOS 13 이상에서 빌드해요.

```sh
swift test
swift build -c release
bash Scripts/make-app.sh
bash Scripts/make-release.sh
swiftlint --strict
```

`Scripts/make-app.sh`는 `dist/sirchr.app`을 만들어요. 키체인에 `Neat Local Development` 서명 인증서가 있으면 그걸로 서명하고, 없으면 ad-hoc으로 서명해요. `SIRCHR_CODESIGN_IDENTITY`와 `SIRCHR_CODESIGN_KEYCHAIN`으로 바꿀 수 있어요. `SIRCHR_SHORT_VERSION`으로 번들 버전을 바꿀 수 있어요. GitHub Actions는 테스트, `swift build -c release`, SwiftLint, `Scripts/make-app.sh`, `Scripts/make-release.sh`를 실행해요.

릴리스 자산은 `Scripts/make-release.sh` 하나로 만들어요. 이미 서명된 `dist/sirchr.app`을 `dist/sirchr-<버전>.zip`과 `dist/sirchr-<버전>.dmg`로 묶어요. zip은 Homebrew와 설정의 **업데이트 확인**이 받고, dmg는 앱과 Applications 바로가기가 들어 있는 읽기 전용 이미지예요. `Scripts/make-dmg.sh`는 그 dmg만 만들며, 앱을 다시 서명하지 않아요.

배포는 `App/Info.plist`의 번들 버전을 올리는 PR을 병합한 뒤 `v<버전>` 태그를 푸시하면 돼요. GitHub Actions가 테스트와 lint를 통과한 다음 서명하고, designated requirement를 검사한 뒤 GitHub 릴리스에 zip과 dmg를 올려요. Homebrew cask 갱신은 이 저장소가 아니라 [homebrew-tap](https://github.com/hangs0908/homebrew-tap)에서 해요.

설정 창의 **업데이트 확인**은 GitHub 최신 릴리스(`vX.Y`, 자산 `sirchr-X.Y.zip`)를 확인해요. 테스트할 때는 `SIRCHR_UPDATE_FEED_URL`에 로컬 JSON 파일 경로를 넣을 수 있어요. `SIRCHR_UPDATE_LOG`는 업데이트 로그 파일 경로이고, `SIRCHR_OPEN_SETTINGS=1`이면 실행할 때 설정 창을 열어요.

배포용 서명은 키체인에 `Developer ID Application` 인증서가 있을 때 `SIRCHR_CODESIGN_IDENTITY`로 그 identity를 지정하면 돼요. 이때 hardened runtime과 timestamp를 붙여 서명해요. 공증은 스크립트에 넣지 않았어요. 서명한 앱은 `bash Scripts/make-release.sh`로 zip과 dmg를 만들기 전에, `xcrun notarytool submit`으로 올린 뒤 `xcrun stapler staple dist/sirchr.app`으로 티켓을 붙이면 돼요. 인증서, 개인키, 비밀번호, Apple 계정 정보는 저장소에 넣지 마세요. 태그 릴리스 서명은 GitHub Actions 비밀값 `SIRCHR_SIGNING_P12_BASE64`와 `SIRCHR_SIGNING_P12_PASSWORD`로만 가져와요.

### 폴더

- `App/` — 메뉴 막대 앱, 검색 창, 설정, 단축키, 클립보드
- `AppIcon/` — 앱 아이콘. `icon_1024x1024.png`가 원본이에요
- `Sources/SirchrCore/` — 클립보드 저장, 검색, 단축키 규칙
- `Scripts/` — 앱 번들, 릴리스 zip, DMG, 태그 릴리스 서명과 검사
- `Tests/SirchrCoreTests/` — 기록 개수, 순서, 고정, 검색 묶음 테스트

라이선스: MIT. Copyright (c) 2026 Hangjin (hangs0908). 자세한 내용은 [LICENSE](LICENSE)를 보세요.
