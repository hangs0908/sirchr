---
name: sirchr-feature-map
description: Map of every sirchr screen and how to reach it. Use when reading a bug report, reproducing a UI state, or checking which shortcut, permission, or search scope produces a screen.
---

# sirchr feature map

sirchr is a macOS menu-bar app. One window searches apps, System Settings panes, and clipboard text, and shows the last 50 clipboard items when the search field is empty. UI copy is Korean. The default global shortcut is Option+Space (shown as ⌥Space).

Screens below use the names from `design/unified-mockup.html` and `design/settings-mockup.html`. If a report says “the yellow warning” or quotes a Korean string, match it here before changing code.

## How the window opens and closes

- Menu bar icon (white window outline with a caret, no background) → sirchr 열기. Works with no Accessibility permission.
- Global shortcut. Default ⌥Space. It is one key, so Carbon registers it and it works with no Accessibility permission. Changed in Settings. A two-key shortcut such as ⌘S Space can still be saved, and that chord needs Accessibility. If the shortcut was cleared, only the menu bar opens the window.
- Pressing the shortcut again, clicking outside the window, or Esc when the search field is empty closes it and returns to the previously focused app.
- Esc when the field has any characters, including spaces, clears the field and does not close.
- ⌘, or the menu item 설정… opens Settings and closes the search window.

The search window is 780×500, centered, with its top edge about 18% of the way down the visible screen. It does not remember a dragged position.

## Search window

The field placeholder is `앱·설정 검색 또는 클립보드 검색`. Scope segments on the right are `전체 ⌘1`, `클립보드 ⌘2`, `앱·설정 ⌘3`. Tab moves the focus ring between the field and the segments; the text caret stays in the field. Left and Right change scope only while the segment ring is showing.

Empty or whitespace-only query, scope 전체 or 클립보드: section `최근 클립보드`, newest first, text and images, count `N개 · 글과 이미지`. Apps and Settings are hidden. Images are 28×20 thumbnails on the row and a full preview on the right.

Typed query: sections in this order only, empty sections omitted: `앱`, `시스템 설정`, `클립보드 · 글 내용 일치`. Clipboard matches are text only, in history order. Image items are omitted even if their label contains the query. Under the list: `이미지는 내용으로 검색되지 않아요. 검색어를 지우면(esc) 최근 목록에서 미리보기로 찾을 수 있어요.`

⌘3 with an empty field does not list every app. It shows `앱이나 설정을 찾아보세요`.

| Mockup state | What you see | How to reach it |
|---|---|---|
| 1. Empty search, text preview | Recent clipboard, first row selected, text on the right. Footer: ↵ 복사, ⌥ ↵ 붙여넣기, ↑ ↓ 이동, the typing hint, ⌘ ⌫ 삭제, esc 닫기 | Open the window after at least one text copy |
| 2. Image preview | Same list, an image row selected. Preview is the image. Meta says 이미지, pixel size, PNG size | Arrow to an image row, or click it. Only possible with an empty query (or ⌘2 and an empty query) |
| 3. Hover | A row has a hover background. The blue selection does not move | Move the pointer over a row that is not selected |
| 4. Scope focus | 3 pt ring around the segments. The selected row has no extra ring | Tab once |
| 5. Typed, app selected | Sections 앱 → 시스템 설정 → 클립보드. Footer: ↵ 열기, ↑ ↓ 이동, esc 입력 지우기. No delete hint | Type a query that matches an app, for example 디 if 디스크 유틸리티 is installed |
| 6. Typed, clipboard text selected | Preview highlights matches in bold, underline, and the warning background. Footer is 복사 / 붙여넣기, not 삭제 | From state 5, arrow down to a clipboard row |
| 7. Hover while typing | Hover background on another row, selection unchanged | Pointer over a non-selected row while a query is present |
| 8. No results | `‘…’에 대한 결과가 없어요` plus the image note when the scope includes clipboard | Type a query that matches nothing, such as a screenshot’s pictured text. Image labels are not searched |
| 9. ⌘2 while typing | Only `클립보드 · 글 내용 일치`. Images still hidden | ⌘2, or click 클립보드, then type |
| 10. ⌘2 and empty | Full recent list, images included | ⌘2 and clear the field with Esc |
| 11. Empty history | `아직 복사한 항목이 없어요` | First launch, or after every clipboard row was deleted with ⌘⌫ |

Return or a click copies a clipboard row back to the pasteboard and closes the window. Command-C does the same when a clipboard row is selected and the search field has no selected text. If the search field has a selection, Command-C copies that text. On an app or Settings row, Command-C does not copy or open anything. Option-Return or Option-click pastes it into the app that was focused before the window opened. On an app or Settings row, Return or a click opens it. Option-Return on those rows does nothing. The footer still shows ↵ 복사 and does not add ⌘C.

