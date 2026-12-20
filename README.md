# sirchr

macOS menu-bar app. One global shortcut opens one window. The window searches apps and System Settings panes, and it keeps the last 50 clipboard items (text and images). The interface is Korean. The default shortcut is Option+Space (⌥Space), and it can be changed in Settings.

The approved layout and copy are in [DESIGN.md](DESIGN.md), [design/unified-mockup.html](design/unified-mockup.html), and [design/settings-mockup.html](design/settings-mockup.html). How each screen is reached is in [.cursor/skills/sirchr-feature-map/SKILL.md](.cursor/skills/sirchr-feature-map/SKILL.md). What was checked about permissions and shortcuts, and what was not run on a Mac, is in [docs/platform-findings.md](docs/platform-findings.md).

## Build on a Mac

Requires macOS 13 or later.

```sh
swift test
swift build -c release
bash Scripts/make-app.sh
swiftlint --strict
```

`Scripts/make-app.sh` writes `dist/sirchr.app`, copies `App/Info.plist` (`com.sirchr.app`, menu-bar agent), and signs it. If the keychain has the code-signing identity `Neat Local Development`, the script signs with that identity so the designated requirement stays `identifier "com.sirchr.app"` plus the leaf certificate. Rebuilding with the same certificate then keeps the Accessibility grant. `SIRCHR_CODESIGN_IDENTITY` overrides the identity name or SHA-1, and `SIRCHR_CODESIGN_KEYCHAIN` selects a keychain. If the identity is missing, the script ad-hoc signs so CI and machines without the certificate still package the app. Ad-hoc designated requirements are the cdhash, which changes when the bundle changes, so Accessibility does not carry over. Switching an installed ad-hoc build to the certificate requires granting Accessibility once more. The script also copies `AppIcon/AppIcon.icns` to `Contents/Resources` (`CFBundleIconFile` is `AppIcon`), plus `App/MenuBarIcon.png` (50×50, shown at 25 pt) and `App/MenuBarIcon18.png` (25×25) for the menu bar. The Finder artwork is `AppIcon/icon_1024x1024.png` (1024×1024, transparent outside the rounded square). That PNG is stored unchanged as the 1024 image in the icns file, and the smaller icns sizes are downscales of it. The menu-bar image is a separate white window outline with a caret and no background. It is a template image, so the menu bar tints it. GitHub Actions on `macos-latest` runs the tests, the release build, SwiftLint, and that script.

The default shortcut is one key, so Carbon `RegisterEventHotKey` installs it without Accessibility (손쉬운 사용). A two-key shortcut saved in Settings, such as Command+S+Space, still needs Accessibility before that chord works. The menu-bar icon opens the window without that permission. Pasting into the previously focused app also needs Accessibility; without it, Return still copies the item back. Clipboard history is stored in `~/Library/Application Support/sirchr`, newest first. Unpinned items are capped at 50; pinned items stay when older unpinned items are dropped, and they stay after relaunch. Copies marked concealed, transient, or auto-generated are not recorded. The system pasteboard is left unchanged, so ⌘C and ⌘V still work.

If the saved shortcut is two keys and sirchr is trusted, the first key is held for up to 0.18 seconds. For Command+S+Space, if Space arrives in that window, both keys are swallowed and the window toggles, so the chord does not also Save. If it does not arrive, the keys are replayed, which delays Command-S and Command-Space by up to 0.18 seconds.

## What this Linux checkout could run

`Package.swift` compiles `SirchrCore` and the tests on Linux. The menu-bar target is inside `#if os(macOS)` because it imports AppKit and SwiftUI. On the machine where this was written (`Linux 6.12.115+ x86_64`, Swift 6.2.3):

- `swift test` passed: 28 tests, 0 failures (`ChordTrackerTests` 7, `ClipboardHistoryTests` 8, `SearchEngineTests` 9, `ShortcutTests` 4).
- `swift build -c release` completed and built `SirchrCore` only. It did not produce a `sirchr` executable.
- SwiftLint 0.58.2 `--strict` reported 0 violations in 21 files.
- `swiftc -typecheck App/SirchrApp.swift` failed with `no such module 'SwiftUI'`. Typechecking the AppKit files fails with `no such module 'AppKit'`. There is no MacOSX SDK here, so the app was not built, signed, or launched.

## Layout

- `App/` — menu-bar app, search window, settings recorder, hotkey, pasteboard
- `AppIcon/` — bundle icon. `icon_1024x1024.png` is the source artwork, `AppIcon.icns` is what Finder shows
- `Sources/SirchrCore/` — clipboard store, search, shortcut rules (the tested part)
- `Tests/SirchrCoreTests/` — history cap, order, dedupe, persistence, and search grouping
