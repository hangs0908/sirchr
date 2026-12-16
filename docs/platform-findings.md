# Platform findings

Checked while building sirchr. This machine is Linux (`uname` reported `Linux ... x86_64`), so none of the macOS behaviors below were executed here. The notes say what was read, and what that reading does not prove.

## Pasting needs Accessibility

sirchr copies by writing `NSPasteboard.general`. That part does not post a key. Pasting then activates the previously focused app and posts Command-V with `CGEvent` to `.cghidEventTap` (`PasteService.sendCommandV`).

Apple’s event-tap documentation says a tap created to modify the event stream needs the process to be trusted for accessibility, and an untrusted `CGEvent.tapCreate` returns null. The same trust check (`AXIsProcessTrusted`) is what sirchr uses before posting Command-V. Without that trust, the posted Command-V is not a reliable way to type into another app, so the window stays open and shows “붙여넣기에는 손쉬운 사용 권한이 필요해요” after the copy has already succeeded.

A single-key global shortcut uses Carbon `RegisterEventHotKey`, which does not need Accessibility. The default shortcut is Option+Space (⌥Space), one key, so it takes that path. A two-key chord such as Command+S+Space cannot be represented by Carbon. That chord is an active event tap (`CGEvent.tapCreate` with `.defaultTap`, which can swallow events). The tap needs Accessibility. If it is missing, the menu bar still opens the window, Settings still saves the shortcut, and a yellow note says the chord needs 손쉬운 사용.

This was not tried on a Mac. The conclusion is from Apple’s tap API and from the code path above.

## Reading clipboard history and permission prompts

sirchr does not read the pasteboard at launch. It stores `NSPasteboard.general.changeCount` and reads text or image data only after that count changes.

Apple’s documentation for `NSPasteboard.AccessBehavior.default` (macOS 15.4+) says the default for the general pasteboard is to ask on programmatic access, that an app which has never triggered an alert reports `.default` and is absent from the Settings pane, and that the first programmatic read moves it to `.ask`:

https://developer.apple.com/documentation/appkit/nspasteboard/accessbehavior-swift.enum/default

That API exists. Whether the alert is actually shown is a separate question, and the public record does not say it is on for everyone:

- Apple, quoted by Michael Tsai on 12 May 2025, described the feature as upcoming and gated for testing by the user default `EnablePasteboardPrivacyDeveloperPreview`. https://mjtsai.com/blog/2025/05/12/pasteboard-privacy-preview-in-macos-15-4/
- Felix Schwarz, 24 September 2025, on that same page: unless the default is turned on, the behavior seemed absent in macOS 26.
- Léo Natan, 21 September 2026, on that page: as of the macOS 27.2 beta 2 release notes, `EnablePasteboardPrivacyDeveloperPreview` is deprecated and no longer does anything. On 8 December 2026 he wrote that the implementation is still present and is gated by a feature flag that is not complete, so it is not enabled for everyone.

sirchr treats `.alwaysDeny` (macOS 15.4+) as “do not read”, and shows “클립보드를 읽을 수 없어요” plus a button that opens the pasteboard privacy URL. It does not try to pre-prompt. If the system later shows its own alert on a read, this build does not add a second one. That alert was not observed here.

## System Settings panes can be opened by URL

Since Ventura, System Settings accepts `x-apple.systempreferences:` URLs. sirchr opens them with `NSWorkspace.shared.open`. The catalog in `Sources/SirchrCore/SettingsCatalog.swift` is a fixed list, not a live scan of System Settings.

URLs checked against the macOS 26 Tahoe list in https://github.com/ssbozy/macos-settings-urls (branch `r26`, README read during this build) include:

- Displays: `x-apple.systempreferences:com.apple.Displays-Settings.extension`
- Bluetooth: `x-apple.systempreferences:com.apple.BluetoothSettings`
- Trackpad: `x-apple.systempreferences:com.apple.Trackpad-Settings.extension`
- Keyboard: `x-apple.systempreferences:com.apple.Keyboard-Settings.extension`
- Privacy & Security: `x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension`
- Accessibility privacy: `...?Privacy_Accessibility`
- Input Monitoring: `...?Privacy_ListenEvent`
- Full Disk Access: `...?Privacy_AllFiles`
- Camera: `...?Privacy_Camera`
- Printers & Scanners: `x-apple.systempreferences:com.apple.preference.printfax`

Two URLs in the catalog were not in that Tahoe list:

- Mouse uses `x-apple.systempreferences:com.apple.Mouse-Settings.extension`, the same shape as the Trackpad URL. The Tahoe list jumps from Keyboard to Trackpad and has no Mouse pane URL.
- Pasteboard privacy uses `...?Privacy_Pasteboard`. That anchor is from a comment on the Michael Tsai post above (Marek, 17 October 2025), not from Apple’s pane list. The parent Privacy & Security URL is in the Tahoe list. If the anchor is ignored, System Settings still opens that pane.

None of these URLs were opened on a Mac from this environment.

## Option+Space is not a documented system shortcut

The default open shortcut is Option–Space bar. It is one key, so `RegisterEventHotKey` can install it, and it does not need Accessibility. It is not in the list below. Command+S+Space is also absent from that list; it remains a valid two-key shortcut, and that shape still needs an event tap.

## Command+S+Space is not a documented system shortcut

Apple’s Mac keyboard shortcuts page, https://support.apple.com/en-us/102650 (the copy read for this build lists a 2026 update and macOS 27 items), includes:

- Command-S: Save the current document.
- Command–Space bar: Show or hide Spotlight.
- Option–Command–Space bar: Spotlight search from a Finder window.
- Shift–Command–Space bar: on macOS 27 with Siri AI, ask Siri about the active window.
- Control–Command–Space bar: Character Viewer.
- Control–Space bar and Control–Option–Space bar: previous or next input source, only if more than one input source is enabled.

Command-S together with Space is not on that page. sirchr’s catalog treats an exact match (same modifiers and the same set of keys) as a blocking error. Command+S+Space does not match Command-S or Command-Space, because those are one key. Option-Command-Space does match “Finder 창에서 Spotlight 검색”, so recording it disables Save. Control-Option-Space is not a hard error: Apple lists it only when multiple input sources are in use, and the settings mockup uses it as the valid “changed” example.

`RegisterEventHotKey` does not tell you that a shortcut is reserved by the system. Option-Command-Space can still be registered. The system list is therefore maintained by hand in `SystemShortcutCatalog`.

While sirchr is running and trusted, a two-key shortcut makes the chord tracker hold the first matching key for 0.18 seconds. The default Option+Space does not use that hold. If the rest of the chord arrives, both keys are swallowed and the window toggles, so Command-S does not also Save. If it does not arrive, the held events are replayed, which delays Command-S (Save) and Command-Space (Spotlight) by up to that 0.18 seconds. There is no API that lists other apps’ hotkeys. A one-key shortcut that another app already registered comes back as Carbon `eventHotKeyExistsErr` (-9878). A two-key chord cannot be checked that way.

## What was run

`swift test` (28 tests, 0 failures), `swift build -c release`, and SwiftLint 0.58.2 `--strict` (0 violations) were run on this Linux machine for `SirchrCore` only. The release build did not produce a `sirchr` executable. `swiftc -typecheck App/SirchrApp.swift` failed with `no such module 'SwiftUI'`, and the AppKit sources fail with `no such module 'AppKit'`. The `App/` target is behind `#if os(macOS)` in `Package.swift`. It was not compiled, signed, or launched.