⌘⌫ deletes the selected clipboard row and does not close the window. It still works while typing, and it deletes a pinned row too. The footer shows ⌘ ⌫ 삭제 only on the recent-clipboard list.

⌘P pins or unpins the selected clipboard row. A pinned row shows a pin and the preview meta says `고정`. The footer shows `⌘ P 고정` or `⌘ P 고정 해제` on the recent-clipboard list. Right-clicking a clipboard row opens a menu with `고정`, or `고정 해제` when that row is already pinned. Choosing it does the same thing as ⌘P. The right-click and the menu do not copy the row and do not close the search window. App and Settings rows have no pin menu. The menu has no copy or delete item. Pinned rows stay when unpinned history grows past 50, and they stay after relaunch. `history.json` written before pinning still loads; missing `pinned` means unpinned.

Copies whose pasteboard types include a do-not-record marker are not saved. The markers are `org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`, `org.nspasteboard.AutoGeneratedType`, `com.agilebits.onepassword`, `com.typeit4me.clipping`, `de.petermaurer.TransientPasteboardType`, `Pasteboard generator type`, and `net.antelle.keeweb`. The system clipboard is not changed.

### Paste needs Accessibility

If Option-Return is used and Accessibility is not trusted, the copy still happens, the window stays up, and a card says `붙여넣기에는 손쉬운 사용 권한이 필요해요` / `지금은 복사만 했어요`. Buttons: `확인` (close), `시스템 설정 열기` (Accessibility privacy URL). Esc or Return on that card is the same as 확인. Clicking outside does not dismiss it.

### Clipboard read blocked

If `NSPasteboard.accessBehavior` is `.alwaysDeny` (macOS 15.4+) and the query is empty on 전체 or 클립보드, the list is replaced by `클립보드를 읽을 수 없어요` and `시스템 설정 열기`. Typing can still search apps and Settings.

### Chord without Accessibility

The default ⌥Space works without Accessibility. The window still opens from the menu bar. A saved two-key chord does nothing until Accessibility is granted. Settings shows a yellow note, not a red error, and Save stays enabled. The menu gains `손쉬운 사용 허용…` while the saved shortcut uses two keys and trust is missing. The first launch prompts once, and only when that saved shortcut needs a tap.

## First-run permission guide

A titled window `권한 안내`, 560 pt wide, opens once on a fresh install. It walks the same two permissions as the Settings card, one at a time: `손쉬운 사용`, then `클립보드 접근`. Each step shows a short Korean reason, the live status `허용됨` or `아직 허용되지 않음`, and `허용하기`. Accessibility prompts and opens Accessibility privacy. Clipboard access opens pasteboard privacy. The user can `건너뛰기`, go `이전`, or close with `나중에 하기`, Esc, or the close button. The app stays usable without either grant. Finishing or closing writes `didFinishPermissionOnboarding` and the window does not open again by itself. An install that already has `openShortcut`, `didPromptAccessibility`, or the `Application Support/sirchr` folder is treated as an existing user and does not see the guide automatically. Reopen it from the menu item `권한 안내…` or the Settings general tab button `권한 안내 다시 보기`.

## Settings window

Title `설정`, 560 pt wide, height follows the selected tab. Opens on `일반`. A centered pill switches `일반` and `단축키`.

`일반` has three cards and no save bar. `일반` card: `로그인 시 자동 실행` with a switch (`SMAppService.mainApp`). If the system needs approval, the row adds `시스템 설정 > 로그인 항목에서 sirchr를 허용해 주세요.` and `로그인 항목 열기`. A failed register or unregister shows the error under the row and leaves the switch on the live status. `권한` card lists only the two permissions the app uses, split by a divider:

- `손쉬운 사용` (required). Detail: `두 키 단축키와 바로 붙여넣기(⌥↵)에 필요합니다`. Granted shows a green `허용됨` that opens Accessibility privacy. Denied shows `허용하기`, which prompts with `AXTrustedCheckOptionPrompt` and opens that pane.
- `클립보드 접근` with a `선택` badge. Detail: `복사한 텍스트와 이미지를 자동으로 기록합니다`. Denied only when macOS 15.4+ pasteboard access is `.alwaysDeny`; otherwise the row says `허용됨`. Denied shows `설정 열기`, which opens pasteboard privacy. Granted opens the same pane.

Screen Recording, Input Monitoring, and Menu Bar Layout Access are not shown. Status refreshes when the window opens, when it becomes key, and on the 1.5s timer.

`업데이트` card: `현재 버전` plus the running `CFBundleShortVersionString`, and `업데이트 확인`. The check is manual. It reads the latest GitHub release for hangs0908/sirchr, compares versions numerically, and if a newer `sirchr-X.Y.zip` exists it downloads, verifies the bundle id, version, and the running app’s designated requirement, replaces the installed `.app`, then relaunches. Already current shows `최신 버전입니다`. Failures stay in the card in Korean: network, missing asset, signature mismatch, no write permission.

