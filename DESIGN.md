# DESIGN.md — sirchr (앱·시스템 설정 검색 + 클립보드 기록)

오너가 직접 쓰는 macOS 메뉴 막대 앱 **sirchr**. 단축키 하나(기본 **⌥Space**, Option+Space, 설정에서 변경 가능)로 창 하나가 열리고, 그 창에서 앱·시스템 설정 검색과 최근 클립보드 50개를 함께 쓴다.

- 화면 흐름: [docs/flow.md](docs/flow.md)
- 합친 창 목업: [design/unified-mockup.html](design/unified-mockup.html) (라이트/다크 전환 포함)
- 설정 창 목업: [design/settings-mockup.html](design/settings-mockup.html)
- 권한·단축키 조사: [docs/platform-findings.md](docs/platform-findings.md)

## 1. 정보 구조와 전환 방식

### 제안
| 검색창 | 목록 | 미리보기(오른쪽) |
|---|---|---|
| 비어 있음 | 최근 클립보드 50개, 글 + 이미지, 최신순 | 선택한 클립보드 항목: 글 전문 또는 이미지 |
| 입력 중 | 섹션 고정 순서 **앱 → 시스템 설정 → 클립보드 · 글 내용 일치** | 앱/설정 정보, 또는 클립보드 글(일치 부분 강조) |

- 주어진 예시("빈 검색창이면 클립보드 목록, 입력하면 검색 결과와 클립보드 일치 항목을 같이")를 기본 전환으로 채택한다. 모드를 따로 고르지 않아도 되고, 창을 열자마자 최근 복사 항목이 보인다.
- **이미지 구분**: 이미지는 내용으로 검색되지 않는다. 이미지는 **빈 검색 상태의 목록**에서 행 오른쪽 썸네일(28×20px)과 오른쪽 미리보기로 찾는다. 입력 중 결과에는 이미지 클립보드를 넣지 않는다. 입력 중 목록 아래에 "이미지는 내용으로 검색되지 않아요…" 안내를 두고, 결과 없음 화면에서도 같은 안내를 한다.
- **섹션 순서 고정**: 클립보드 글이 많이 걸려도 앱·설정 위치가 밀리지 않는다.
- **범위 전환**: 검색창 오른쪽 세그먼트 `전체 ⌘1` · `클립보드 ⌘2` · `앱·설정 ⌘3`. 넣는다. ⌘2 + 빈 입력 = 이미지 포함 50개, ⌘2 + 입력 = 클립보드 글 일치만. ⌘3 + 빈 입력 = 이름을 입력하라는 안내만 보이고, 앱 목록은 미리 채우지 않는다.
- **Esc 두 단계**: 입력어가 있으면 지우고 클립보드 목록으로, 비어 있으면 창 닫기.

