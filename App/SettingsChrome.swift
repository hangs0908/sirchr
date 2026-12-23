import SirchrCore
import SwiftUI

enum SettingsMetrics {
    static let width: CGFloat = 560
    static let pageInset: CGFloat = 20
    static let sectionSpacing: CGFloat = 18
    static let cardRadius: CGFloat = 12
    static let permissionDividerInset: CGFloat = 54
}

struct SettingsCard<Content: View>: View {
    var palette: Palette
    private let content: Content

    init(palette: Palette, @ViewBuilder content: () -> Content) {
        self.palette = palette
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtle)
        .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .stroke(palette.separator, lineWidth: 1)
        )
    }
}

struct SettingsSectionHeader: View {
    var title: String
    var palette: Palette

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(palette.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SettingsSymbolBadge: View {
    var systemName: String
    var fill: Color

    var body: some View {
        ZStack {
            Circle().fill(fill)
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

struct SettingsTabBar: View {
    @ObservedObject var model: AppModel
    var palette: Palette

    var body: some View {
        HStack(spacing: 2) {
            segment(.general, "일반")
            segment(.shortcuts, "단축키")
        }
        .padding(3)
        .background(palette.subtle)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(palette.separator, lineWidth: 1))
        .padding(.top, 18)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity)
    }

    private func segment(_ tab: AppModel.SettingsTab, _ title: String) -> some View {
        let selected = model.settingsTab == tab
        return Button {
            model.settingsTab = tab
        } label: {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(palette.text)
                .padding(.horizontal, 18)
                .frame(minWidth: 96, minHeight: 28)
                .background(selected ? palette.window : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SettingsGeneralPane: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var model: AppModel

    private var palette: Palette { .resolve(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionSpacing) {
            section(title: "일반") {
                launchCard
            }
            section(title: "권한") {
                permissionCard
                Button("권한 안내 다시 보기") {
                    model.onOpenPermissionOnboarding()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(palette.accent)
                .padding(.leading, 4)
            }
            section(title: "업데이트") {
                SettingsUpdateCard(model: model, palette: palette)
            }
        }
        .padding(.horizontal, SettingsMetrics.pageInset)
        .padding(.top, 16)
        .padding(.bottom, SettingsMetrics.pageInset)
    }

    private func section<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader(title: title, palette: palette)
            content()
        }
    }

    private var launchCard: some View {
        SettingsCard(palette: palette) {
            VStack(spacing: 0) {
                launchRow
                if showsApproval {
                    approvalNote
                } else if let message = launchErrorMessage {
                    Divider()
                    failureNote(message)
                }
            }
        }
    }

    private var launchRow: some View {
        Toggle(isOn: launchEnabled) {
            HStack(alignment: .center, spacing: 12) {
                SettingsSymbolBadge(systemName: "power", fill: Color(hex: 0x0C7C66))
                VStack(alignment: .leading, spacing: 2) {
                    Text("로그인 시 자동 실행")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.text)
                    Text("Mac에 로그인하면 sirchr를 함께 켭니다")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
            }
        }
        .toggleStyle(.switch)
        .tint(palette.accent)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var launchEnabled: Binding<Bool> {
        Binding(
            get: { model.launchAtLoginState.isOn },
            set: { model.onToggleLaunchAtLogin($0) }
        )
    }

    private var showsApproval: Bool {
        if case .requiresApproval = model.launchAtLoginState { return true }
        return false
    }

    private var launchErrorMessage: String? {
        if let message = model.launchAtLoginError, !message.isEmpty {
            return message
        }
        if case .unavailable(let message) = model.launchAtLoginState, !message.isEmpty {
            return message
        }
        return nil
    }

    private var approvalNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                Text("시스템 설정 > 로그인 항목에서 sirchr를 허용해 주세요.")
                    .font(.system(size: 11))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(palette.warningText)
            Button("로그인 항목 열기") {
                model.onOpenLoginItemsSettings()
            }
            .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.warningBackground)
        .accessibilityElement(children: .contain)
    }

    private func failureNote(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 11))
            Text(message)
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.danger)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var permissionCard: some View {
        SettingsCard(palette: palette) {
            VStack(spacing: 0) {
                ForEach(Array(model.permissions.enumerated()), id: \.element.id) { entry in
                    if entry.offset > 0 {
                        Divider().padding(.leading, SettingsMetrics.permissionDividerInset)
                    }
                    permissionRow(entry.element)
                }
            }
        }
    }

    private func permissionRow(_ item: PermissionItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsSymbolBadge(systemName: symbol(for: item.kind), fill: iconFill(for: item.kind))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.text)
                    if item.isOptional {
                        optionalBadge
                    }
                }
                Text(item.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            permissionStatus(item)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var optionalBadge: some View {
        Text("선택")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(palette.hover))
            .accessibilityLabel("선택")
    }

    @ViewBuilder
    private func permissionStatus(_ item: PermissionItem) -> some View {
        switch item.state {
        case .granted:
            Button {
                model.onRequestPermission(item.kind)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("허용됨")
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.positive)
                .frame(minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.title), 허용됨")
            .help("시스템 설정에서 보기")
        case .denied:
            Button(deniedTitle(for: item.kind)) {
                model.onRequestPermission(item.kind)
            }
            .buttonStyle(SirchrPlainButton(primary: item.kind == .accessibility, palette: palette))
            .accessibilityLabel(deniedAccessibilityLabel(for: item.kind))
        }
    }

    private func symbol(for kind: PermissionKind) -> String {
        switch kind {
        case .accessibility:
            return "accessibility"
        case .pasteboard:
            return "doc.on.clipboard"
        }
    }

    private func iconFill(for kind: PermissionKind) -> Color {
        switch kind {
        case .accessibility:
            return Color(hex: 0x0066CC)
        case .pasteboard:
            return Color(hex: 0x5856D6)
        }
    }

    private func deniedTitle(for kind: PermissionKind) -> String {
        switch kind {
        case .accessibility:
            return "허용하기"
        case .pasteboard:
            return "설정 열기"
        }
    }

    private func deniedAccessibilityLabel(for kind: PermissionKind) -> String {
        switch kind {
        case .accessibility:
            return "손쉬운 사용 허용하기"
        case .pasteboard:
            return "클립보드 접근 설정 열기"
        }
    }
}
