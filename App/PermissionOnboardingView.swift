import SirchrCore
import SwiftUI

enum PermissionOnboardingMetrics {
    static let width: CGFloat = 560
}

struct PermissionOnboardingView: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var model: AppModel
    var onContentHeight: (CGFloat) -> Void = { _ in }

    private var palette: Palette { .resolve(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let kind = model.permissionOnboarding.currentKind {
                stepCard(kind)
                    .padding(.horizontal, SettingsMetrics.pageInset)
                    .padding(.top, 16)
            }
            footer
        }
        .frame(width: PermissionOnboardingMetrics.width, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.window)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: PermissionOnboardingHeightKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(PermissionOnboardingHeightKey.self) { height in
            onContentHeight(height)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("권한 안내")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.text)
            Text("sirchr가 쓰는 권한을 하나씩 안내해요. 허용하지 않아도 검색과 복사는 할 수 있어요.")
                .font(.system(size: 13))
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.permissionOnboarding.progressLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondary)
                .accessibilityLabel("단계 \(model.permissionOnboarding.progressLabel)")
        }
        .padding(.horizontal, SettingsMetrics.pageInset)
        .padding(.top, 20)
    }

    private func stepCard(_ kind: PermissionKind) -> some View {
        let copy = permissionOnboardingCopy(for: kind)
        let item = model.permissions.first { $0.kind == kind }
        let state = item?.state ?? .denied
        return SettingsCard(palette: palette) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    SettingsSymbolBadge(systemName: symbol(for: kind), fill: iconFill(for: kind))
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(copy.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.text)
                            if copy.isOptional {
                                optionalBadge
                            }
                        }
                        Text(copy.reason)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                statusRow(kind: kind, state: state, grantTitle: copy.grantTitle)
            }
            .padding(14)
        }
    }

    private func statusRow(kind: PermissionKind, state: PermissionGrantState, grantTitle: String) -> some View {
        HStack(spacing: 12) {
            statusLabel(state)
            Spacer(minLength: 12)
            if state == .denied {
                Button(grantTitle) {
                    model.onRequestPermission(kind)
                }
                .buttonStyle(SirchrPlainButton(primary: true, palette: palette))
                .accessibilityLabel("\(permissionOnboardingCopy(for: kind).title) \(grantTitle)")
            } else {
                Button("시스템 설정에서 보기") {
                    model.onRequestPermission(kind)
                }
                .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
            }
        }
    }

    private func statusLabel(_ state: PermissionGrantState) -> some View {
        HStack(spacing: 4) {
            Image(systemName: state == .granted ? "checkmark.circle.fill" : "circle")
            Text(permissionOnboardingStatusText(state))
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(state == .granted ? palette.positive : palette.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(permissionOnboardingStatusText(state))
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

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("나중에 설정이나 메뉴 막대에서 이 안내를 다시 열 수 있어요.")
                .font(.system(size: 11))
                .foregroundStyle(palette.secondary)
            HStack(spacing: 8) {
                Button("나중에 하기") {
                    model.onFinishPermissionOnboarding()
                }
                .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                Spacer()
                if model.permissionOnboarding.canGoBack {
                    Button("이전") {
                        model.onPermissionOnboardingBack()
                    }
                    .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
                }
                Button(skipTitle) {
                    model.onPermissionOnboardingContinue()
                }
                .buttonStyle(SirchrPlainButton(primary: currentGranted, palette: palette))
            }
        }
        .padding(.horizontal, SettingsMetrics.pageInset)
        .padding(.top, 16)
        .padding(.bottom, SettingsMetrics.pageInset)
    }

    private var currentGranted: Bool {
        guard let kind = model.permissionOnboarding.currentKind else { return true }
        return model.permissions.first { $0.kind == kind }?.state == .granted
    }

    private var skipTitle: String {
        if currentGranted {
            return model.permissionOnboarding.continueTitle
        }
        return model.permissionOnboarding.isLastStep ? "허용하지 않고 시작" : "건너뛰기"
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
}

private struct PermissionOnboardingHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