### 근거
- Spotlight는 ⌘Space로 열고 입력하면 결과가 바로 나오며, Return이나 화살표로 결과를 고른다. 가운데 뜨는 검색 창의 기준 사례다. [Apple 지원: Spotlight](https://support.apple.com/guide/mac-help/search-with-spotlight-mchlp1008/mac)
- Raycast Root Search는 검색창 하나에 결과를 보여 주고, ↑↓ 이동, ↵ 실행, Esc로 창 닫기를 쓴다. [Raycast Search Bar](https://manual.raycast.com/search-bar), [Raycast Keyboard Shortcuts](https://manual.raycast.com/keyboard-shortcuts)
- Raycast의 Clipboard History는 Root Search 안의 별도 명령이고, ↵는 붙여넣기, 동작 패널의 "Copy to Clipboard"(⌘↵)는 복사다. 한 창에 합치는 이번 안에서는 ↵의 뜻이 항목 종류마다 달라지므로 하단 힌트를 선택 항목에 맞춰 바꾼다. [Raycast Clipboard History](https://manual.raycast.com/clipboard-history.md)
- Maccy는 ↵/클릭으로 복사, ⌥↵/⌥클릭으로 붙여넣기 한다. 클립보드 항목의 복사·붙여넣기 구분은 이를 따른다. [Maccy](https://maccy.app), [Maccy README](https://github.com/p0deje/Maccy)
- Apple HIG Searching: 검색 범위를 분명히 보여 주고(placeholder, scope bar), 검색이 중요하면 눈에 잘 띄는 자리에 둔다. [HIG Searching](https://developer.apple.com/design/human-interface-guidelines/searching)

## 2. 레이아웃

| 항목 | 값 |
|---|---|
| 합친 창 크기 | 780 × 500 pt, 화면 가로 가운데, 세로 위쪽 약 20% 지점 |
| 검색 영역 높이 | 60 pt, 입력 글자 22 pt |
| 목록 너비 | 340 pt (왼쪽), 나머지는 미리보기 |
| 목록 행 높이 | 36 pt, 행 안쪽 좌우 8 pt, 행 사이 1 pt, 행 모서리 6 pt |
| 섹션 머리 | 11 pt semibold, 보조 텍스트 색, 오른쪽에 개수 |
| 미리보기 | 배경 subtle, 안쪽 여백 16 pt, 아래 메타 줄(종류·글자 수/크기·복사한 앱·시각) |
| 하단 힌트 줄 | 32 pt |
| 창 모서리 | 12 pt |
| 설정 창 크기 | 560 pt 너비, 내용에 따라 높이. 제목 막대 40 pt, 신호등 버튼 |

시각적 위계: 검색 입력(22 pt) → 선택된 행(강조색 배경 + 흰 글자) → 목록 본문(13 pt) → 섹션 머리·메타·힌트(11 pt 보조색).

그리드와 간격은 4 pt 단위. 창 위치는 Spotlight처럼 기억하지 않고 매번 가운데 위쪽에 띄우는 것을 기본으로 한다(변경 가능).

## 3. 색 토큰

시스템 동적 색을 우선 쓰고, 아래 값은 목업용 고정값이다. HIG는 시스템 색을 쓰고 사용자 지정 색에는 라이트/다크 값을 모두 두라고 한다. [HIG Color](https://developer.apple.com/design/human-interface-guidelines/color)

| 토큰 | 라이트 | 다크 | 용도 |
|---|---|---|---|
| bg-window | #FFFFFF | #1E1E1E | 창 배경, 목록 배경 |
| bg-subtle | #F5F5F7 | #2C2C2E | 미리보기 배경, 안내 상자 |
| bg-hover | #E8E8ED | #3A3A3C | 행 hover, 키캡 배경 |
| text-primary | #1D1D1F | #F5F5F7 | 본문 |
| text-secondary | #636368 | #AEAEB2 | 보조 텍스트, 번호, 섹션 머리 |
| selection | #0066CC | #0A64D6 | 선택된 행 배경, 기본 버튼 |
| on-selection | #FFFFFF | #FFFFFF | 선택 행 글자 |
| accent / focus | #0066CC | #409CFF | 포커스 링, 링크형 버튼, 캐럿 |
| danger | #B3261E | #FF6961 | 오류 테두리·문구 |
| warning-bg | #FFF4D6 | #3D3216 | 경고 배너, 미리보기 일치 강조 |
| warning-text | #6B4A00 | #FFD60A | 경고 문구 |
| border-strong | #76767B | #8E8E93 | 기록기·버튼 테두리 |
| separator | rgba(0,0,0,.12) | rgba(255,255,255,.14) | 구분선(장식) |

시스템 파랑(#007AFF 라이트, #0A84FF 다크)은 흰 글자와 각각 4.02:1, 3.65:1이라 선택 행 배경으로 쓰지 않고 더 어두운 파랑을 쓴다.

### 대비 (WCAG 상대 휘도 공식으로 계산)

| 전경 / 배경 | 라이트 | 다크 | 기준 |
|---|---|---|---|
| 본문 / 창 배경 | #1D1D1F / #FFFFFF = **16.83:1** | #F5F5F7 / #1E1E1E = **15.31:1** | 4.5:1 |
| 본문 / 미리보기 배경 | #1D1D1F / #F5F5F7 = **15.46:1** | #F5F5F7 / #2C2C2E = **12.80:1** | 4.5:1 |
| 본문 / hover 배경 | #1D1D1F / #E8E8ED = **13.78:1** | #F5F5F7 / #3A3A3C = **10.42:1** | 4.5:1 |
| 보조 / 창 배경 | #636368 / #FFFFFF = **5.97:1** | #AEAEB2 / #1E1E1E = **7.54:1** | 4.5:1 |
| 보조 / 미리보기 배경 | #636368 / #F5F5F7 = **5.49:1** | #AEAEB2 / #2C2C2E = **6.30:1** | 4.5:1 |
| 보조 / hover 배경 | #636368 / #E8E8ED = **4.89:1** | #AEAEB2 / #3A3A3C = **5.13:1** | 4.5:1 |
| 선택 행 글자 / 선택 배경 | #FFFFFF / #0066CC = **5.57:1** | #FFFFFF / #0A64D6 = **5.52:1** | 4.5:1 |
| 포커스 링 / 창 배경 | #0066CC / #FFFFFF = **5.57:1** | #409CFF / #1E1E1E = **5.89:1** | 3:1 |
| 포커스 링 / 미리보기 배경 | #0066CC / #F5F5F7 = **5.11:1** | #409CFF / #2C2C2E = **4.92:1** | 3:1 |
| 오류 / 창 배경 | #B3261E / #FFFFFF = **6.54:1** | #FF6961 / #1E1E1E = **5.91:1** | 4.5:1 |
| 경고 문구 / 경고 배경 | #6B4A00 / #FFF4D6 = **7.36:1** | #FFD60A / #3D3216 = **8.93:1** | 4.5:1 |
| 미리보기 일치 강조 글자 / 강조 배경 | #1D1D1F / #FFF4D6 = **15.36:1** | #F5F5F7 / #3D3216 = **11.57:1** | 4.5:1 |
| 기록기 테두리 / 창 배경 | #76767B / #FFFFFF = **4.52:1** | #8E8E93 / #1E1E1E = **5.11:1** | 3:1 |

- 처음 보조색으로 잡은 #6E6E73는 hover 배경 #E8E8ED 위에서 4.15:1이라 #636368로 바꿨다.
- 선택 행 배경과 창 배경의 대비는 라이트 5.57:1, 다크 3.02:1로 3:1 이상이다.

## 4. 타이포그래피

macOS 시스템 폰트 SF Pro. HIG의 macOS 기본 글자 크기는 13 pt, 최소 10 pt다. [HIG Typography](https://developer.apple.com/design/human-interface-guidelines/typography)

| 역할 | 스타일 | 크기 / 줄 높이 | 굵기 |
|---|---|---|---|
| 검색 입력 | Title 1 | 22 / 26 pt | Regular |
| 미리보기 앱 이름 | Title 2 | 17 / 22 pt | Semibold |
| 빈 상태·결과 없음 제목 | Title 3 | 15 / 20 pt | Semibold |
| 설정 창 제목 | Title 3 | 15 / 20 pt | Semibold |
| 목록 행, 미리보기 본문, 설정 레이블 | Body | 13 / 16 pt | Regular (선택 행은 Semibold) |
| 미리보기 코드·URL | Body, monospaced | 13 / 18 pt | Regular |
| 섹션 머리, 메타, 힌트, 키캡, 설정 보조 설명 | Subheadline | 11 / 14 pt | Regular (섹션 머리는 Semibold) |

## 5. 간격 스케일

4, 8, 12, 16, 24, 32 pt. 행 안쪽 8 pt, 아이콘과 글자 사이 8 pt, 미리보기 안쪽 16 pt, 설정 폼 바깥 여백 24 pt, 설정 그룹 안 행 사이 구분선.

## 6. 컴포넌트 상태

### 목록 행 (클립보드 · 앱 · 시스템 설정)
| 상태 | 표현 |
|---|---|
| 기본 | 배경 없음, 본문 text-primary, 번호·아이콘 text-secondary |
| hover | 배경 bg-hover. 키보드 선택은 바뀌지 않음 |
| 키보드 선택(selected) | 배경 selection, 글자·아이콘 on-selection. 입력 포커스는 검색창에 머무르므로 선택 행은 `aria-activedescendant`로 알림 |
| 키보드 선택 + 목록에 포커스 | 위 표현 + 2 pt 외곽선(라이트 accent, 다크 #FFFFFF), 2 pt 띄움 |
| disabled | 해당 없음 (결과는 항상 실행 가능). 열 수 없는 앱은 목록에서 빼는 것을 권장 |
| loading | 결과 대신 스켈레톤 행 (앱 목록을 처음 읽을 때만, 필요 여부 확인 필요) |
| empty | 빈 검색 + 기록 없음: "아직 복사한 항목이 없어요" |
| 결과 없음 | 입력 중 + 일치 없음: "‘…’에 대한 결과가 없어요" + 이미지 안내 |
| error | 권한 등으로 기록을 읽지 못할 때 안내 + "시스템 설정 열기" (필요 권한은 확인 필요) |

### 검색 입력
기본(placeholder 보조색) · 입력 중(캐럿 accent) · 포커스는 창이 열린 동안 항상 입력창에 있음(캐럿으로 표시).

### 범위 세그먼트
기본 · hover(배경 bg-subtle) · 선택(배경 selection, 흰 글자) · 키보드 focus(3 pt accent 외곽선, 2 pt 띄움).

### 단축키 기록기 (설정)
| 상태 | 표현 |
|---|---|
| 기본 | 현재 조합 표시(예: ⌥ Space), 1 pt border-strong 테두리, 높이 28 pt, 최소 너비 132 pt |
| hover | 배경 bg-hover |
| focus | 3 pt accent 외곽선, 1 pt 띄움 |
| 기록 중 | 테두리 accent, 배경 연한 accent, "단축키를 누르세요" + 캐럿. Esc 취소, ⌫ 지우기 |
| 충돌 오류 | 2 pt danger 테두리 + 아래에 오류 아이콘과 이유. 저장 비활성 |
| 비움 | "없음", 메뉴 막대 아이콘으로만 열 수 있다는 안내 |
| disabled | 기록기를 쓸 수 없을 때 불투명도 45% (현재 화면에는 없음) |
| loading | 저장 중 전역 단축키 재등록이 늦어질 때만 저장 버튼에 표시 (필요 여부 확인 필요) |

충돌 판정:
1. 알려진 시스템 단축키와 같음 → 오류. 저장 비활성. 예: ⌘Space = Spotlight. ⌥⌘Space를 기록하면 "Finder 창에서 Spotlight 검색" 오류다. [Mac keyboard shortcuts](https://support.apple.com/en-us/102650)
2. 다른 앱이 등록한 전역 단축키와 같음 → 오류. 키 하나짜리 단축키만 Carbon `RegisterEventHotKey`의 `eventHotKeyExistsErr`(-9878)로 알 수 있다. 키를 두 개 쓰는 조합은 다른 앱의 단축키를 조회할 수 없다.
3. ⌘·⌥·⌃ 없이 키만 누름 → 오류. 저장 비활성.
- 기본값 ⌥Space는 그 지원 문서의 시스템 단축키 목록에 없다. 키 하나라서 Carbon `RegisterEventHotKey`로 등록되고, 손쉬운 사용 권한이 없어도 동작한다.
- ⌘S Space처럼 키를 두 개 쓰는 조합도 설정에서 고를 수 있다. ⌘S는 문서 저장, ⌘Space는 Spotlight라서 앞쪽 키만 겹치고, 조합 전체는 그 목록에 없다. 키를 두 개 쓰므로 전역으로 동작하려면 손쉬운 사용 권한이 필요하고, 권한이 없으면 노란 안내를 보이되 저장은 막지 않는다.
- 이전 안의 "두 단축키가 같음" 충돌은 단축키가 하나가 되어 없어졌다.

### 버튼
기본 · hover(배경 bg-hover) · focus(3 pt accent 외곽선) · disabled(불투명도 40%, 저장·되돌리기) · 기본 버튼(배경 selection, 흰 글자).

## 7. 키보드 조작

| 키 | 동작 |
|---|---|
| ⌥Space (기본, 변경 가능) | 합친 창 열기 / 닫기 |
| 글자 입력 | 앱·시스템 설정 + 클립보드 글 내용 일치 검색 (이미지 제외) |
| ↑ / ↓ | 목록 이동, 섹션을 넘어 이동 |
| ⌘1 / ⌘2 / ⌘3 | 범위: 전체 / 클립보드 / 앱·설정 |
| ↵ | 클립보드 항목: 다시 복사 · 앱/설정: 열기 |
| ⌘C | 검색어 선택이 없고 클립보드 항목이 선택되어 있으면 ↵와 같이 다시 복사. 검색어를 선택했으면 그 글자를 복사. 앱·설정 행에서는 새 동작을 하지 않음 |
| ⌥↵ | 클립보드 항목: 붙여넣기 |
| ⌘⌫ | 선택한 클립보드 항목 삭제. 고정된 항목도 지운다 |
| ⌘P | 선택한 클립보드 항목 고정 / 고정 해제 |
| 클립보드 행 오른쪽 클릭 | 메뉴에서 `고정` 또는 `고정 해제`. ⌘P와 같다. 복사하거나 창을 닫지 않는다 |
| Esc | 입력어가 있으면 지우기, 없으면 창 닫기 |
| ⌘, | 설정 열기 |
| Tab | 검색 입력 ↔ 범위 세그먼트 |

하단 힌트 줄은 선택된 항목 종류에 따라 "↵ 복사 · ⌥↵ 붙여넣기" 또는 "↵ 열기"로 바뀐다. 빈 검색의 클립보드 행에서는 ⌘P 고정과 ⌘⌫ 삭제도 보인다. 고정한 행에는 핀 표시가 붙는다. 클립보드 행을 오른쪽 클릭하면 `고정` 또는 `고정 해제`만 있는 메뉴가 뜬다. 앱·시스템 설정 행에는 이 메뉴가 없다. 메뉴 막대의 `기록 비우기…`는 확인 뒤 고정하지 않은 기록과 그 이미지 파일을 지우고, 고정한 항목은 남긴다.

## 8. 접근성

- 텍스트 대비 4.5:1 이상: 위 표의 모든 텍스트 조합이 통과한다. [WCAG 2.2 1.4.3](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
- 포커스 표시: 키보드 포커스가 보여야 한다. 포커스 링은 3 pt, 주변과 3:1 이상. [WCAG 2.2 2.4.7](https://www.w3.org/WAI/WCAG22/Understanding/focus-visible.html), [2.4.13 Focus Appearance](https://www.w3.org/WAI/WCAG22/Understanding/focus-appearance.html)
- 선택 행 표시는 색만이 아니라 채움 + (포커스 시) 외곽선으로 구분한다. 일치 부분 강조도 색 배경만이 아니라 굵게 + 밑줄로 표시한다.
- 컴포넌트 경계 대비 3:1: 기록기 테두리 통과. [WCAG 2.2 1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- 포인터 대상: WCAG 최소 24×24 px. 목록 행 36 pt, 결과 행은 이보다 큼, 기록기 높이 28 pt, 지우기 버튼 24×24 pt. macOS HIG 기본 컨트롤 크기 28×28 pt. [WCAG 2.2 2.5.8](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html), [HIG Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- 키보드만으로 모든 조작이 가능해야 하고, Full Keyboard Access와 충돌하지 않아야 한다. [HIG Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards)
- 이미지 썸네일과 미리보기에는 대체 텍스트(예: "이미지 썸네일", "노을 지는 산 풍경 스크린샷")를 둔다.
- 다크 모드에서도 대비를 확인한다. HIG Dark Mode는 최소 4.5:1을 요구한다. [HIG Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)

## 9. 구현에서 정한 것

조사 내용과 출처는 [docs/platform-findings.md](docs/platform-findings.md)에 있다. 이 저장소를 만든 환경은 Linux라서, 아래는 macOS에서 실행해 확인한 결과가 아니다.

1. 붙여넣기는 이전 앱에 ⌘V를 보내는 방식이라 손쉬운 사용 권한이 필요하다. 권한이 없으면 복사만 하고 안내를 띄운다.
2. 클립보드 기록은 `changeCount`가 바뀔 때 일반 페이스트보드를 읽는다. macOS 15.4의 `accessBehavior`가 `.alwaysDeny`이면 읽기를 멈추고 안내를 보여 준다. 그 안내가 모든 Mac에서 켜져 있는지는 문서와 개발자 기록만 있고, 이 환경에서는 확인하지 못했다.
3. 시스템 설정은 `x-apple.systempreferences:` URL로 연다. 목록은 커뮤니티가 정리한 macOS 26 URL을 바탕으로 하고, 이 환경에서는 열어 보지 못했다.
4. 기본 단축키는 ⌥Space다. Apple 지원 문서의 시스템 단축키와 같지 않고, 키 하나라서 손쉬운 사용 없이 동작한다. ⌘S Space처럼 키를 두 개 쓰는 조합은 그 권한이 필요하다. ⌥⌘Space는 그 문서에 Finder Spotlight로 있으므로, 기록하면 오류다.
5. 다른 앱의 전역 단축키는 키 하나짜리 등록이 실패할 때만 알 수 있다.
6. 범위 전환 ⌘1/⌘2/⌘3는 넣는다.
7. 목업은 Linux 브라우저에서 렌더했다. SF Pro가 없어 대체 글꼴로 보였고, 실제 macOS에서의 글자 모양은 확인하지 못했다.

## 참고 자료

- Apple HIG: [Searching](https://developer.apple.com/design/human-interface-guidelines/searching) · [Color](https://developer.apple.com/design/human-interface-guidelines/color) · [Typography](https://developer.apple.com/design/human-interface-guidelines/typography) · [Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode) · [Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards) · [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- Apple 지원: [Spotlight](https://support.apple.com/guide/mac-help/search-with-spotlight-mchlp1008/mac) · [Mac keyboard shortcuts](https://support.apple.com/en-us/102650)
- Raycast: [Search Bar](https://manual.raycast.com/search-bar) · [Keyboard Shortcuts](https://manual.raycast.com/keyboard-shortcuts) · [Clipboard History](https://manual.raycast.com/clipboard-history.md)
- Maccy: [maccy.app](https://maccy.app) · [README](https://github.com/p0deje/Maccy)
- WCAG 2.2: [1.4.3](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) · [1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html) · [2.4.7](https://www.w3.org/WAI/WCAG22/Understanding/focus-visible.html) · [2.4.13](https://www.w3.org/WAI/WCAG22/Understanding/focus-appearance.html) · [2.5.8](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