`단축키` uses the same card. One recorder, label `창 열기`, subtitle `앱·설정 검색과 클립보드 기록을 함께 쓰는 창을 열어요`. Footer: `기본값: ⌥Space` and `초기화` (VoiceOver: `기본값으로 되돌리기`). A missing Accessibility grant for a two-key draft is an inline warning banner. `취소` / `저장` sit on this tab only.

Click the recorder, or focus it and press Space or Return, to record. Recording suspends the live shortcut. The recorder shows `단축키를 누르세요`. Status line: `Esc 취소 · ⌫ 지우기`. Esc restores the previous draft. Delete with no ⌘ ⌥ ⌃ clears the shortcut. A key with no ⌘, ⌥, or ⌃ ends recording and shows that key plus `⌘, ⌥, ⌃ 중 하나 이상을 함께 눌러 주세요`. A chord is committed on the first key-up, so the keys have to overlap.

| Mockup state | What you see | How to reach it |
|---|---|---|
| 1. Default | Recorder shows ⌥ Space. No red error. 초기화 and 저장 disabled. No yellow note. A yellow note appears only if a two-key shortcut is saved and Accessibility is missing | Open Settings before changing anything |
| 2. Hover | Recorder background is the hover color | Pointer over the recorder |
| 3. Focus | 3 pt accent ring | Tab to the recorder |
| 4. Recording | Accent border, `단축키를 누르세요`, blinking caret. 초기화 and 저장 stay disabled | Click the recorder |
| 5. Changed | Example in the mockup is ⌃⌥Space. Status `저장하지 않은 변경 사항`. 저장 and 초기화 enabled | Record a shortcut that is not the saved one and not a known system shortcut |
| 6. System conflict | Red border. `⌘Space는 Spotlight 검색에 쓰이고 있어요. 다른 조합을 눌러 주세요.` 저장 disabled | Record ⌘Space, or ⌥⌘Space (Finder Spotlight), or ⌘S (Save) |
| 7. Other app | Red border. `⌃⌥Space는 다른 앱이 이미 쓰고 있어요…` 저장 disabled | Save a one-key shortcut and have `RegisterEventHotKey` return -9878. Two-key chords cannot detect this |
| 8. Missing modifier | Recorder shows the bare key, for example V. Red message about ⌘, ⌥, ⌃. 저장 disabled, 초기화 enabled | While recording, press a letter with no ⌘, ⌥, or ⌃ |
| 9. Restore default | Recorder returns to ⌥Space. Status `기본값으로 되돌렸어요. 저장하면 적용돼요` | From a saved non-default shortcut, click `초기화`, then 저장 to apply |
| 10. Unsaved sheet | `변경한 단축키를 저장할까요?` / `저장하지 않으면 바꾼 내용이 사라져요.` Buttons `계속 편집`, `저장 안 함`, `저장` | With a dirty draft, press Esc, click 취소, or close the window |
| 11. Cleared | Recorder says `없음`. Info: `단축키 없이 두면 메뉴 막대 아이콘으로만 열 수 있어요` | While recording, press Delete. Save |

A system-shortcut match is a blocking error, not a yellow warning. The old yellow Finder warning does not appear for ⌥Space.

`일반` does not describe the product. Login and permission rows update immediately. Shortcut edits still need `저장`. Under the permission card, `권한 안내 다시 보기` opens the first-run guide again.

## Menu bar

- `sirchr 열기 (⌥Space)` or `sirchr 열기` when cleared
- `설정…` (⌘,)
- `권한 안내…` reopens the first-run permission guide
- `기록 비우기…` asks `기록을 비울까요?`. Confirming removes unpinned history and their image files. Pinned items stay. The item is disabled when every row is pinned or the history is empty.
- `손쉬운 사용 허용…` when the saved shortcut needs a tap and Accessibility is off
- `sirchr 종료`

## Where behavior lives

- Clipboard cap, order, dedupe, pin, clear, disk format: `Sources/SirchrCore/ClipboardHistoryStore.swift`
- Do-not-record pasteboard markers: `Sources/SirchrCore/PasteboardPrivacy.swift`
- Search grouping and the image note: `Sources/SirchrCore/SearchEngine.swift`
- Footer hints: `Sources/SirchrCore/Presentation.swift`
- Shortcut validation and the system list: `Sources/SirchrCore/KeyShortcut.swift`, `SystemShortcutCatalog.swift`
- Settings state machine: `Sources/SirchrCore/ShortcutDraft.swift`
- Windows, keys, paste: `App/AppRuntime.swift`
- First-run permission guide: `Sources/SirchrCore/PermissionOnboarding.swift`, `App/PermissionOnboardingView.swift`, `App/PermissionOnboardingWindow.swift`
- Global shortcut install: `App/HotkeyCenter.swift`
- In-app updates: `Sources/SirchrCore/AppUpdate.swift`, `Sources/SirchrCore/AppVersion.swift`, `App/AppUpdater.swift`
