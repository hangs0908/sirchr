import SirchrCore
import SwiftUI

struct SettingsUpdateCard: View {
    @ObservedObject var model: AppModel
    var palette: Palette

    var body: some View {
        SettingsCard(palette: palette) {
            VStack(spacing: 0) {
                headerRow
                if let status = model.updatePhase.statusText {
                    Divider()
                    statusRow(status)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsSymbolBadge(systemName: "arrow.down.circle", fill: Color(hex: 0x0C7C66))
            VStack(alignment: .leading, spacing: 2) {
                Text("현재 버전 \(model.currentVersionText)")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.text)
                Text("새 버전이 있으면 이 창에서 바로 설치해요")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("업데이트 확인") {
                model.onCheckForUpdates()
            }
            .buttonStyle(SirchrPlainButton(primary: false, palette: palette))
            .disabled(model.updatePhase.isBusy)
            .opacity(model.updatePhase.isBusy ? 0.4 : 1)
            .accessibilityLabel("업데이트 확인")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func statusRow(_ status: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            if case .failed = model.updatePhase {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.danger)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(statusColor)
                    .fixedSize(horizontal: false, vertical: true)
                progressBar
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var progressBar: some View {
        switch model.updatePhase {
        case .downloading(let percent):
            if let percent {
                ProgressView(value: Double(percent), total: 100)
                    .progressViewStyle(.linear)
                    .accessibilityLabel("다운로드 진행률")
                    .accessibilityValue("\(percent)%")
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .accessibilityLabel("다운로드 진행률")
            }
        case .installing:
            ProgressView()
                .progressViewStyle(.linear)
                .accessibilityLabel("설치 진행")
        default:
            EmptyView()
        }
    }

    private var statusColor: Color {
        if case .failed = model.updatePhase { return palette.danger }
        if case .upToDate = model.updatePhase { return palette.positive }
        return palette.secondary
    }
}
