import AppKit
import SirchrCore
import SwiftUI

struct SearchRootView: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var model: AppModel
    @FocusState private var queryFocused: Bool
    @State private var hoveredID: String?

    private var palette: Palette { .resolve(scheme) }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            hairline
            content
            hairline
            footer
        }
        .frame(width: 780, height: 500)
        .background(palette.window)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(pastePermission)
        .overlay(copyFailed)
        .onAppear { queryFocused = true }
        .onChange(of: model.focusGeneration) { _ in
            queryFocused = true
        }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.secondary)
                .frame(width: 22, height: 22)
            TextField("", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .foregroundStyle(palette.text)
                .tint(palette.accent)
                .focused($queryFocused)
                .accessibilityLabel("앱·설정 검색 또는 클립보드 검색")
                .overlay(alignment: .leading) {
                    if model.query.isEmpty {
                        Text("앱·설정 검색 또는 클립보드 검색")
                            .font(.system(size: 22))
                            .foregroundStyle(palette.secondary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            scopeControl
        }
        .padding(.horizontal, 16)
        .frame(height: 60)
    }

    private var scopeControl: some View {
        HStack(spacing: 0) {
            scopeSegment(.all, "전체", "⌘1")
            scopeDivider
            scopeSegment(.clipboard, "클립보드", "⌘2")
            scopeDivider
            scopeSegment(.appsAndSettings, "앱·설정", "⌘3")
        }
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(palette.border, lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(palette.accent, lineWidth: model.focusTarget == .scope ? 3 : 0)
                .padding(-4)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("검색 범위")
    }

    private var scopeDivider: some View {
        Rectangle().fill(palette.separator).frame(width: 1, height: 26)
    }

    private func scopeSegment(_ scope: SearchScope, _ title: String, _ keys: String) -> some View {
        let selected = model.scope == scope
        return Button {
            model.scope = scope
        } label: {
            HStack(spacing: 4) {
                Text(title)
                Text(keys)
            }
            .font(.system(size: 11))
            .foregroundStyle(selected ? palette.onSelection : palette.text)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(selected ? palette.selection : Color.clear)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        if model.pastePermissionVisible || model.copyFailedVisible {
            Color.clear
        } else if let state = emptyState {
            stateView(state)
        } else {
            HStack(spacing: 0) {
                resultList
                Rectangle().fill(palette.separator).frame(width: 1)
                preview
            }
        }
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(model.result.sections) { section in
                        sectionHeader(section)
                        ForEach(ClipboardRowNumbers.numbered(section.hits)) { item in
                            row(item.hit, number: item.number)
                        }
                    }
                    if model.result.showsImageNote && !model.result.isEmpty {
                        Text(SearchEngine.imageNote)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.subtle)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    }
                }
                .padding(6)
            }
            .onChange(of: model.selection) { _ in
                if let id = model.selectedHit?.id {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
        .frame(width: 340)
        .accessibilityLabel("검색 결과")
    }

    private func sectionHeader(_ section: SearchSection) -> some View {
        HStack {
            Text(sectionTitle(section.kind))
            Spacer()
            Text(sectionCount(section))
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(palette.secondary)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private func sectionTitle(_ kind: SectionKind) -> String {
        switch kind {
        case .apps: return "앱"
        case .settings: return "시스템 설정"
        case .clipboard:
            return model.trimmedQuery.isEmpty ? "최근 클립보드" : "클립보드 · 글 내용 일치"
        }
    }

    private func sectionCount(_ section: SearchSection) -> String {
        if section.kind == .clipboard && model.trimmedQuery.isEmpty {
            return "\(section.hits.count)개 · 글과 이미지"
        }
        return "\(section.hits.count)"
    }

    private func row(_ hit: SearchHit, number: Int) -> some View {
        let selected = model.selectedHit?.id == hit.id
        let hovered = hoveredID == hit.id && !selected
        let showIndex = model.trimmedQuery.isEmpty && number > 0
        return VStack(alignment: .leading, spacing: 1) {
            if showsPinDivider(before: hit) {
                hairline.padding(.horizontal, 8).padding(.vertical, 4).accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                if showIndex {
                    Text(verbatim: String(number))
                        .font(.system(size: 11))
                        .frame(width: 16, alignment: .trailing)
                        .foregroundStyle(selected ? palette.onSelection : palette.secondary)
                }
                rowIcon(hit, selected: selected)
                highlighted(hit.title, query: model.trimmedQuery, selected: selected)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if case .clipboard(let record) = hit, record.pinned {
                    ClipboardPinMark(selected: selected, onSelection: palette.onSelection, secondary: palette.secondary)
                }
                if case .clipboard(let record) = hit, record.kind == .image {
                    DiskImage(url: model.history.imageURL(for: record), label: "이미지 썸네일")
                        .frame(width: 28, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(palette.separator, lineWidth: 0.5)
                        )
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
            .background(rowBackground(selected: selected, hovered: hovered))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(selectionRing(selected: selected))
            .contentShape(Rectangle())
            .onHover { hoveredID = $0 ? hit.id : (hoveredID == hit.id ? nil : hoveredID) }
            .onTapGesture { activateSearchHit(hit, model: model) }
            .modifier(ClipboardPinMenu(hit: hit, model: model))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .id(hit.id)
        }
    }

    private func showsPinDivider(before hit: SearchHit) -> Bool {
        guard let index = model.result.hits.firstIndex(where: { $0.id == hit.id }), index > 0 else { return false }
        return ClipboardListOrder.showsDivider(before: hit, previous: model.result.hits[index - 1])
    }
    @ViewBuilder
    private func rowIcon(_ hit: SearchHit, selected: Bool) -> some View {
        switch hit {
        case .app(let app):
            FileIcon(path: app.path, size: 24)
        case .settings:
            gearTile(size: 24, corner: 6)
        case .clipboard(let record):
            Image(systemName: iconName(record))
                .font(.system(size: 13))
                .foregroundStyle(selected ? palette.onSelection : palette.secondary)
                .frame(width: 20, height: 20)
        }
    }

    private func iconName(_ record: ClipboardRecord) -> String {
        switch record.kind {
        case .image: return "photo"
        case .text: return ClipboardPresentation.isLink(record.text ?? "") ? "link" : "text.alignleft"
        }
    }

    private func rowBackground(selected: Bool, hovered: Bool) -> Color {
        if selected { return palette.selection }
        if hovered { return palette.hover }
        return .clear
    }

    private func selectionRing(selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .stroke(scheme == .dark ? Color.white : palette.accent, lineWidth: 2)
            .padding(-2)
            .opacity(selected && model.focusTarget == .query ? 1 : 0)
    }

    private var preview: some View {
        VStack(spacing: 0) {
            previewBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(16)
            if let hit = model.selectedHit {
                meta(hit)
            }
        }
        .background(palette.subtle)
    }

    @ViewBuilder
    private var previewBody: some View {
        if let hit = model.selectedHit {
            switch hit {
            case .clipboard(let record):
                clipboardPreview(record)
            case .app(let app):
                VStack(spacing: 10) {
                    FileIcon(path: app.path, size: 72)
                    Text(app.name).font(.system(size: 17, weight: .semibold))
                    Text(app.path)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .settings(let pane):
                VStack(spacing: 10) {
                    gearTile(size: 72, corner: 16)
                    Text(pane.name).font(.system(size: 17, weight: .semibold))
                    Text("시스템 설정")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func clipboardPreview(_ record: ClipboardRecord) -> some View {
        if record.kind == .image {
            DiskImage(url: model.history.imageURL(for: record), label: "이미지 미리보기")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                Text(previewAttributed(record.text ?? ""))
                    .font(previewFont(record.text ?? ""))
                    .foregroundStyle(palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }

    private func previewFont(_ text: String) -> Font {
        let mono = !text.contains("\n") && (ClipboardPresentation.isLink(text) || !text.contains(" "))
        return mono ? .system(size: 13, design: .monospaced) : .system(size: 13)
    }

    private func meta(_ hit: SearchHit) -> some View {
        HStack(spacing: 12) {
            switch hit {
            case .clipboard(let record):
                metaText(ClipboardPresentation.kindLabel(for: record), strong: true)
                if record.pinned { metaText("고정", strong: true) }
                if record.kind == .image {
                    if let width = record.width, let height = record.height {
                        metaText("\(width) × \(height)")
                    }
                    if let bytes = record.byteCount {
                        metaText("PNG · \(ByteCountFormat.fileSize(bytes))")
                    }
                } else if let text = record.text {
                    metaText("\(text.count)자")
                }
                if let source = ClipboardPresentation.sourceLine(record.sourceApp) {
                    metaText(source)
                }
                metaText(RelativeTime.korean(from: record.copiedAt, now: Date()))
            case .app:
                metaText("앱", strong: true)
                metaText("↵ 키로 실행")
            case .settings:
                metaText("시스템 설정", strong: true)
                metaText("↵ 키로 열기")
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.separator).frame(height: 1)
        }
    }

    private func metaText(_ text: String, strong: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: strong ? .semibold : .regular))
            .foregroundStyle(strong ? palette.text : palette.secondary)
    }

    private var footer: some View {
        let modelFooter = FooterBuilder.make(
            query: model.query,
            hit: model.selectedHit,
            resultEmpty: model.result.isEmpty
        )
        return HStack(spacing: 16) {
            if modelFooter.primary == .copy {
                hint("↵", "복사", prominent: true)
            }
            if modelFooter.primary == .open {
                hint("↵", "열기", prominent: true)
            }
            if modelFooter.showsPaste {
                hint("⌥ ↵", "붙여넣기")
            }
            if modelFooter.showsMove {
                hint("↑ ↓", "이동")
            }
            Spacer()
            if modelFooter.showsTypingHint {
                Text("입력하면 앱·설정과 클립보드 글을 함께 찾아요")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
            }
            if modelFooter.showsPin { hint("⌘ P", modelFooter.pinActive ? "고정 해제" : "고정") }
            if modelFooter.showsDelete {
                hint("⌘ ⌫", "삭제")
            }
            switch modelFooter.escape {
            case .close:
                hint("esc", "닫기")
            case .clearQuery:
                hint("esc", "입력 지우기")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
    }

    private func hint(_ keys: String, _ label: String, prominent: Bool = false) -> some View {
        HStack(spacing: 4) {
            ForEach(keys.split(separator: " ").map(String.init), id: \.self) { key in
                KeyCap(text: key, palette: palette, prominent: prominent)
            }
            Text(label)
                .font(.system(size: 11, weight: prominent ? .semibold : .regular))
                .foregroundStyle(prominent ? palette.text : palette.secondary)
        }
    }

    private var hairline: some View {
        Rectangle().fill(palette.separator).frame(height: 1)
    }

    private var emptyState: EmptyCopy? {
        if model.clipboardBlocked && model.trimmedQuery.isEmpty && model.scope != .appsAndSettings {
            return EmptyCopy(
                title: "클립보드를 읽을 수 없어요",
                detail: "시스템 설정에서 이 앱의 클립보드 접근을 허용해 주세요.",
                action: "시스템 설정 열기"
            )
        }
        if model.trimmedQuery.isEmpty && model.scope == .appsAndSettings {
            return EmptyCopy(
                title: "앱이나 설정을 찾아보세요",
                detail: "이름을 입력하면 앱과 시스템 설정을 찾아요.",
                action: nil
            )
        }
        if !model.trimmedQuery.isEmpty && model.result.isEmpty {
            let detail = model.result.showsImageNote
                ? "앱, 시스템 설정, 클립보드 글에서 찾지 못했어요. 이미지는 내용으로 검색되지 않으니, esc로 검색어를 지우고 최근 클립보드 목록에서 미리보기로 찾아보세요."
                : "앱과 시스템 설정에서 찾지 못했어요."
            return EmptyCopy(title: "‘\(model.trimmedQuery)’에 대한 결과가 없어요", detail: detail, action: nil)
        }
        if model.trimmedQuery.isEmpty && model.result.isEmpty {
            return EmptyCopy(
                title: "아직 복사한 항목이 없어요",
                detail: "텍스트나 이미지를 복사하면 여기에 최근 50개까지 쌓여요. 앱이나 시스템 설정을 찾으려면 이름을 입력하세요.",
                action: nil
            )
        }
        return nil
    }

    private func stateView(_ state: EmptyCopy) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(palette.secondary)
            Text(state.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.text)
            Text(state.detail)
                .font(.system(size: 12))
                .foregroundStyle(palette.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            if state.action != nil {
                Button(state.action ?? "") {
                    model.onOpenPasteboardSettings()
                }
                .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    @ViewBuilder
    private var copyFailed: some View {
        if model.copyFailedVisible {
            noticeCard(
                title: "복사하지 못했어요",
                detail: "이미지 데이터를 읽을 수 없어서 클립보드에 넣지 못했어요."
            ) {
                Button("확인") { model.onDismissCopyFailed() }
                    .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
            }
        }
    }

    @ViewBuilder
    private var pastePermission: some View {
        if model.pastePermissionVisible {
            noticeCard(
                title: "붙여넣기에는 손쉬운 사용 권한이 필요해요",
                detail: "지금은 복사만 했어요. 손쉬운 사용을 허용하면 다음부터 이전 앱에 바로 붙여넣어요."
            ) {
                Button("확인") { model.onDismissPastePermission(false) }
                    .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                Button("시스템 설정 열기") { model.onDismissPastePermission(true) }
                    .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
            }
        }
    }

    private func noticeCard<Actions: View>(
        title: String,
        detail: String,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        ZStack {
            Color.black.opacity(0.12)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(palette.secondary)
                HStack { Spacer(); actions() }
            }
            .padding(20).frame(width: 360).background(palette.window)
            .clipShape(RoundedRectangle(cornerRadius: 10)).shadow(radius: 16)
        }
    }

    private func gearTile(size: CGFloat, corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner)
            .fill(Color(hex: 0x5E5CE6))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "gearshape.fill")
                    .font(.system(size: size * 0.46))
                    .foregroundStyle(.white)
            )
    }

    private func highlighted(_ text: String, query: String, selected: Bool) -> Text {
        let color = selected ? palette.onSelection : palette.text
        let ranges = TextMatch.ranges(in: text, query: query)
        guard !ranges.isEmpty else {
            return Text(text).foregroundColor(color)
        }
        var pieces: [Text] = []
        var cursor = text.startIndex
        for range in ranges {
            if cursor < range.lowerBound {
                pieces.append(Text(String(text[cursor..<range.lowerBound])))
            }
            pieces.append(Text(String(text[range])).bold().underline())
            cursor = range.upperBound
        }
        if cursor < text.endIndex {
            pieces.append(Text(String(text[cursor..<text.endIndex])))
        }
        let combined = pieces.reduce(Text("")) { partial, piece in
            partial + piece
        }
        return combined.foregroundColor(color)
    }

    private func previewAttributed(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        for range in TextMatch.ranges(in: text, query: model.trimmedQuery) {
            guard
                let lower = AttributedString.Index(range.lowerBound, within: attributed),
                let upper = AttributedString.Index(range.upperBound, within: attributed)
            else { continue }
            attributed[lower..<upper].inlinePresentationIntent = .stronglyEmphasized
            attributed[lower..<upper].underlineStyle = .single
            attributed[lower..<upper].backgroundColor = palette.warningBackground
            attributed[lower..<upper].foregroundColor = palette.text
        }
        return attributed
    }
}
private struct EmptyCopy {
    var title: String
    var detail: String
    var action: String?
}

private struct DiskImage: NSViewRepresentable {
    var url: URL?
    var label: String

    func makeNSView(context: Context) -> FittedImageView {
        let view = FittedImageView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        configure(view)
        return view
    }

    func updateNSView(_ view: FittedImageView, context: Context) {
        configure(view)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: FittedImageView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        guard width.isFinite, height.isFinite else { return nil }
        return CGSize(width: width, height: height)
    }

    private func configure(_ view: FittedImageView) {
        view.setAccessibilityLabel(label)
        view.image = url.flatMap(DiskImageCache.image(at:))
    }
}

private enum DiskImageCache {
    private static let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 60
        return cache
    }()

    static func image(at url: URL) -> NSImage? {
        let key = url.path as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let loaded = make(url) else { return nil }
        images.setObject(loaded, forKey: key)
        return loaded
    }

    // Clipboard files are named .bin, so NSImage(contentsOf:) does not treat them as PNG.
    private static func make(_ url: URL) -> NSImage? {
        guard let stored = StoredImageFile.read(at: url) else { return nil }
        if let rep = NSBitmapImageRep(data: stored.data) {
            let width = rep.pixelsWide > 0 ? rep.pixelsWide : stored.width
            let height = rep.pixelsHigh > 0 ? rep.pixelsHigh : stored.height
            guard width > 0, height > 0 else { return nil }
            let image = NSImage(size: NSSize(width: width, height: height))
            image.addRepresentation(rep)
            image.isTemplate = false
            return image
        }
        guard let image = NSImage(data: stored.data) else { return nil }
        if image.size.width <= 0 || image.size.height <= 0 {
            image.size = NSSize(width: stored.width, height: stored.height)
        }
        image.isTemplate = false
        return image.size.width > 0 && image.size.height > 0 ? image : nil
    }
}

private final class FittedImageView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let fitted = Self.fittedRect(imageSize: image.size, in: bounds)
        image.draw(
            in: fitted,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: nil
        )
    }

    private static func fittedRect(imageSize: NSSize, in bounds: NSRect) -> NSRect {
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        return NSRect(origin: origin, size: size)
    }
}

private struct FileIcon: View {
    var path: String
    var size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .id(path)
    }
}
