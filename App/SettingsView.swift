import SirchrCore
import SwiftUI

struct SettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var model: AppModel
    var onContentHeight: (CGFloat) -> Void = { _ in }
    @FocusState private var recorderFocused: Bool
    @State private var recorderHovered = false

    private var palette: Palette { .resolve(scheme) }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Group {
                if model.settingsTab == .general {
                    general
                } else {
                    shortcuts
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            actionBar
        }
        .frame(width: 560, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.window)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: SettingsContentHeightKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(SettingsContentHeightKey.self) { height in
            onContentHeight(height)
        }
        .overlay {
            if model.shortcutDraft.isConfirmingClose {
                unsavedSheet
            }
        }
        .onChange(of: recorderFocused) { value in
            model.recorderFocused = value
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton(.general, "일반", "gearshape")
            tabButton(.shortcuts, "단축키", "keyboard")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.separator).frame(height: 1)
        }
    }

    private func tabButton(_ tab: AppModel.SettingsTab, _ title: String, _ symbol: String) -> some View {
        SettingsTabButton(
            title: title,
            symbol: symbol,
            selected: model.settingsTab == tab,
            palette: palette
        ) {
            model.settingsTab = tab
        }
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("sirchr")
                .font(.system(size: 15, weight: .semibold))
            Text("메뉴 막대에서 앱·시스템 설정 검색과 최근 클립보드 50개를 한 창에서 씁니다.")
                .font(.system(size: 13))
            Text("기록은 이 Mac에 저장되고, 가장 최근 50개만 남습니다. 이미지는 검색어로는 찾지 않고, 검색창을 비운 목록에서 미리보기로 찾습니다.")
                .font(.system(size: 13))
                .foregroundStyle(palette.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("창 열기")
                            .font(.system(size: 13))
                        Text("앱·설정 검색과 클립보드 기록을 함께 쓰는 창을 열어요")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondary)
                    }
                    Spacer(minLength: 12)
                    recorder
                }
                .padding(12)
                if showsShortcutNote {
                    noteView
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
            .background(palette.subtle)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack {
                Text("기본값: \(KeyShortcut.defaultOpen.inlineName)")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                Spacer()
                Button("기본값으로 되돌리기") {
                    model.updateDraft { $0.restoreDefault() }
                }
                .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                .disabled(!model.shortcutDraft.canRestoreDefault)
                .opacity(model.shortcutDraft.canRestoreDefault ? 1 : 0.4)
            }
        }
        .padding(24)
    }

    private var recorder: some View {
        HStack(spacing: 6) {
            Button {
                model.onBeginRecording()
            } label: {
                HStack(spacing: 4) {
                    recorderLabel
                    if model.shortcutDraft.isRecording {
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 1, height: 14)
                    }
                }
                .padding(.horizontal, 8)
                .frame(minWidth: 132, minHeight: 28)
            }
            .buttonStyle(.plain)
            .background(recorderBackground)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(recorderBorder, lineWidth: recorderHasError ? 2 : 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(palette.accent, lineWidth: recorderFocused ? 3 : 0)
                    .padding(-2)
            )
            .focused($recorderFocused)
            .onHover { recorderHovered = $0 }
            .accessibilityLabel("창 열기 단축키")
            if showClear {
                Button {
                    model.updateDraft { $0.clear() }
                } label: {
                    Text("×")
                        .font(.system(size: 14))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.secondary)
                .accessibilityLabel("단축키 지우기")
            }
        }
    }

    @ViewBuilder
    private var recorderLabel: some View {
        switch model.shortcutDraft.phase {
        case .recording:
            Text("단축키를 누르세요")
                .font(.system(size: 13))
                .foregroundStyle(palette.secondary)
        case .empty:
            Text("없음")
                .font(.system(size: 13))
                .foregroundStyle(palette.secondary)
        case .invalid(let label):
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(palette.text)
        case .value(let shortcut):
            HStack(spacing: 3) {
                ForEach(Array(shortcut.symbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.text)
                }
            }
        }
    }

    private var recorderBackground: Color {
        if model.shortcutDraft.isRecording { return palette.recording }
        if recorderHovered { return palette.hover }
        return palette.window
    }

    private var recorderHasError: Bool {
        model.shortcutDraft.issue != nil || model.shortcutDraft.phase.isInvalid
    }

    private var recorderBorder: Color {
        if recorderHasError { return palette.danger }
        if model.shortcutDraft.isRecording { return palette.accent }
        return palette.border
    }

    private var showClear: Bool {
        if model.shortcutDraft.isRecording { return false }
        switch model.shortcutDraft.phase {
        case .empty, .recording:
            return false
        case .invalid, .value:
            return true
        }
    }

    private var showsShortcutNote: Bool {
        model.shortcutDraft.inlineNote != nil || model.accessibilityWarning != nil
    }

    @ViewBuilder
    private var noteView: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let note = model.shortcutDraft.inlineNote {
                switch note {
                case .error(let text):
                    noteLine(text, color: palette.danger, systemImage: "exclamationmark.circle.fill")
                case .warning(let text):
                    noteLine(text, color: palette.warningText, systemImage: "exclamationmark.triangle.fill")
                case .info(let text):
                    Text(text)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondary)
                }
            }
            if let warning = model.accessibilityWarning {
                noteLine(warning, color: palette.warningText, systemImage: "exclamationmark.triangle.fill")
                Button("손쉬운 사용 허용") {
                    model.onPromptAccessibility()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(palette.accent)
            }
        }
    }

    private func noteLine(_ text: String, color: Color, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
            Text(text)
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    private var actionBar: some View {
        HStack {
            if let status = model.shortcutDraft.statusText {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
            }
            Spacer()
            Button("취소") { model.onCancelSettings() }
                .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
            Button("저장") { model.onSaveSettings() }
                .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
                .disabled(!model.shortcutDraft.canSave)
                .opacity(model.shortcutDraft.canSave ? 1 : 0.4)
        }
        .padding(16)
        .background(palette.window)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.separator).frame(height: 1)
        }
    }

    private var unsavedSheet: some View {
        ZStack {
            Color.black.opacity(0.28)
            VStack(alignment: .leading, spacing: 8) {
                Text("변경한 단축키를 저장할까요?")
                    .font(.system(size: 13, weight: .semibold))
                Text("저장하지 않으면 바꾼 내용이 사라져요.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                HStack {
                    Spacer()
                    Button("계속 편집") {
                        model.updateDraft { $0.continueEditing() }
                    }
                    .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                    Button("저장 안 함") {
                        model.onDiscardSettings()
                    }
                    .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                    Button("저장") {
                        model.onSaveSettings()
                    }
                    .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
                    .disabled(!model.shortcutDraft.canSave)
                    .opacity(model.shortcutDraft.canSave ? 1 : 0.4)
                }
            }
            .padding(20)
            .frame(width: 360)
            .background(palette.window)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(radius: 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("변경 사항 확인")
    }
}

private extension RecorderPhase {
    var isInvalid: Bool {
        if case .invalid = self { return true }
        return false
    }
}

private struct SettingsTabButton: View {
    var title: String
    var symbol: String
    var selected: Bool
    var palette: Palette
    var action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(selected ? palette.accent : palette.secondary)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(minWidth: 64, minHeight: 44)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var fill: Color {
        if selected { return palette.hover }
        if hovered { return palette.subtle }
        return .clear
    }
}

private struct SettingsContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
