import AppKit
import SirchrCore

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    static let shortcutDefaultsKey = "openShortcut"

    @Published var query = "" {
        didSet {
            if query != oldValue { selection = 0 }
        }
    }
    @Published var scope: SearchScope = .all {
        didSet {
            if scope != oldValue { selection = 0 }
        }
    }
    @Published var selection = 0
    @Published var focusTarget: FocusTarget = .query
    @Published var focusGeneration = 0
    @Published var records: [ClipboardRecord] = []
    @Published var apps: [AppEntry] = []
    @Published var clipboardBlocked = false
    @Published var shortcutDraft: ShortcutDraft
    @Published var accessibilityTrusted = false
    @Published var settingsTab: SettingsTab = .general
    @Published var pastePermissionVisible = false
    @Published var copyFailedVisible = false
    @Published var permissions: [PermissionItem] = permissionItems(
        accessibility: .denied,
        pasteboard: .denied
    )
    @Published var launchAtLoginState: LaunchAtLoginState = .disabled
    @Published var launchAtLoginError: String?
    @Published var permissionOnboarding = PermissionOnboardingDraft()
    @Published var updatePhase: AppUpdatePhase = .idle
    let currentVersionText: String

    let history: ClipboardHistoryStore
    let historyDirectoryExistedAtLaunch: Bool
    let settingsPanes = SettingsCatalog.panes
    var previousApp: NSRunningApplication?
    @Published var recorderFocused = false
    var onSaveSettings: () -> Void = {}
    var onCancelSettings: () -> Void = {}
    var onPromptAccessibility: () -> Void = {}
    var onOpenPasteboardSettings: () -> Void = {}
    var onToggleLaunchAtLogin: (Bool) -> Void = { _ in }
    var onOpenLoginItemsSettings: () -> Void = {}
    var onRequestPermission: (PermissionKind) -> Void = { _ in }
    var onDismissPastePermission: (Bool) -> Void = { _ in }
    var onDismissCopyFailed: () -> Void = {}
    var perform: (SearchHit, Bool) -> Void = { _, _ in }
    var deleteClipboard: (ClipboardRecord) -> Void = { _ in }
    var togglePin: (ClipboardRecord) -> Void = { _ in }
    var clearHistory: () -> Void = {}
    var onBeginRecording: () -> Void = {}
    var onDiscardSettings: () -> Void = {}
    var onPermissionOnboardingBack: () -> Void = {}
    var onPermissionOnboardingContinue: () -> Void = {}
    var onFinishPermissionOnboarding: () -> Void = {}
    var onOpenPermissionOnboarding: () -> Void = {}
    var onCheckForUpdates: () -> Void = {}

    enum FocusTarget {
        case query
        case scope
    }

    enum SettingsTab: String, CaseIterable {
        case general
        case shortcuts
    }

    private init() {
        historyDirectoryExistedAtLaunch = AppModel.clipboardDirectoryExists()
        let store = AppModel.openStore()
        history = store
        let saved = ShortcutDefaults.decode(UserDefaults.standard.data(forKey: Self.shortcutDefaultsKey))
        shortcutDraft = .loaded(saved: saved)
        records = store.records
        SourceAppIcons.shared.prefetch(store.records.map(\.sourceBundleID))
        currentVersionText = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "알 수 없음"
        store.onChange = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.records = self.history.records
                SourceAppIcons.shared.prefetch(self.records.map(\.sourceBundleID))
                let count = self.result.hits.count
                if self.selection >= count {
                    self.selection = max(0, count - 1)
                }
            }
        }
    }

    private var cachedResult: SearchResult?
    private var cachedQuery: String?
    private var cachedScope: SearchScope?
    private var cachedRecords: [ClipboardRecord]?
    private var cachedApps: [AppEntry]?

    var result: SearchResult {
        if let cachedResult,
           cachedQuery == query,
           cachedScope == scope,
           cachedRecords == records,
           cachedApps == apps {
            return cachedResult
        }
        let computed = SearchEngine.search(
            query: query,
            scope: scope,
            clipboard: records,
            apps: apps,
            settings: settingsPanes
        )
        cachedResult = computed
        cachedQuery = query
        cachedScope = scope
        cachedRecords = records
        cachedApps = apps
        return computed
    }

    var selectedHit: SearchHit? {
        let hits = result.hits
        guard !hits.isEmpty else { return nil }
        return hits[min(max(selection, 0), hits.count - 1)]
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var accessibilityWarning: String? {
        guard case .value(let shortcut) = shortcutDraft.phase else { return nil }
        guard shortcutDraft.issue == nil, shortcut.needsEventTap, !accessibilityTrusted else { return nil }
        return "\(shortcut.inlineName)는 키를 두 개 써요. 전역으로 동작하려면 손쉬운 사용 권한이 필요해요."
    }

    var savedShortcutNeedsTap: Bool {
        shortcutDraft.saved?.needsEventTap ?? false
    }

    func prepareForOpen() {
        query = ""
        scope = .all
        selection = 0
        focusTarget = .query
        focusGeneration += 1
        pastePermissionVisible = false
        copyFailedVisible = false
    }

    func moveSelection(by delta: Int) {
        selection = SearchNavigation.move(index: selection, by: delta, count: result.hits.count)
    }

    func persistShortcut(_ shortcut: KeyShortcut?) {
        UserDefaults.standard.set(ShortcutDefaults.encode(shortcut), forKey: Self.shortcutDefaultsKey)
    }

    func updateDraft(_ body: (inout ShortcutDraft) -> Void) {
        var draft = shortcutDraft
        body(&draft)
        shortcutDraft = draft
    }

    static func clipboardDirectoryURL() -> URL {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? manager.temporaryDirectory
        return base.appendingPathComponent("sirchr", isDirectory: true)
    }

    private static func clipboardDirectoryExists() -> Bool {
        FileManager.default.fileExists(atPath: clipboardDirectoryURL().path)
    }

    private static func openStore() -> ClipboardHistoryStore {
        let directory = clipboardDirectoryURL()
        let manager = FileManager.default
        if let store = try? ClipboardHistoryStore(directory: directory) {
            return store
        }
        let fallback = manager.temporaryDirectory.appendingPathComponent("sirchr-fallback", isDirectory: true)
        if let store = try? ClipboardHistoryStore(directory: fallback) {
            return store
        }
        fatalError("sirchr could not create a folder for clipboard history.")
    }
}
