import SwiftUI

struct QingLongMetric: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let value: String
}

struct QingLongOverviewCard: View {
    @ObservedObject var viewModel: QingLongViewModel
    let metrics: [QingLongMetric]
    let refreshAction: () -> Void
    let openPanelAction: (() -> Void)?

    var body: some View {
        let isConnected = viewModel.profile != nil

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: ESUI.Space.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.profile?.hostLabel ?? "未连接面板")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(ESUI.inkPrimary)
                        .lineLimit(1)

                    Text(subtitleText)
                        .font(.caption)
                        .foregroundStyle(ESUI.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    Circle()
                        .fill(isConnected ? ESUI.sage : ESUI.terracotta)
                        .frame(width: 5, height: 5)
                    Text(isConnected ? "已连接" : "未连接")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isConnected ? ESUI.sage : ESUI.terracotta)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Rectangle()
                .fill(ESUI.hairline)
                .frame(height: 0.75)

            HStack(spacing: 0) {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { index, metric in
                    if index != 0 {
                        Rectangle()
                            .fill(ESUI.hairline)
                            .frame(width: 0.75)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(metric.value)
                            .font(.system(.title3, design: .default, weight: .semibold).monospacedDigit())
                            .foregroundStyle(metric.id == "running" && metric.value != "0" ? ESUI.sage : ESUI.inkPrimary)
                            .contentTransition(.numericText())

                        Text(metric.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ESUI.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
            }

            if let errorMessage {
                Rectangle()
                    .fill(ESUI.hairline)
                    .frame(height: 0.75)

                ESStatusBanner(
                    title: errorMessage,
                    systemImage: "exclamationmark.triangle.fill",
                    tone: .warning
                )
                .padding(14)
            }

            if isConnected {
                Rectangle()
                    .fill(ESUI.hairline)
                    .frame(height: 0.75)

                HStack(spacing: ESUI.Space.sm) {
                    Button(action: refreshAction) {
                        HStack(spacing: 6) {
                            if viewModel.isRefreshing {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(ESUI.surface)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                            Text("刷新面板")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(ESUI.surface)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(
                            Capsule()
                                .fill(ESUI.inkPrimary)
                        )
                    }
                    .buttonStyle(AtelierCardPressStyle())
                    .disabled(viewModel.isRefreshing || viewModel.isConnecting)

                    if let openPanelAction {
                        Button(action: openPanelAction) {
                            HStack(spacing: 5) {
                                Text("打开面板")
                                    .font(.caption.weight(.semibold))
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(ESUI.inkPrimary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(
                                Capsule()
                                    .fill(ESUI.elevated)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(ESUI.hairline, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(AtelierCardPressStyle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .fill(ESUI.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
        )
    }

    private var subtitleText: String {
        if let profile = viewModel.profile {
            if let lastRefreshedAt = viewModel.lastRefreshedAt {
                return "最近同步 \(relativeDateText(lastRefreshedAt))"
            }
            return profile.displayName.isEmpty ? "已绑定青龙服务端" : profile.displayName
        }
        return "前往设置配置青龙地址与 Client 凭据"
    }

    private var errorMessage: String? {
        guard let statusState = viewModel.statusState, statusState.tone == .error else {
            return nil
        }
        return statusState.message
    }

    private func relativeDateText(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
